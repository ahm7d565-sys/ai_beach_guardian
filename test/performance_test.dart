import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pipeline_debug_log.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/services/stage_times.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/monitor_hud.dart';
import 'package:ai_beach_guardian/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _zone = PoolZone(
  points: [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)],
  enabled: true,
  landscape: true,
);

const _settings = GuardianSettings(stationaryRule: false);

Detection _person(Rect box, double confidence) =>
    Detection(box: box, confidence: confidence, fromPersonNet: true);

Detection _swimmer(Rect box, double confidence) =>
    Detection(box: box, confidence: confidence);

TrackedPerson _tracked({
  AlertLevel level = AlertLevel.none,
  SwimmerState state = SwimmerState.swimming,
}) => TrackedPerson(
  id: 3,
  detection: Detection(
    box: const Rect.fromLTRB(0.1, 0.1, 0.2, 0.3),
    confidence: 0.82,
    state: state,
  ),
  level: level,
  monitored: true,
);

void main() {
  group('compact labels', () {
    test('small calm boxes in a crowd get short labels', () {
      final calm = _tracked();
      expect(personLabel(calm, 120), calm.tag);
      expect(personLabel(calm, 50), '#3 · 82%');
      expect(personLabel(calm, 20), '#3');
      // A lone box overlaps nobody.
      expect(personLabel(calm, 20, crowded: false), calm.tag);
      // Drowning class not yet confirmed keeps its mark.
      expect(
        personLabel(_tracked(state: SwimmerState.drowning), 50),
        '#3? · 82%',
      );
    });

    test('warnings and alarms always keep the full label', () {
      for (final level in [AlertLevel.warning, AlertLevel.alarm]) {
        final person = _tracked(level: level, state: SwimmerState.drowning);
        expect(personLabel(person, 10), person.tag);
      }
    });

    test('untracked boxes shrink to the score, or nothing', () {
      const sighting = Sighting(
        Detection(box: Rect.fromLTRB(0, 0, 0.1, 0.1), confidence: 0.25),
        insideZone: false,
      );
      expect(sightingLabel(sighting, 100), sightingTag(sighting));
      expect(sightingLabel(sighting, 50), '25%');
      expect(sightingLabel(sighting, 20), '');
    });
  });

  group('Balanced mode', () {
    const spot = Rect.fromLTRB(0.4, 0.4, 0.46, 0.52);

    test('a safety-net track is held, not lost, on skipped frames', () {
      final monitor = GuardianMonitor.rulesOnly();
      late MonitorSnapshot last;
      for (var i = 0; i < 60; i++) {
        final ran = i.isEven;
        last = monitor.process(
          ran ? [_person(spot, 0.6)] : const [],
          now: i / 10,
          aspectRatio: 16 / 9,
          settings: _settings,
          zone: _zone,
          personNetSkipped: !ran,
        );
        if (i > 2) {
          expect(last.people.single.lostSeconds, 0, reason: 'frame $i');
        }
      }
      expect(last.missing, isEmpty);
      expect(last.alarms, isEmpty);
    });

    test('with the net switched off, the same track is lost', () {
      final monitor = GuardianMonitor.rulesOnly();
      for (var i = 0; i < 10; i++) {
        monitor.process(
          [_person(spot, 0.6)],
          now: i / 10,
          aspectRatio: 16 / 9,
          settings: _settings,
          zone: _zone,
        );
      }
      final last = monitor.process(
        const [],
        now: 1.0,
        aspectRatio: 16 / 9,
        settings: _settings,
        zone: _zone,
      );
      // Lost, not held; and as it was never armed, it is not drawn either.
      expect(last.people, isEmpty);
    });

    test('skipping the net never hides a swimmer the detector lost', () {
      final monitor = GuardianMonitor.rulesOnly();
      late MonitorSnapshot last;
      // Armed by the drowning detector itself.
      for (var i = 0; i < 30; i++) {
        last = monitor.process(
          [_swimmer(spot, 0.8)],
          now: i / 10,
          aspectRatio: 16 / 9,
          settings: _settings,
          zone: _zone,
          personNetSkipped: i.isOdd,
        );
      }
      expect(last.people.single.armed, isTrue);
      // Gone, while the net keeps being skipped every 2nd frame.
      for (var i = 30; i < 110; i++) {
        last = monitor.process(
          const [],
          now: i / 10,
          aspectRatio: 16 / 9,
          settings: _settings,
          zone: _zone,
          personNetSkipped: i.isOdd,
        );
      }
      expect(last.alarms.map((a) => a.reason), [AlarmReason.submerged]);
    });
  });

  group('stage timings', () {
    final result = DetectionResult(
      detections: const [],
      angle: CameraAngle.side,
      imageWidth: 640,
      imageHeight: 480,
      topScore: 0.5,
      inferenceTime: const Duration(milliseconds: 310),
      totalTime: const Duration(milliseconds: 360),
      preprocessTime: const Duration(milliseconds: 22),
      decodeTime: const Duration(milliseconds: 3),
      personTime: const Duration(milliseconds: 90),
      personInferenceTime: const Duration(milliseconds: 70),
      personNet: true,
      backend: 'XNNPACK',
    );
    final times = StageTimes.of(
      result,
      source: const Duration(milliseconds: 1),
      track: const Duration(milliseconds: 2),
      total: const Duration(milliseconds: 370),
    );

    test('name every stage and the slowest one', () {
      expect(times.postprocessMs, 5);
      expect(times.bottleneck, 'drowningModel');
      expect(times.compact, 'pre 22 · det 310 · net 70 · post 5 ms');
      expect(
        times.describe(),
        'sourceMs=1 preprocessMs=22 drowningModelMs=310 personModelMs=70 '
        '(run 90, parallel) poseMs=- postprocessMs=5 totalMs=370 '
        'bottleneck=drowningModel',
      );
      final log = describePipeline(
        result,
        const MonitorSnapshot(),
        const GuardianSettings(),
        source: 'Test',
        times: times,
      );
      expect(log, contains('backend=XNNPACK'));
      expect(log, contains('  timing: sourceMs=1 preprocessMs=22'));
    });

    test('a skipped safety net is reported as such', () {
      expect(personNetState(result), 'on');
      final skipped = DetectionResult(
        detections: const [],
        angle: CameraAngle.side,
        imageWidth: 640,
        imageHeight: 480,
        topScore: 0,
        inferenceTime: Duration.zero,
        totalTime: Duration.zero,
        personNet: true,
        personSkipped: true,
      );
      expect(personNetState(skipped), 'on (skipped this frame)');
      expect(
        describePipeline(
          skipped,
          const MonitorSnapshot(),
          const GuardianSettings(),
          source: 'Test',
        ),
        contains('person net skipped (balanced)'),
      );
    });

    testWidgets('the performance pill shows the breakdown', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: PerfPill(
                model: 'z5cc',
                fps: 2.7,
                inferenceMs: times.totalMs,
                stages: times.compact,
              ),
            ),
          ),
        ),
      );
      expect(find.text('370 ms'), findsOneWidget);
      expect(find.text(times.compact), findsOneWidget);
    });
  });

  test('performance settings default to the safe, light choices', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const defaults = GuardianSettings();
    expect(defaults.fullSafetyNet, isFalse);
    expect(defaults.personNetEvery, GuardianSettings.balancedPersonEvery);
    expect(defaults.gpuDelegate, isFalse);
    expect(defaults.highResCamera, isFalse);
    expect(defaults.copyWith(fullSafetyNet: true).personNetEvery, 1);

    expect(await SettingsStore().loadSettings(), defaults);
    const changed = GuardianSettings(
      fullSafetyNet: true,
      gpuDelegate: true,
      highResCamera: true,
    );
    await SettingsStore().saveSettings(changed);
    expect(await SettingsStore().loadSettings(), changed);
  });
}
