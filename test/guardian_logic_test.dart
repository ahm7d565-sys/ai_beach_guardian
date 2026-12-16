import 'dart:ui' show Offset, Rect;

import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/tracker.dart';
import 'package:ai_beach_guardian/widgets/skeleton_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

/// Portrait polygon covering most of the image.
const _zone = PoolZone(
  points: [
    Offset(0.1, 0.1),
    Offset(0.9, 0.1),
    Offset(0.9, 0.9),
    Offset(0.1, 0.9),
  ],
  enabled: true,
);

/// A person whose bottom-center is at (x, y). Its size, in units of the shorter
/// (horizontal) image side, is about 0.14.
Detection _person({
  double x = 0.5,
  double y = 0.5,
  double confidence = 0.8,
  SwimmerState state = SwimmerState.swimming,
}) => Detection(
  box: Rect.fromLTRB(x - 0.05, y - 0.1, x + 0.05, y),
  confidence: confidence,
  state: state,
);

Detection _drowning({double confidence = 0.8}) =>
    _person(confidence: confidence, state: SwimmerState.drowning);

/// Feeds a monitor at a fixed frame rate and remembers what happened.
class _Run {
  _Run({this.settings = _baseline});

  /// The timings these tests are written for, without the stationary rule.
  static const _baseline = GuardianSettings(
    submersionSeconds: 10,
    stationaryRule: false,
  );

  static const int fps = 10;
  final GuardianSettings settings;
  final monitor = GuardianMonitor.rulesOnly();

  PoolZone zone = _zone;
  int _frame = 0;
  AlertLevel highest = AlertLevel.none;
  late MonitorSnapshot last;

  /// [detections] gets the time of the frame in seconds.
  void feed(double seconds, List<Detection> Function(double t) detections) {
    for (var i = 0; i < (seconds * fps).round(); i++, _frame++) {
      final now = _frame / fps;
      last = monitor.process(
        detections(now),
        now: now,
        aspectRatio: 9 / 16,
        settings: settings,
        zone: zone,
      );
      if (last.level.index > highest.index) highest = last.level;
    }
  }
}

List<int> _visible(List<Track> tracks) => [
  for (final t in tracks)
    if (t.visible && t.confirmed) t.id,
];

void main() {
  test('zone containment and distance to its border', () {
    expect(_zone.contains(const Offset(0.5, 0.5)), isTrue);
    expect(_zone.contains(const Offset(0.05, 0.5)), isFalse);
    // Wide image: horizontal distances count for more than vertical ones.
    expect(
      _zone.distanceToBorder(const Offset(0.2, 0.5), 2),
      closeTo(0.2, 1e-9),
    );
    expect(_zone.appliesTo(2), isFalse, reason: 'drawn in portrait');
  });

  test('crop is the polygon bounds padded by 10% and clipped', () {
    const zone = PoolZone(
      points: [
        Offset(0.2, 0.2),
        Offset(0.7, 0.2),
        Offset(0.7, 0.7),
        Offset(0.2, 0.7),
      ],
      enabled: true,
    );
    final crop = zone.cropFor(9 / 16)!;
    expect(crop.left, closeTo(0.15, 1e-9));
    expect(crop.bottom, closeTo(0.75, 1e-9));
    expect(zone.cropFor(16 / 9), isNull);
    expect(zone.copyWith(enabled: false).cropFor(9 / 16), isNull);
  });

  group('tracker', () {
    test('needs 0.60 to start and 2 consecutive hits to confirm', () {
      final tracker = ByteTracker();
      expect(tracker.update([_person(confidence: 0.59)], 0), isEmpty);
      expect(tracker.update([_person()], 0.1).single.confirmed, isFalse);
      // Missed once while tentative: gone.
      expect(tracker.update([], 0.2), isEmpty);
      tracker.update([_person()], 0.3);
      // 0.50 is enough to confirm.
      final track = tracker.update([_person(confidence: 0.5)], 0.4).single;
      expect(track.confirmed, isTrue);
      expect(track.id, 2);
    });

    test('weak detections need IoU 0.50 and cannot revive lost tracks', () {
      final tracker = ByteTracker()
        ..update([_person()], 0)
        ..update([_person()], 0.1);
      expect(_visible(tracker.update([_person(confidence: 0.1)], 0.2)), [1]);
      // IoU 0.43: too little for a weak one, enough for a confident one.
      expect(
        _visible(tracker.update([_person(x: 0.54, confidence: 0.4)], 0.3)),
        isEmpty,
      );
      expect(
        _visible(tracker.update([_person(confidence: 0.4)], 0.4)),
        isEmpty,
        reason: 'lost',
      );
      expect(_visible(tracker.update([_person(x: 0.54)], 0.5)), [1]);
    });

    test('keeps lost tracks for 5 s, without predicting their motion', () {
      final tracker = ByteTracker();
      for (var i = 0; i <= 4; i++) {
        tracker.update([_person(x: 0.3 + 0.02 * i)], i * 0.1);
      }
      tracker.update([], 0.5);
      // Still found where it was last seen, not where it was heading.
      expect(_visible(tracker.update([_person(x: 0.38)], 4)), [1]);
      tracker.update([], 4.1);
      expect(tracker.update([], 9).single.id, 1);
      expect(tracker.update([], 9.2), isEmpty);
    });

    test('predicts motion while the track is being followed', () {
      final tracker = ByteTracker();
      // 0.06 per frame: IoU with the previous box alone is only 0.25, and the
      // weak detection below needs 0.50.
      for (var i = 0; i < 4; i++) {
        tracker.update([_person(x: 0.2 + 0.06 * i)], i * 0.1);
      }
      expect(
        _visible(tracker.update([_person(x: 0.44, confidence: 0.3)], 0.4)),
        [1],
      );
    });
  });

  group('rule 1', () {
    test('warns from age 1.9 s, alarms after 3 s more', () {
      final run = _Run();
      run.feed(1.9, (_) => [_drowning()]);
      expect(run.last.level, AlertLevel.none);
      run.feed(0.2, (_) => [_drowning()]);
      expect(run.last.level, AlertLevel.warning);
      expect(run.last.warning!.status, 'DROWNING 80% · ALARM IN 2.9s');
      // The warning began at 1.9 s: the alarm comes at 4.9 s.
      run.feed(2.8, (_) => [_drowning()]);
      expect(run.last.level, AlertLevel.warning);
      run.feed(0.1, (_) => [_drowning()]);
      expect(run.last.alarms.single.reason, AlarmReason.drowning);
    });

    test('averages swimming frames as zero', () {
      // Drowning 80% half the time: average 0.4.
      final run = _Run();
      run.feed(6, (t) => [(t * 10).round().isEven ? _drowning() : _person()]);
      expect(run.highest, AlertLevel.none);
      expect(run.last.people.single.drowningScore, closeTo(0.4, 0.01));
    });

    test('the warning ends within the 2 s window after recovering', () {
      final run = _Run();
      run.feed(3, (_) => [_drowning()]);
      run.feed(2, (_) => [_person()]);
      expect(run.last.level, AlertLevel.none);
    });
  });

  group('rules 2 and 3', () {
    test('a swimmer vanishing inside is counted down, then alarms', () {
      final run = _Run();
      run.feed(3, (_) => [_person()]);
      run.feed(5, (_) => []);
      expect(run.last.missing.single.countdown, 'MISSING 5.0s / 10s');
      // Longer than the tracker keeps lost tracks.
      run.feed(4.9, (_) => []);
      expect(run.last.level, AlertLevel.none);
      run.feed(0.3, (_) => []);
      expect(run.last.alarms.single.reason, AlarmReason.submerged);
      expect(run.last.alarms.single.lastBox, _person().box);
      expect(run.last.missing, isEmpty);
      expect(run.monitor.acknowledge().level, AlertLevel.none);
      run.feed(15, (_) => []);
      expect(run.last.level, AlertLevel.none);
    });

    test('the timeout is adjustable down to 5 s', () {
      final run = _Run(
        settings: const GuardianSettings(
          submersionSeconds: 5,
          stationaryRule: false,
        ),
      );
      run.feed(3, (_) => [_person()]);
      run.feed(5.2, (_) => []);
      expect(run.last.level, AlertLevel.alarm);
    });

    test('a new track nearby cancels the timer', () {
      final run = _Run();
      run.feed(3, (_) => [_person()]);
      run.feed(6, (_) => []);
      // 0.2 away: within 2.5 box sizes, too far to be the same track.
      run.feed(15, (_) => [_person(x: 0.7)]);
      expect(run.last.missing, isEmpty);
      expect(run.highest, AlertLevel.none);
    });

    test('a new track far away does not cancel it', () {
      final run = _Run();
      run.feed(3, (_) => [_person(x: 0.3, y: 0.3)]);
      run.feed(3, (_) => []);
      run.feed(8, (_) => [_person(x: 0.7, y: 0.8)]);
      expect(run.last.alarms.single.trackId, 1);
    });

    test('someone already being tracked does not cancel it', () {
      final run = _Run();
      run.feed(3, (_) => [_person(), _person(x: 0.7)]);
      run.feed(11, (_) => [_person(x: 0.7)]);
      expect(run.last.alarms.single.trackId, 1);
    });

    test('one new track accounts for only one missing swimmer', () {
      final run = _Run();
      run.feed(3, (_) => [_person(x: 0.35), _person(x: 0.65)]);
      run.feed(2, (_) => []);
      run.feed(10, (_) => [_person(x: 0.5, y: 0.65)]);
      expect(run.last.alarms, hasLength(1));
    });

    test('ignores disappearances near the border', () {
      // 0.12 from the left edge: within one box size (0.14).
      final run = _Run();
      run.feed(3, (_) => [_person(x: 0.22)]);
      run.feed(15, (_) => []);
      expect(run.last.missing, isEmpty);
      expect(run.highest, AlertLevel.none);
    });

    test('a single-frame detection is not a swimmer', () {
      final run = _Run();
      run.feed(0.1, (_) => [_person()]);
      run.feed(15, (_) => []);
      expect(run.highest, AlertLevel.none);
    });

    test('a pause in the frames is not a disappearance', () {
      final run = _Run();
      run.feed(3, (_) => [_person()]);
      final snapshot = run.monitor.process(
        [],
        now: 60,
        aspectRatio: 9 / 16,
        settings: run.settings,
        zone: _zone,
      );
      expect(snapshot.level, AlertLevel.none);
    });
  });

  test('out_of_water is shown but never tracked', () {
    final run = _Run();
    run.feed(
      5,
      (_) => [_person(state: SwimmerState.outOfWater, confidence: 0.9)],
    );
    expect(run.last.people, isEmpty);
    expect(run.last.bystanders, hasLength(1));
    run.feed(15, (_) => []);
    expect(run.highest, AlertLevel.none);
  });

  test('without a pool zone no rule applies', () {
    final run = _Run()..zone = _zone.copyWith(enabled: false);
    run.feed(5, (_) => [_drowning()]);
    expect(run.last.people.single.monitored, isFalse);
    run.feed(15, (_) => []);
    expect(run.highest, AlertLevel.none);
  });

  test('the mask drops people whose bottom-center is outside', () {
    final run = _Run();
    run.feed(5, (_) => [_person(y: 0.95)]);
    expect(run.last.people, isEmpty);
  });

  group('stationary rule', () {
    test('does nothing when switched off', () {
      final run = _Run();
      run.feed(25, (_) => [_person()]);
      expect(run.highest, AlertLevel.none);
    });

    test('warns at half time, then alarms when on', () {
      // An 8 s timer; it counts from when the track is armed (1.5 s), so
      // the warning comes at 5.5 s and the alarm at 9.5 s.
      final run = _Run(settings: const GuardianSettings(stationarySeconds: 8));
      run.feed(5, (_) => [_person()]);
      expect(run.last.level, AlertLevel.none);
      run.feed(1, (_) => [_person()]);
      expect(run.last.level, AlertLevel.warning);
      expect(run.last.warning!.status, startsWith('STILL '));
      run.feed(4, (_) => [_person()]);
      expect(run.last.alarms.single.reason, AlarmReason.stationary);
    });
  });

  test('skeletons are drawn only for tracked swimmers', () {
    PersonPose pose(double x) => PersonPose(
      box: _person(x: x).box,
      confidence: 0.9,
      keypoints: [],
    );
    final onSwimmer = pose(0.5);
    final run = _Run();
    run.feed(1, (_) => [_person()]);
    expect(posesOfSwimmers([pose(0.2), onSwimmer], run.last.people), [
      onSwimmer,
    ]);
  });
}
