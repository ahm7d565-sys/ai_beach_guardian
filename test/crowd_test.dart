import 'dart:typed_data';

import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/letterbox.dart';
import 'package:ai_beach_guardian/services/pipeline_debug_log.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/services/yolo_postprocessor.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A `[channels, anchors]` tensor from per-anchor columns.
Float32List _tensor(int channels, int anchors, List<List<double>> columns) {
  final out = Float32List(channels * anchors);
  for (var i = 0; i < columns.length; i++) {
    for (var c = 0; c < columns[i].length; c++) {
      out[c * anchors + i] = columns[i][c];
    }
  }
  return out;
}

/// [count] swimmers on a grid, normalized boxes 0.08 x 0.10, side by side.
List<Rect> _grid(int count, {int columns = 6}) => [
  for (var i = 0; i < count; i++)
    Rect.fromLTWH(
      0.05 + (i % columns) * 0.15,
      0.10 + (i ~/ columns) * 0.15,
      0.08,
      0.10,
    ),
];

const _zone = PoolZone(
  points: [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)],
  enabled: true,
  landscape: true,
);

Detection _d(Rect box, double confidence, [SwimmerState? state]) => Detection(
  box: box,
  confidence: confidence,
  state: state ?? SwimmerState.swimming,
);

/// Runs [frames] at 10 fps from [start] seconds and returns the last snapshot.
MonitorSnapshot _run(
  GuardianMonitor monitor,
  List<Detection> Function(double now) frames, {
  required double from,
  required double to,
  GuardianSettings settings = const GuardianSettings(stationaryRule: false),
}) {
  late MonitorSnapshot last;
  for (var i = (from * 10).round(); i < (to * 10).round(); i++) {
    final now = i / 10;
    last = monitor.process(
      frames(now),
      now: now,
      aspectRatio: 16 / 9,
      settings: settings,
      zone: _zone,
    );
  }
  return last;
}

void main() {
  group('decoder', () {
    test('keeps 30 swimmers, including two side by side', () {
      final boxes = _grid(28)
        // Two swimmers shoulder to shoulder: IoU 0.5, under the NMS 0.70.
        ..add(const Rect.fromLTWH(0.40, 0.80, 0.08, 0.10))
        ..add(const Rect.fromLTWH(0.4267, 0.80, 0.08, 0.10));
      expect(iou(boxes[28], boxes[29]), closeTo(0.5, 0.01));
      final anchors = boxes.length + 10;
      final output = _tensor(6, anchors, [
        for (final (i, b) in boxes.indexed)
          [
            b.center.dx,
            b.center.dy,
            b.width,
            b.height,
            // Small, distant swimmers score low.
            0.12 + 0.02 * (i % 10),
            0.01,
          ],
      ]);
      final result = decodeYolo(
        output: output,
        classes: 2,
        anchors: anchors,
        letterbox: Letterbox(448, 448, 448, 448),
      );
      expect(result.detections, hasLength(30));
      expect(result.candidates, 30);
      // Histogram: scores 0.12..0.30 in steps of 0.02, three of each.
      expect(countAtLeast(result.histogram, 0.10), 30);
      expect(countAtLeast(result.histogram, 0.15), 24);
      expect(countAtLeast(result.histogram, 0.20), 18);
      expect(countAtLeast(result.histogram, 0.25), 9);
      expect(countAtLeast(result.histogram, 0.35), 0);
    });

    test('NMS supports well over 100 boxes and stops at kMaxDetections', () {
      final many = [
        for (var i = 0; i < 400; i++)
          (Rect.fromLTWH((i % 20) * 0.05, (i ~/ 20) * 0.05, 0.04, 0.04), 1.0),
      ];
      final kept = nonMaxSuppression(
        many,
        kNmsIou,
        box: (c) => c.$1,
        score: (c) => c.$2,
      );
      expect(kMaxDetections, greaterThanOrEqualTo(100));
      expect(kept, hasLength(kMaxDetections));
      expect(
        nonMaxSuppression(
          many.take(120).toList(),
          kNmsIou,
          box: (c) => c.$1,
          score: (c) => c.$2,
        ),
        hasLength(120),
      );
    });

    test('a float32 score sits in its own histogram bin', () {
      final score = Float32List.fromList([0.35, 0.25, 0.2])[0];
      expect(scoreBin(score), 35);
      expect(scoreBin(1.0), 100);
    });
  });

  group('pool zone ROI', () {
    test('boxes found in the crop map back to the full frame', () {
      const width = 640;
      const height = 360;
      final frame = RgbaFrame(
        bytes: Uint8List(width * height * 4),
        width: width,
        height: height,
      );
      const zone = PoolZone(
        points: [
          Offset(0.30, 0.40),
          Offset(0.70, 0.40),
          Offset(0.70, 0.80),
          Offset(0.30, 0.80),
        ],
        enabled: true,
        landscape: true,
      );
      final roi = zone.cropFor(width / height)!;
      // The zone's bounds grown by 10% of their size on every side.
      expect(roi.left, closeTo(0.26, 1e-9));
      expect(roi.top, closeTo(0.36, 1e-9));
      expect(roi.right, closeTo(0.74, 1e-9));
      expect(roi.bottom, closeTo(0.84, 1e-9));

      final letterbox = preprocess(
        frame,
        Float32List(3 * 448 * 448),
        448,
        448,
        roi: roi,
      );
      expect(letterbox.zoom, greaterThan(1.5));

      // Where a full-frame box lands in model pixels, through the crop.
      Rect toModel(Rect r) {
        double mx(double x) =>
            (x * width - letterbox.offsetX) * letterbox.scale + letterbox.left;
        double my(double y) =>
            (y * height - letterbox.offsetY) * letterbox.scale + letterbox.top;
        return Rect.fromLTRB(mx(r.left), my(r.top), mx(r.right), my(r.bottom));
      }

      final swimmers = [
        const Rect.fromLTRB(0.31, 0.42, 0.35, 0.50),
        const Rect.fromLTRB(0.50, 0.55, 0.53, 0.62),
        const Rect.fromLTRB(0.64, 0.70, 0.69, 0.79),
      ];
      final anchors = swimmers.length;
      final output = _tensor(6, anchors, [
        for (final s in swimmers.map(toModel))
          [s.center.dx, s.center.dy, s.width, s.height, 0.8, 0.0],
      ]);
      final decoded =
          decodeYolo(
              output: output,
              classes: 2,
              anchors: anchors,
              letterbox: letterbox,
            ).detections.map((d) => d.box).toList()
            ..sort((a, b) => a.left.compareTo(b.left));
      for (final (i, expected) in swimmers.indexed) {
        // Within one source pixel.
        expect(decoded[i].left, closeTo(expected.left, 1 / width));
        expect(decoded[i].top, closeTo(expected.top, 1 / height));
        expect(decoded[i].right, closeTo(expected.right, 1 / width));
        expect(decoded[i].bottom, closeTo(expected.bottom, 1 / height));
      }
    });

    test('without a zone, or with focus off, the whole frame is analyzed', () {
      expect(const PoolZone().cropFor(16 / 9), isNull);
      expect(const GuardianSettings().focusOnZone, isTrue);
    });
  });

  group('crowded pool', () {
    final crowd = _grid(30);

    test('weak swimmers are all tracked and boxed, and never alert', () {
      final monitor = GuardianMonitor.rulesOnly();
      // Below the swimming threshold (0.35), above the tracking floor (0.28).
      // Nobody moves, with the stationary rule on.
      List<Detection> frame(double _) => [for (final b in crowd) _d(b, 0.30)];
      const settings = GuardianSettings();
      var last = _run(monitor, frame, from: 0, to: 14, settings: settings);
      expect(last.people, hasLength(30));
      expect(last.people.where((p) => p.armed), isEmpty);
      // No STILL timer on a track that cannot alarm.
      expect(last.people.where((p) => p.stillTime != null), isEmpty);
      expect(last.people.where((p) => p.tag.contains('STILL')), isEmpty);
      expect(last.level, AlertLevel.none);
      expect(last.alarms, isEmpty);

      // Everyone vanishes at once (e.g. the camera is blocked): no
      // submersion alarm, and no LOST ghosts, for tracks never armed.
      last = _run(monitor, (_) => [], from: 14, to: 27, settings: settings);
      expect(last.alarms, isEmpty);
      expect(last.missing, isEmpty);
      expect(last.people, isEmpty);
    });

    test('a weak drowning box is boxed, but not flagged as checking', () {
      // With the floor lowered below the drowning threshold (0.25).
      final last = _run(
        GuardianMonitor.rulesOnly(),
        (_) => [_d(crowd[0], 0.20, SwimmerState.drowning)],
        from: 0,
        to: 2,
        settings: const GuardianSettings(
          stationaryRule: false,
          trackingConfidence: 0.15,
        ),
      );
      final person = last.people.single;
      expect(person.checking, isFalse);
      expect(trackColor(person), AppColors.safe);
    });

    test('with the floor above them, weak swimmers are not tracked', () {
      final monitor = GuardianMonitor.rulesOnly();
      final last = _run(
        monitor,
        (_) => [for (final b in crowd) _d(b, 0.22)],
        from: 0,
        to: 3,
        settings: const GuardianSettings(
          stationaryRule: false,
          trackingConfidence: 0.30,
        ),
      );
      expect(last.people, isEmpty);
      expect(last.sightings, isEmpty);
    });

    test('in a crowd of 26, only the real drowning raises the alarm', () {
      final monitor = GuardianMonitor.rulesOnly();
      final last = _run(
        monitor,
        (_) => [
          for (final b in crowd.take(25)) _d(b, 0.30),
          _d(crowd[25], 0.85, SwimmerState.drowning),
        ],
        from: 0,
        to: 6,
      );
      expect(last.people, hasLength(26));
      final alarmed = last.alarms.single;
      expect(alarmed.reason, AlarmReason.drowning);
      final person = last.people.firstWhere((p) => p.id == alarmed.trackId);
      expect(person.detection.box, crowd[25]);
      expect(last.people.where((p) => p.armed), hasLength(1));
    });

    test('a weak box where a swimmer went under does not cancel the alarm', () {
      final monitor = GuardianMonitor.rulesOnly();
      final spot = crowd[8];
      // Armed: seen strongly for 3 s.
      _run(monitor, (_) => [_d(spot, 0.8)], from: 0, to: 3);
      // Gone for half a second, then only a weak ripple at the same spot.
      _run(monitor, (_) => [], from: 3, to: 3.5);
      final last = _run(monitor, (_) => [_d(spot, 0.30)], from: 3.5, to: 10.5);
      expect(last.alarms.map((a) => a.reason), [AlarmReason.submerged]);
    });

    test('a weak swimmer keeps their ID through a short occlusion', () {
      final monitor = GuardianMonitor.rulesOnly();
      final spot = crowd[3];
      var last = _run(monitor, (_) => [_d(spot, 0.30)], from: 0, to: 1);
      final id = last.people.single.id;
      _run(monitor, (_) => [], from: 1, to: 1.3);
      last = _run(monitor, (_) => [_d(spot, 0.30)], from: 1.3, to: 1.6);
      expect(last.people.single.id, id);
    });
  });

  group('display', () {
    test('labels shrink only when the frame is crowded', () {
      expect(crowdLabelScale(0), 1);
      expect(crowdLabelScale(kCrowdedBoxes), 1);
      expect(crowdLabelScale(kCrowdedBoxes + 1), 0.8);
      expect(crowdLabelScale(30), 0.7);
    });

    testWidgets('30 boxes paint without errors', (tester) async {
      final monitor = GuardianMonitor.rulesOnly();
      final snapshot = _run(
        monitor,
        (_) => [for (final b in _grid(30)) _d(b, 0.30)],
        from: 0,
        to: 1,
      );
      expect(snapshot.people, hasLength(30));
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 800,
            height: 450,
            child: TrackOverlay(snapshot: snapshot),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    test('the log counts raw boxes per score level', () {
      final histogram = List.filled(kScoreBins, 0)
        ..[12] = 4
        ..[17] = 3
        ..[22] = 2
        ..[40] = 1;
      final text = describePipeline(
        DetectionResult(
          detections: const [],
          angle: CameraAngle.side,
          imageWidth: 1280,
          imageHeight: 720,
          topScore: 0.4,
          inferenceTime: Duration.zero,
          totalTime: Duration.zero,
          scoreHistogram: histogram,
        ),
        const MonitorSnapshot(),
        const GuardianSettings(),
        source: 'Test',
      );
      expect(
        text,
        contains(
          'raw scores: detector {>=0.15: 6, >=0.25: 1, >=floor 0.28: 1, '
          '>=drowning 0.25: 1, >=swim 0.35: 1}',
        ),
      );
    });
  });

  test('the tracking floor and focus switch are saved', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    expect((await SettingsStore().loadSettings()).trackingConfidence, 0.28);
    await SettingsStore().saveSettings(
      const GuardianSettings(trackingConfidence: 0.15, focusOnZone: false),
    );
    final loaded = await SettingsStore().loadSettings();
    expect(loaded.trackingConfidence, 0.15);
    expect(loaded.focusOnZone, isFalse);
    await SettingsStore().saveSettings(
      const GuardianSettings(trackingConfidence: 0.9),
    );
    expect(
      (await SettingsStore().loadSettings()).trackingConfidence,
      GuardianSettings.maxTracking,
    );
  });
}
