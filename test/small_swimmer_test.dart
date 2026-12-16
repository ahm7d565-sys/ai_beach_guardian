import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:ai_beach_guardian/config/detection_config.dart';
import 'package:ai_beach_guardian/services/close_up.dart';
import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/human_gate.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/water_scene.dart';
import 'package:ai_beach_guardian/services/yolo_postprocessor.dart';
import 'package:flutter_test/flutter_test.dart';

// The reported case: a small child in a CCTV picture with black margins, whom
// the person net never sees.

const _pool = Rect.fromLTRB(0.15, 0.35, 0.75, 0.8);

/// An indigo pool in a tiled garden, with black bars left and right. The
/// colors were read from the real footage.
final _cctv = WaterMap.of(
  _frame((x, y) {
    if (x < 0.1 || x > 0.9) return (12, 11, 17);
    if (!_pool.contains(Offset(x, y))) {
      return y < 0.2 ? (45, 60, 35) : (205, 195, 170);
    }
    final w = ((x * 64).floor() + (y * 45).floor()).isEven ? 12 : -12;
    // The far end is in the shade.
    return y < 0.5 ? (82 + w, 72 + w, 133 + w) : (84 + w, 110 + w, 226 + w);
  }),
);

RgbaFrame _frame((int, int, int) Function(double x, double y) color) {
  const width = 320, height = 180;
  final bytes = Uint8List(4 * width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (r, g, b) = color(x / width, y / height);
      bytes.setAll(4 * (y * width + x), [r, g, b, 255]);
    }
  }
  return RgbaFrame(bytes: bytes, width: width, height: height);
}

const _child = Rect.fromLTRB(0.42, 0.55, 0.47, 0.61);

Detection _d(
  Rect box, {
  double confidence = 0.5,
  SwimmerState state = SwimmerState.drowning,
  bool closeUp = false,
}) =>
    Detection(box: box, confidence: confidence, state: state, closeUp: closeUp);

/// 5 frames a second, no drawn zone, and a person net that sees nobody.
class _Run {
  _Run({this.hold = true});

  final bool hold;
  int frame = 0;
  late final GuardianMonitor monitor = GuardianMonitor(
    clock: () => Duration(milliseconds: 200 * frame),
  );
  late MonitorSnapshot last;

  void feed(
    double seconds,
    List<Detection> Function(int i) detections, {
    Rect? closeUp,
  }) {
    for (var i = 0; i < (seconds * 5).round(); i++, frame++) {
      last = monitor.process(
        detections(i),
        now: frame / 5,
        aspectRatio: 16 / 9,
        settings: const GuardianSettings(),
        zone: const PoolZone(),
        water: _cctv,
        persons: const [],
        closeUp: closeUp,
        holdAlarms: hold,
      );
    }
  }
}

void main() {
  group('water', () {
    test('an indigo pool is found whole, black bars are not part of it', () {
      final rect = _cctv.poolRect!;
      expect(rect.left, closeTo(_pool.left, 0.02));
      expect(rect.top, closeTo(_pool.top, 0.02));
      expect(rect.right, closeTo(_pool.right, 0.02));
      expect(rect.bottom, closeTo(_pool.bottom, 0.02));
    });

    test('inside means water on all four sides', () {
      expect(_cctv.encloses(_child), isTrue);
      // At the edge, on the deck, in front of the hedge, around everything.
      for (final box in const [
        Rect.fromLTRB(0.15, 0.55, 0.2, 0.61),
        Rect.fromLTRB(0.42, 0.34, 0.47, 0.4),
        Rect.fromLTRB(0.8, 0.5, 0.85, 0.6),
        Rect.fromLTRB(0.3, 0.1, 0.7, 0.3),
        Rect.fromLTRB(0.12, 0.3, 0.78, 0.85),
      ]) {
        expect(_cctv.encloses(box), isFalse, reason: '$box');
      }
    });
  });

  group('human gate', () {
    test('the drowning model is believed inside the water only', () {
      const hedge = Rect.fromLTRB(0.2, 0.02, 0.8, 0.2);
      final kept = HumanGate().apply([
        _d(_child, confidence: 0.35),
        _d(hedge, confidence: 0.85),
        _d(const Rect.fromLTRB(0.8, 0.5, 0.85, 0.6), confidence: 0.85),
      ], water: _cctv);
      expect(kept.single.box, _child);
    });

    test('a weak box counts only where someone is already followed', () {
      final weak = [_d(_child, confidence: 0.2)];
      expect(HumanGate().apply(weak, water: _cctv), isEmpty);
      expect(
        HumanGate().apply(weak, water: _cctv, followed: [_child]),
        hasLength(1),
      );
    });
  });

  group('alerts', () {
    test('a struggling child is a candidate within a second', () {
      final run = _Run()..feed(4.2, (_) => const []);
      expect(run.last.poolDetected, isTrue);
      run.feed(0.8, (i) => [_d(_child.shift(Offset(0.002 * i, 0)))]);
      expect(run.last.pending.single.reason, AlarmReason.drowning);
    });

    test('without the second stage it takes longer', () {
      final run = _Run(hold: false)..feed(4.2, (_) => const []);
      run.feed(1.6, (_) => [_d(_child)]);
      expect(run.last.level, AlertLevel.none);
    });

    test('a swimmer who gets along is not struggling', () {
      final run = _Run()..feed(4.2, (_) => const []);
      // Two box widths a second.
      run.feed(2, (i) => [_d(_child.shift(Offset(0.02 * i, 0)))]);
      expect(run.last.pending, isEmpty);
    });

    test('now and then a drowning frame is not struggling either', () {
      final run = _Run()..feed(4.2, (_) => const []);
      run.feed(
        8,
        (i) => [
          _d(
            _child,
            state: i % 3 == 0 ? SwimmerState.drowning : SwimmerState.swimming,
          ),
        ],
      );
      expect(run.last.pending, isEmpty);
    });

    test('a struggling child who goes under is a candidate after 4 s', () {
      final run = _Run()..feed(4.2, (_) => const []);
      run
        ..feed(1, (_) => [_d(_child)])
        ..feed(SUBMERSION_SECONDS + 0.4, (_) => const []);
      expect(run.last.pending.single.reason, AlarmReason.submerged);
    });

    test('scenery that never moves nor looks like drowning never alarms', () {
      // The far edge of a pool with its reflection, on real footage.
      final run = _Run()
        ..feed(
          40,
          (_) => [_d(_child, confidence: 0.7, state: SwimmerState.swimming)],
        )
        ..feed(10, (_) => const []);
      expect(run.last.pending, isEmpty);
      expect(run.last.alarms, isEmpty);
    });

    test('a swimmer who stops moving still alarms', () {
      final run = _Run();
      run
        ..feed(
          6,
          (i) => [
            _d(
              _child.shift(Offset(-0.004 * i, 0)),
              confidence: 0.6,
              state: SwimmerState.swimming,
            ),
          ],
        )
        ..feed(
          STILLNESS_SECONDS + 2,
          (_) => [
            _d(
              _child.shift(const Offset(-0.116, 0)),
              confidence: 0.6,
              state: SwimmerState.swimming,
            ),
          ],
        );
      expect(run.last.pending.single.reason, AlarmReason.stationary);
    });
  });

  group('close-ups', () {
    const pool = Rect.fromLTRB(0.1, 0.3, 0.8, 0.85);

    test('are for small pools, search all of it, and stay inside', () {
      final planner = CloseUpPlanner();
      expect(
        planner.next(
          const Rect.fromLTRB(0, 0, 1, 0.9),
          aspectRatio: 16 / 9,
          now: 0,
        ),
        isNull,
      );
      final seen = [
        for (var i = 0; i < 8; i++)
          planner.next(pool, aspectRatio: 16 / 9, now: i / 5),
      ].nonNulls.toList();
      expect(seen, hasLength(4), reason: 'every second frame');
      for (var x = 0.12; x < 0.8; x += 0.05) {
        for (var y = 0.32; y < 0.85; y += 0.05) {
          expect(seen.any((r) => r.contains(Offset(x, y))), isTrue);
        }
      }
    });

    test('follow a suspect, with glances at the rest', () {
      final planner = CloseUpPlanner()..suspect([_child], 0);
      final seen = [
        for (var i = 0; i < 8; i++)
          planner.next(pool, aspectRatio: 16 / 9, now: 0.2)!,
      ];
      final close = seen.where((r) => r.width < 0.3).toList();
      expect(close, hasLength(6));
      expect(close.every((r) => r.contains(_child.center)), isTrue);
      // Forgotten when nobody has been seen for a while.
      planner.suspect(const [], 3);
      final later = [
        for (var i = 0; i < 4; i++)
          planner.next(pool, aspectRatio: 16 / 9, now: 3),
      ];
      expect(later.nonNulls.every((r) => r.width > 0.4), isTrue);
    });

    test('never leave the pool, whatever the sizes round to', () {
      final random = math.Random(1);
      for (var i = 0; i < 5000; i++) {
        final pool = Rect.fromLTWH(
          random.nextDouble() * 0.5,
          random.nextDouble() * 0.5,
          0.05 + random.nextDouble() * 0.45,
          0.05 + random.nextDouble() * 0.45,
        );
        final region = CloseUpPlanner.around(
          Rect.fromCenter(
            center: Offset(random.nextDouble(), random.nextDouble()),
            width: 0.01 + random.nextDouble() * 0.5,
            height: 0.01 + random.nextDouble() * 0.5,
          ),
          pool,
          aspectRatio: 0.5 + random.nextDouble(),
          zoom: 3,
        );
        expect(region.left, greaterThanOrEqualTo(pool.left - 1e-9));
        expect(region.right, lessThanOrEqualTo(pool.right + 1e-9));
        expect(region.width, greaterThan(0));
        expect(region.height, greaterThan(0));
      }
    });

    test('merge with the wide view, without halves and doubles', () {
      const region = Rect.fromLTRB(0.3, 0.4, 0.6, 0.7);
      final merged = mergeCloseUps(
        [_d(_child, confidence: 0.16)],
        [
          _d(_child.inflate(0.002), confidence: 0.6),
          // Cut off by the region.
          _d(const Rect.fromLTRB(0.3, 0.5, 0.36, 0.6), confidence: 0.9),
          _d(const Rect.fromLTRB(0.5, 0.6, 0.54, 0.64), confidence: 0.4),
        ],
        region,
        isSame: isSamePerson,
      );
      expect(merged, hasLength(2));
      expect(merged.first.confidence, 0.6);
      expect(merged.every((d) => d.closeUp), isTrue);
    });

    test('a swimmer is held while the close-up is elsewhere', () {
      final run = _Run()..feed(4.2, (_) => const []);
      const here = Rect.fromLTRB(0.35, 0.45, 0.55, 0.7);
      run.feed(
        0.4,
        (_) => [_d(_child, state: SwimmerState.swimming, closeUp: true)],
        closeUp: here,
      );
      expect(run.last.people, hasLength(1));
      run.feed(
        0.4,
        (_) => const [],
        closeUp: const Rect.fromLTRB(0.6, 0.6, 0.8, 0.8),
      );
      expect(run.last.people.single.lostSeconds, 0);
      run.feed(0.2, (_) => const [], closeUp: here);
      expect(run.last.people, isEmpty);
    });
  });
}
