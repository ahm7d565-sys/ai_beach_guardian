import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import 'detection.dart';
import 'guardian_monitor.dart';
import 'guardian_settings.dart';
import 'stage_times.dart';
import 'yolo_postprocessor.dart' show countAtLeast;

/// Switches the pipeline log off everywhere.
const bool kPipelineDebugLog = true;

/// Prints the state of the detection pipeline at most once per [interval]:
/// tensor shapes, box counts before and after NMS, the top detections, and the
/// tracking and alarm state. Read it with `flutter logs` or `adb logcat`.
class PipelineDebugLog {
  PipelineDebugLog(this.source, {this.interval = const Duration(seconds: 1)});

  /// Named in every entry, e.g. "Phone Camera".
  final String source;
  final Duration interval;

  final Stopwatch _since = Stopwatch();

  void record(
    DetectionResult result,
    MonitorSnapshot snapshot,
    GuardianSettings settings, {
    StageTimes? times,
  }) {
    if (!kPipelineDebugLog) return;
    if (_since.isRunning && _since.elapsed < interval) return;
    _since
      ..reset()
      ..start();
    debugPrint(
      describePipeline(
        result,
        snapshot,
        settings,
        source: source,
        times: times,
      ),
    );
  }
}

/// The text of one log entry.
String describePipeline(
  DetectionResult result,
  MonitorSnapshot snapshot,
  GuardianSettings settings, {
  required String source,
  StageTimes? times,
}) {
  String n(double v) => v.toStringAsFixed(2);
  String box(Rect b) =>
      '[${n(b.left)}, ${n(b.top)}, ${n(b.right)}, ${n(b.bottom)}]';
  // The person net is a COCO model: its class 0 is `person`.
  String detection(Detection d) =>
      'cls=${d.fromPersonNet ? 0 : d.state.index} ${d.label} '
      '${n(d.confidence)} ${box(d.box)}';

  // Pre-NMS recall check for crowded pools: how many raw boxes clear each
  // level, the tracking floor and the class thresholds included.
  String buckets(List<int>? histogram) {
    final levels = <(String, double)>[
      ('0.15', 0.15),
      ('0.25', 0.25),
      ('floor ${n(settings.trackingConfidence)}', settings.trackingConfidence),
      (
        'drowning ${n(settings.drowningConfidence)}',
        settings.drowningConfidence,
      ),
      ('swim ${n(settings.swimmingConfidence)}', settings.swimmingConfidence),
    ];
    return levels
        .map((l) => '>=${l.$1}: ${countAtLeast(histogram, l.$2)}')
        .join(', ');
  }

  final ranked = [...result.detections]
    ..sort((a, b) => b.confidence.compareTo(a.confidence));
  final shown = result.detections.where(settings.isStrong).length;
  final trackable = result.detections.where(settings.isTrackable).length;
  final person = !result.personNet
      ? 'off'
      : result.personSkipped
      ? 'skipped (balanced)'
      : 'raw=${result.personRawCount} nms=${result.personNmsCount}';
  final people = [
    for (final p in snapshot.people)
      '#${p.id} ${p.detection.label} ${n(p.detection.confidence)} '
          'level=${p.level.name} drown=${n(p.drowningScore)}'
          '${p.stillTime == null ? '' : ' still=${p.stillTime!.toStringAsFixed(1)}s'}'
          '${p.lostSeconds > 0 ? ' lost=${p.lostSeconds.toStringAsFixed(1)}s' : ''}'
          ' ${p.armed ? 'armed' : 'not-armed'}'
          ' human=${p.humanHits} water=${n(p.waterAround ?? 0)}',
  ];
  final missing = [
    for (final m in snapshot.missing)
      '#${m.id} ${m.seconds.toStringAsFixed(1)}s/${m.timeout.round()}s',
  ];
  final alarms = [
    for (final a in snapshot.alarms) '#${a.trackId} ${a.reason.name}',
  ];

  return [
    '[Pipeline $source] ${result.angle.shortName} '
        'in=${result.inputShape} out=${result.outputShape} '
        'frame=${result.imageWidth}x${result.imageHeight} '
        'zoom=${result.zoom.toStringAsFixed(1)}x '
        'infer=${result.inferenceTime.inMilliseconds}ms '
        'total=${result.totalTime.inMilliseconds}ms '
        'backend=${result.backend}',
    if (times != null) '  timing: ${times.describe()}',
    '  detector raw=${result.rawCount} nms=${result.nmsCount} '
        'topScore=${n(result.topScore)} | person net $person | '
        'merged=${result.detections.length} '
        'trackable=$trackable '
        'above class threshold=$shown '
        '(drowning>=${n(settings.drowningConfidence)}, '
        'swimming/person>=${n(settings.swimmingConfidence)})',
    '  raw scores: detector {${buckets(result.scoreHistogram)}}'
        '${result.personScoreHistogram == null ? '' : ' | person net {${buckets(result.personScoreHistogram)}}'}',
    '  top3: ${ranked.isEmpty ? 'none' : ranked.take(3).map(detection).join('; ')}',
    '  state: level=${snapshot.level.name} '
        'zone=${snapshot.maskActive ? 'on' : 'off (no alerts)'} '
        'alarms=$alarms missing=$missing '
        'untracked=${snapshot.sightings.length}',
    '  gates: pool=${snapshot.poolDetected ? 'yes' : 'NO (standby)'} '
        'water=${n(snapshot.waterCoverage)} '
        'texture=${snapshot.waterTexture.toStringAsFixed(3)} '
        'grace=${snapshot.graceSeconds.toStringAsFixed(1)}s '
        'pending=${snapshot.pending.length}',
    '  tracks: ${people.isEmpty ? 'none' : people.join('; ')}',
  ].join('\n');
}
