import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:ai_beach_guardian/config/detection_config.dart';
import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/services/verification.dart';
import 'package:ai_beach_guardian/services/water_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _zone = PoolZone(
  points: [
    Offset(0.02, 0.02),
    Offset(0.98, 0.02),
    Offset(0.98, 0.98),
    Offset(0.02, 0.98),
  ],
  enabled: true,
  landscape: true,
);

/// A 320x180 picture painted by [color], as `(r, g, b)` per pixel.
RgbaFrame _frame((int, int, int) Function(int x, int y) color) {
  const width = 320, height = 180;
  final bytes = Uint8List(4 * width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (r, g, b) = color(x, y);
      final i = 4 * (y * width + x);
      bytes[i] = r;
      bytes[i + 1] = g;
      bytes[i + 2] = b;
      bytes[i + 3] = 255;
    }
  }
  return RgbaFrame(bytes: bytes, width: width, height: height);
}

/// Rippled pool water, a beige room, and a flat blue wall.
(int, int, int) _ripples(int x, int y) {
  final light = (x ~/ 5 + y ~/ 4).isEven ? 25 : -25;
  return (60 + light, 180 + light, 210 + light);
}

final _pool = WaterMap.of(_frame(_ripples));
final _room = WaterMap.of(
  _frame((x, y) => (x ~/ 9).isEven ? (190, 170, 140) : (120, 100, 80)),
);
final _blueWall = WaterMap.of(_frame((_, _) => (60, 120, 200)));

/// The left half is water, the right half a deck.
final _half = WaterMap.of(
  _frame((x, y) => x < 160 ? _ripples(x, y) : (205, 190, 165)),
);

const _spot = Rect.fromLTRB(0.45, 0.4, 0.55, 0.65);

Detection _d(Rect box, SwimmerState state, {bool net = false}) =>
    Detection(box: box, confidence: 0.8, state: state, fromPersonNet: net);

class _Run {
  _Run({this.hold = false});

  final bool hold;
  late final GuardianMonitor monitor = GuardianMonitor(
    clock: () => Duration(milliseconds: 100 * frame),
  );
  int frame = 0;
  AlertLevel highest = AlertLevel.none;
  late MonitorSnapshot last;

  void feed(
    double seconds,
    List<Detection> detections, {
    List<Detection>? persons,
    WaterMap? water,
    GuardianSettings settings = const GuardianSettings(),
  }) {
    for (var i = 0; i < (seconds * 10).round(); i++, frame++) {
      last = monitor.process(
        detections,
        now: frame / 10,
        aspectRatio: 16 / 9,
        settings: settings,
        zone: _zone,
        water: water ?? _pool,
        persons: persons ?? [for (final d in detections) _asPerson(d.box)],
        holdAlarms: hold,
      );
      if (last.level.index > highest.index) highest = last.level;
    }
  }
}

Detection _asPerson(Rect box) =>
    Detection(box: box, confidence: 0.6, fromPersonNet: true);

void main() {
  final drowning = [_d(_spot, SwimmerState.drowning)];
  final swimming = [_d(_spot, SwimmerState.swimming)];

  group('water', () {
    test('pool colors count, indoor colors do not', () {
      // Sampled from real pool footage.
      for (final (r, g, b) in [
        (6, 212, 254),
        (108, 217, 228),
        (71, 177, 187),
      ]) {
        expect(isWaterColor(r / 255, g / 255, b / 255), isTrue);
      }
      for (final (r, g, b) in [
        (217, 205, 178), // tiles
        (200, 205, 212), // white wall, cool light
        (200, 140, 110), // skin
        (40, 42, 45), // black screen
        (90, 130, 60), // grass
      ]) {
        expect(isWaterColor(r / 255, g / 255, b / 255), isFalse);
      }
    });

    test('measures the zone and the margin around a person', () {
      expect(_pool.measure().coverage, 1);
      expect(_room.measure().coverage, 0);
      expect(_half.measure().coverage, closeTo(0.5, 0.02));
      expect(_pool.around(_spot), 1);
      expect(_half.around(const Rect.fromLTRB(0.7, 0.4, 0.8, 0.6)), 0);
      // A neighbour is not dry land.
      expect(
        _half.around(
          const Rect.fromLTRB(0.40, 0.4, 0.50, 0.6),
          others: const [Rect.fromLTRB(0.50, 0.2, 0.60, 0.8)],
        ),
        1,
      );
    });
  });

  group('gates', () {
    test('a real drowning in a pool still alarms', () {
      final run = _Run()..feed(12, drowning);
      expect(run.last.alarms.single.reason, AlarmReason.drowning);
      expect(run.last.poolDetected, isTrue);
    });

    test('a room is Standby: nothing ever warns or alarms', () {
      for (final water in [_room, _blueWall]) {
        final run = _Run()
          ..feed(30, drowning, water: water)
          ..feed(15, const [], water: water);
        expect(run.last.poolDetected, isFalse);
        expect(run.highest, AlertLevel.none);
      }
    });

    test('a missing water map counts as no pool', () {
      final monitor = GuardianMonitor();
      late MonitorSnapshot last;
      for (var i = 0; i < 200; i++) {
        last = monitor.process(
          drowning,
          now: i / 10,
          aspectRatio: 16 / 9,
          settings: const GuardianSettings(),
          zone: _zone,
          persons: [_asPerson(_spot)],
        );
      }
      expect(last.poolDetected, isFalse);
      expect(last.alarms, isEmpty);
    });

    test('a person beside the water never alarms', () {
      const deck = Rect.fromLTRB(0.7, 0.3, 0.78, 0.7);
      final run = _Run()
        ..feed(30, [_d(deck, SwimmerState.drowning)], water: _half)
        ..feed(10, const [], water: _half);
      expect(run.last.poolDetected, isTrue);
      expect(run.highest, AlertLevel.none);
    });

    test('what the person net does not see as human alarms only in water', () {
      // Beside the water, or at its edge, the net has to agree.
      for (final box in const [
        Rect.fromLTRB(0.7, 0.4, 0.8, 0.65),
        Rect.fromLTRB(0.45, 0.4, 0.52, 0.65),
      ]) {
        final run = _Run()
          ..feed(
            30,
            [_d(box, SwimmerState.drowning)],
            persons: const [],
            water: _half,
          )
          ..feed(10, const [], water: _half);
        expect(run.last.poolDetected, isTrue);
        expect(run.highest, AlertLevel.none, reason: '$box');
      }
      // Inside it, the drowning model is believed.
      final inside = _Run()..feed(12, drowning, persons: const []);
      expect(inside.last.alarms.single.reason, AlarmReason.drowning);
      // Nor a ball held by a person, who is far larger.
      const ball = Rect.fromLTRB(0.48, 0.5, 0.51, 0.55);
      final held = _Run()
        ..feed(
          30,
          [_d(ball, SwimmerState.drowning)],
          persons: [_asPerson(const Rect.fromLTRB(0.4, 0.3, 0.6, 0.8))],
        );
      expect(held.highest, AlertLevel.none);
    });

    test('specks, strips and whole-frame boxes are not people', () {
      for (final box in const [
        Rect.fromLTRB(0.5, 0.5, 0.51, 0.515),
        Rect.fromLTRB(0.1, 0.5, 0.9, 0.55),
        Rect.fromLTRB(0.02, 0.02, 0.98, 0.98),
      ]) {
        final run = _Run()..feed(20, [_d(box, SwimmerState.drowning)]);
        expect(run.last.people, isEmpty, reason: '$box');
      }
    });

    test('the person net alone catches a still swimmer, as a fallback', () {
      final run = _Run()..feed(20, [_asPerson(_spot)]);
      expect(run.last.alarms.single.reason, AlarmReason.stationary);
    });

    test('a steadily tracked swimmer who vanishes alarms', () {
      final run = _Run()
        ..feed(10, swimming)
        ..feed(7, const []);
      expect(run.last.alarms.single.reason, AlarmReason.submerged);
    });

    test('one the detector kept losing does not', () {
      const settings = GuardianSettings(stationaryRule: false);
      final run = _Run()..feed(1, swimming, settings: settings);
      // From now on in one frame out of five.
      for (var i = 0; i < 40; i++) {
        run
          ..feed(0.1, swimming, settings: settings)
          ..feed(0.4, const [], settings: settings);
      }
      expect(run.last.people, isNotEmpty);
      run.feed(15, const [], settings: settings);
      expect(run.highest, AlertLevel.none);
    });

    test('nothing alarms in the startup grace period', () {
      final run = _Run()..feed(3.9, drowning);
      expect(run.last.graceSeconds, greaterThan(0));
      expect(run.highest, AlertLevel.none);
      // Someone who left the picture meanwhile is not missing.
      run.feed(15, const []);
      expect(run.highest, AlertLevel.none);
    });

    test('turning the camera away from the pool drops to Standby', () {
      final run = _Run()..feed(6, swimming);
      expect(run.last.poolDetected, isTrue);
      run.feed(20, const [], water: _room);
      expect(run.last.poolDetected, isFalse);
      expect(run.last.alarms, isEmpty);
    });

    test('an acknowledged swimmer stays quiet for the cooldown', () {
      final run = _Run()..feed(12, drowning);
      expect(run.last.level, AlertLevel.alarm);
      run.monitor.acknowledge();
      run.feed(ALERT_COOLDOWN_SECONDS - 0.5, drowning);
      expect(run.last.alarms, isEmpty);
      run.feed(1, drowning);
      expect(run.last.alarms, hasLength(1));
    });
  });

  group('stillness', () {
    test('a short dip keeps the timer, a longer one restarts it', () {
      final weak = [
        const Detection(
          box: _spot,
          confidence: 0.40,
          state: SwimmerState.swimming,
        ),
      ];
      final run = _Run()
        ..feed(12, swimming)
        ..feed(0.5, weak)
        ..feed(1, swimming);
      final before = run.last.people.single.stillTime!;
      expect(before, greaterThan(8));
      run
        ..feed(1.5, weak)
        ..feed(1, swimming);
      expect(run.last.people.single.stillTime, lessThan(1.1));
    });

    test('real movement resets it', () {
      final run = _Run();
      for (var i = 0; i < 300; i++) {
        // Back and forth, two body sizes in three seconds.
        final x = 0.3 + 0.4 * ((i % 60) < 30 ? i % 60 : 60 - i % 60) / 30;
        run.feed(0.1, [
          _d(Rect.fromLTWH(x, 0.4, 0.1, 0.25), SwimmerState.swimming),
        ]);
      }
      expect(run.highest, AlertLevel.none);
    });
  });

  group('second stage', () {
    const fine = Verification.ai(
      isPoolScene: true,
      isHumanInWater: true,
      isInDanger: false,
      confidence: 0.9,
      reason: 'Standing upright.',
    );
    const danger = Verification.ai(
      isPoolScene: true,
      isHumanInWater: true,
      isInDanger: true,
      confidence: 0.9,
      reason: 'Face down.',
    );

    test('a candidate does not sound until it is confirmed', () {
      final run = _Run(hold: true)..feed(12, drowning);
      expect(run.last.alarms, isEmpty);
      expect(run.last.level, AlertLevel.warning);
      final candidate = run.last.pending.single;
      final confirmed = run.monitor.resolve(candidate, danger);
      expect(confirmed.alarms.single.verification, danger);
      expect(confirmed.pending, isEmpty);
      // A second answer changes nothing.
      expect(run.monitor.resolve(candidate, fine).alarms, hasLength(1));
    });

    test('a dismissed one is asked about again after the cooldown', () {
      final run = _Run(hold: true)..feed(12, drowning);
      final after = run.monitor.resolve(run.last.pending.single, fine);
      expect(after.alarms, isEmpty);
      expect(after.dismissal, fine);
      run.feed(GEMINI_COOLDOWN_SECONDS - 0.5, drowning);
      expect(run.last.pending, isEmpty);
      run.feed(1, drowning);
      expect(run.last.pending, hasLength(1));
    });

    test('a dismissed swimmer who then goes under is a new candidate', () {
      final run = _Run(hold: true)..feed(12, drowning);
      run.monitor.resolve(run.last.pending.single, fine);
      run.feed(6.5, const []);
      expect(run.last.pending.single.reason, AlarmReason.submerged);
      expect(run.last.missing, hasLength(1), reason: 'still marked');
    });
  });

  test('an edited config default replaces older saved settings', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const saved = GuardianSettings(
      cameraAngle: CameraAngle.overhead,
      stationarySeconds: 20,
      waterMinRatio: 0.05,
      geminiVerifier: false,
    );
    await SettingsStore().saveSettings(saved);
    expect(await SettingsStore().loadSettings(), saved);
    await SharedPreferencesAsync().setString('configSignature', 'older');
    final loaded = await SettingsStore().loadSettings();
    expect(loaded.stationarySeconds, STILLNESS_SECONDS);
    expect(loaded.cameraAngle, CameraAngle.overhead);
  });
}
