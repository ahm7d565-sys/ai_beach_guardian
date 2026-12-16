import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pipeline_debug_log.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/pool_view.dart';
import 'package:ai_beach_guardian/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _zone = PoolZone(
  points: [
    Offset(0.1, 0.1),
    Offset(0.9, 0.1),
    Offset(0.9, 0.9),
    Offset(0.1, 0.9),
  ],
  enabled: true,
);

Detection _person({
  double x = 0.5,
  double y = 0.5,
  double confidence = 0.8,
  SwimmerState state = SwimmerState.swimming,
  bool fromPersonNet = false,
}) => Detection(
  box: Rect.fromLTRB(x - 0.05, y - 0.1, x + 0.05, y),
  confidence: confidence,
  state: state,
  fromPersonNet: fromPersonNet,
);

/// Feeds a monitor at 10 frames per second.
class _Run {
  _Run([this.settings = const GuardianSettings(submersionSeconds: 5)]);

  final GuardianSettings settings;
  final monitor = GuardianMonitor.rulesOnly();
  int _frame = 0;
  AlertLevel highest = AlertLevel.none;
  late MonitorSnapshot last;

  void feed(double seconds, List<Detection> Function(double t) detections) {
    for (var i = 0; i < (seconds * 10).round(); i++, _frame++) {
      final now = _frame / 10;
      last = monitor.process(
        detections(now),
        now: now,
        aspectRatio: 9 / 16,
        settings: settings,
        zone: _zone,
      );
      if (last.level.index > highest.index) highest = last.level;
    }
  }
}

void main() {
  group('false alarm guards', () {
    test('a two-frame false positive that vanishes never alarms', () {
      final run = _Run();
      run.feed(0.2, (_) => [_person()]);
      expect(run.last.people, hasLength(1), reason: 'confirmed and drawn');
      run.feed(15, (_) => []);
      expect(run.last.missing, isEmpty);
      expect(run.highest, AlertLevel.none);
    });

    test('a swimmer followed long enough still alarms when gone', () {
      final run = _Run();
      run.feed(2, (_) => [_person()]);
      expect(run.last.people.single.armed, isTrue);
      run.feed(5.2, (_) => []);
      expect(run.last.alarms.single.reason, AlarmReason.submerged);
    });

    test('a person found only by the safety net never raises Level 2', () {
      final run = _Run(const GuardianSettings(submersionSeconds: 5));
      run.feed(12, (_) => [_person(fromPersonNet: true)]);
      expect(run.last.people.single.armed, isFalse);
      run.feed(10, (_) => []);
      expect(run.highest, AlertLevel.none);
    });

    test('a still object held only by weak detections never alarms', () {
      final run = _Run();
      run.feed(0.3, (_) => [_person()]);
      // Below the 0.35 swimming threshold from now on.
      run.feed(20, (_) => [_person(confidence: 0.2)]);
      expect(run.last.people, hasLength(1));
      expect(run.highest.index, lessThan(AlertLevel.alarm.index));
    });

    test('a still swimmer with confident detections still alarms', () {
      final run = _Run();
      // The default 12 s timer, counted from arming (1.5 s).
      run.feed(14, (_) => [_person()]);
      expect(run.last.alarms.single.reason, AlarmReason.stationary);
      // Acknowledging clears the alarm and restarts the timers.
      expect(run.monitor.acknowledge().level, AlertLevel.none);
    });

    test('without any detection nothing is ever raised', () {
      final run = _Run();
      run.feed(30, (_) => []);
      expect(run.highest, AlertLevel.none);
      expect(run.last.alarms, isEmpty);
    });
  });

  group('sustained drowning', () {
    Detection drowning({bool fromPersonNet = false}) =>
        _person(state: SwimmerState.drowning, fromPersonNet: fromPersonNet);
    const settings = GuardianSettings(stationaryRule: false);

    test('a dip below the threshold restarts the countdown', () {
      final run = _Run(settings);
      run.feed(4, (_) => [drowning()]);
      expect(run.last.level, AlertLevel.warning);
      // Swimming for 1 s brings the 2 s average under 0.50.
      run.feed(1, (_) => [_person()]);
      expect(run.last.level, AlertLevel.none);
      run.feed(3, (_) => [drowning()]);
      expect(run.highest, AlertLevel.warning);
      run.feed(2, (_) => [drowning()]);
      expect(run.last.alarms.single.reason, AlarmReason.drowning);
    });

    test('acknowledging needs the full time again before re-alarming', () {
      final run = _Run(settings);
      run.feed(6, (_) => [drowning()]);
      expect(run.last.level, AlertLevel.alarm);
      expect(run.monitor.acknowledge().level, AlertLevel.none);
      run.feed(4.8, (_) => [drowning()]);
      expect(run.last.level, AlertLevel.warning);
      run.feed(0.2, (_) => [drowning()]);
      expect(run.last.level, AlertLevel.alarm);
    });

    test('a single drowning frame among swimming never alarms', () {
      final run = _Run(settings);
      run.feed(20, (t) => [(t * 10).round() % 5 == 0 ? drowning() : _person()]);
      expect(run.highest, AlertLevel.none);
    });
  });

  group('overlay', () {
    test('unconfirmed and outside-zone detections are still drawn', () {
      final run = _Run();
      run.feed(0.1, (_) => [_person(), _person(y: 0.95)]);
      final sightings = run.last.sightings;
      expect(sightings, hasLength(2));
      expect(sightings.map((s) => s.insideZone), [true, false]);
      expect(sightingTag(sightings.last), 'swimming · 80% · outside zone');
      // Once confirmed, the swimmer is a tracked person instead.
      run.feed(0.1, (_) => [_person(), _person(y: 0.95)]);
      expect(run.last.people, hasLength(1));
      expect(run.last.sightings.single.insideZone, isFalse);
    });

    test('labels carry the confidence; colors follow the state', () {
      final run = _Run(const GuardianSettings(stationaryRule: false));
      run.feed(0.5, (_) => [_person(confidence: 0.82)]);
      var person = run.last.people.single;
      expect(person.tag, '#1 · SWIMMING · 82%');
      expect(trackColor(person), AppColors.safe);

      run.feed(0.5, (_) => [_person(state: SwimmerState.drowning)]);
      person = run.last.people.single;
      expect(person.level, AlertLevel.none);
      expect(person.tag, '#1 · DROWNING? · 80%');
      expect(trackColor(person), AppColors.warning, reason: 'checking');

      run.feed(2, (_) => [_person(state: SwimmerState.drowning)]);
      person = run.last.people.single;
      expect(person.level, AlertLevel.warning);
      expect(person.tag, startsWith('#1 · DROWNING · 80% · AVG '));
      expect(trackColor(person), AppColors.warning);
    });

    testWidgets('frames of another aspect ratio match the preview long side', (
      tester,
    ) async {
      final child = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: SizedBox(
            width: 90,
            height: 160,
            child: FrameFit(
              frameAspectRatio: 3 / 4,
              child: SizedBox.expand(key: child),
            ),
          ),
        ),
      );
      // A 3:4 stream under a 9:16 preview: same height, wider, centred.
      expect(tester.getSize(find.byKey(child)), const Size(120, 160));
      expect(
        tester.getCenter(find.byKey(child)),
        tester.getCenter(find.byType(FrameFit)),
      );
    });
  });

  test('the debug log names shapes, counts, top detections and state', () {
    final run = _Run();
    run.feed(0.5, (_) => [_person()]);
    final text = describePipeline(
      DetectionResult(
        detections: [
          _person(confidence: 0.4),
          _person(x: 0.3, state: SwimmerState.drowning),
          _person(x: 0.7, confidence: 0.6, fromPersonNet: true),
          _person(x: 0.2, confidence: 0.2),
        ],
        angle: CameraAngle.side,
        imageWidth: 720,
        imageHeight: 1280,
        topScore: 0.8,
        inferenceTime: Duration.zero,
        totalTime: Duration.zero,
        personNet: true,
        inputShape: const [1, 3, 448, 448],
        outputShape: const [1, 6, 4116],
        rawCount: 12,
        nmsCount: 3,
        personRawCount: 5,
        personNmsCount: 1,
      ),
      run.last,
      run.settings,
      source: 'Test',
    );
    expect(text, contains('in=[1, 3, 448, 448] out=[1, 6, 4116]'));
    expect(text, contains('detector raw=12 nms=3'));
    expect(text, contains('person net raw=5 nms=1'));
    expect(
      text,
      contains(
        'top3: cls=1 drowning 0.80 [0.25, 0.40, 0.35, 0.50]; '
        'cls=0 person 0.60',
      ),
    );
    expect(text, contains('level=none zone=on alarms=[]'));
    expect(text, contains('#1 swimming 0.80 level=none'));
  });
}
