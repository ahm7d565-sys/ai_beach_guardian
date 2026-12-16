import 'package:flutter/foundation.dart';

import 'detection.dart';

/// Where one frame's time went, in milliseconds, for the debug log and the
/// performance HUD.
@immutable
class StageTimes {
  const StageTimes({
    required this.sourceMs,
    required this.preprocessMs,
    required this.drowningModelMs,
    required this.postprocessMs,
    required this.totalMs,
    this.personModelMs,
    this.personRunMs,
    this.poseMs,
  });

  /// [source]: getting the frame (camera image to [Frame], or decoding a test
  /// video frame); [track]: the tracker and the temporal rules; [total]: from
  /// frame arrival to a new snapshot; [pose]: the pose model's latest run.
  factory StageTimes.of(
    DetectionResult result, {
    required Duration source,
    required Duration track,
    required Duration total,
    Duration? pose,
  }) => StageTimes(
    sourceMs: source.inMilliseconds,
    preprocessMs: result.preprocessTime.inMilliseconds,
    drowningModelMs: result.inferenceTime.inMilliseconds,
    personModelMs: result.personInferenceTime?.inMilliseconds,
    personRunMs: result.personTime?.inMilliseconds,
    poseMs: pose?.inMilliseconds,
    postprocessMs: (result.decodeTime + track).inMilliseconds,
    totalMs: total.inMilliseconds,
  );

  final int sourceMs;

  /// Rotation, zone crop and letterbox into the drowning model's input.
  final int preprocessMs;
  final int drowningModelMs;

  /// The person safety net's interpreter time, and its whole run (which
  /// overlaps the drowning model); null when it did not run on this frame.
  final int? personModelMs;
  final int? personRunMs;
  final int? poseMs;

  /// Decoding, NMS, merging, tracking and the temporal rules.
  final int postprocessMs;
  final int totalMs;

  /// The slowest stage, by name.
  String get bottleneck {
    final stages = <String, int>{
      'source': sourceMs,
      'preprocess': preprocessMs,
      'drowningModel': drowningModelMs,
      'personModel': ?personModelMs,
      'pose': ?poseMs,
      'postprocess': postprocessMs,
    };
    return stages.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  /// One short line for the HUD.
  String get compact => [
    'pre $preprocessMs',
    'det $drowningModelMs',
    if (personModelMs != null) 'net $personModelMs',
    if (poseMs != null) 'pose $poseMs',
    'post $postprocessMs ms',
  ].join(' · ');

  /// The log line.
  String describe() =>
      'sourceMs=$sourceMs preprocessMs=$preprocessMs '
      'drowningModelMs=$drowningModelMs '
      'personModelMs=${personModelMs ?? '-'}'
      '${personRunMs == null ? '' : ' (run $personRunMs, parallel)'} '
      'poseMs=${poseMs ?? '-'} postprocessMs=$postprocessMs '
      'totalMs=$totalMs bottleneck=$bottleneck';
}

/// The person safety net's state on a frame, for the HUD details.
String personNetState(DetectionResult result) => !result.personNet
    ? 'off'
    : result.personSkipped
    ? 'on (skipped this frame)'
    : 'on';
