import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_beach_guardian/config/detection_config.dart';
import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/human_gate.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/services/video_frames.dart';
import 'package:ai_beach_guardian/services/water_scene.dart';
import 'package:ai_beach_guardian/state/display_settings.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/alert_overlay.dart';
import 'package:ai_beach_guardian/widgets/detection_overlay.dart';
import 'package:ai_beach_guardian/widgets/monitor_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

typedef _Rgb = (int, int, int);

const _width = 320, _height = 180;

RgbaFrame _frame(_Rgb Function(double x, double y) color) {
  final bytes = Uint8List(4 * _width * _height);
  for (var y = 0; y < _height; y++) {
    for (var x = 0; x < _width; x++) {
      final (r, g, b) = color(x / _width, y / _height);
      bytes.setAll(4 * (y * _width + x), [r, g, b, 255]);
    }
  }
  return RgbaFrame(bytes: bytes, width: _width, height: _height);
}

int _wave(double x, double y) =>
    ((x * 64).floor() + (y * 45).floor()).isEven ? 22 : -22;

/// Turquoise, with the colors of real pool footage.
_Rgb _pool(double x, double y) {
  final w = _wave(x, y);
  return (70 + w, 190 + w, 215 + w);
}

/// A pale blue sky, trees, a pool, and a tiled deck, from top to bottom.
_Rgb _outdoor(double x, double y) => y < 0.28
    ? (150, 190, 222)
    : y < 0.38
    ? (45, 60, 35)
    : y < 0.75
    ? _pool(x, y)
    : (215, 203, 178);

_Rgb _room(double x, double y) =>
    (x * 20).floor().isEven ? (190, 170, 140) : (205, 208, 212);

final _outdoorWater = WaterMap.of(_frame(_outdoor));
final _roomWater = WaterMap.of(_frame(_room));

/// The treeline behind the pool, as the drowning model really reports it.
const _trees = Detection(
  box: Rect.fromLTRB(0.05, 0.18, 0.8, 0.40),
  confidence: 0.84,
  state: SwimmerState.drowning,
);

/// Lying on their back: a wide, flat box in the middle of the pool.
const _floating = Rect.fromLTRB(0.42, 0.52, 0.58, 0.60);

Detection _d(
  Rect box, {
  double confidence = 0.7,
  SwimmerState state = SwimmerState.swimming,
  bool net = false,
}) => Detection(
  box: box,
  confidence: confidence,
  state: state,
  fromPersonNet: net,
);

/// 5 frames a second, without any hand-drawn zone.
class _Run {
  Duration real = Duration.zero;
  late final GuardianMonitor monitor = GuardianMonitor(clock: () => real);
  double now = 0;
  AlertLevel highest = AlertLevel.none;
  late MonitorSnapshot last;

  void feed(
    double seconds,
    List<Detection> detections,
    WaterMap water, {
    List<Detection>? persons,
    PoolZone zone = const PoolZone(),
  }) {
    for (var i = 0; i < (seconds * 5).round(); i++) {
      last = monitor.process(
        detections,
        now: now,
        aspectRatio: 16 / 9,
        settings: const GuardianSettings(),
        zone: zone,
        water: water,
        persons:
            persons ??
            [for (final d in detections) _d(d.box, confidence: 0.5, net: true)],
      );
      now += 0.2;
      real += const Duration(milliseconds: 200);
      if (last.level.index > highest.index) highest = last.level;
    }
  }
}

void main() {
  group('1: monitoring starts by itself on a pool', () {
    test('a still floating person without any drawn zone raises the alarm', () {
      final run = _Run()..feed(2, [_d(_floating)], _outdoorWater);
      expect(monitorStatus(run.last), MonitorStatus.starting);
      expect(run.last.people.single.tag, isNot(contains('NOT MONITORED')));
      run.feed(4, [_d(_floating)], _outdoorWater);
      expect(monitorStatus(run.last), MonitorStatus.safe);
      expect(monitorNotice(run.last, personNet: true), isNull);
      expect(run.last.autoZone, isTrue);
      final person = run.last.people.single;
      expect(person.monitored, isTrue);
      expect(person.tag, isNot(contains('NOT MONITORED')));
      final before = person.stillTime!;
      run.feed(5, [_d(_floating)], _outdoorWater);
      expect(run.last.people.single.stillTime, closeTo(before + 5, 0.01));
      expect(run.last.level, AlertLevel.warning);
      run.feed(8, [_d(_floating)], _outdoorWater);
      final alarm = run.last.alarms.single;
      expect(alarm.reason, AlarmReason.stationary);
      expect(alarm.seconds, closeTo(STILLNESS_SECONDS, 0.3));
    });

    test('the same person in a dry room: Standby, nothing for a minute', () {
      final run = _Run()
        ..feed(30, [_d(_floating)], _roomWater)
        ..feed(30, [_d(_floating, state: SwimmerState.drowning)], _roomWater);
      expect(monitorStatus(run.last), MonitorStatus.standby);
      expect(run.highest, AlertLevel.none);
    });

    test('a blue shirt in a room is not a pool', () {
      const person = Rect.fromLTRB(0.3, 0.2, 0.7, 1);
      final water = WaterMap.of(
        _frame(
          (x, y) => x > 0.32 && x < 0.68 && y > 0.45
              ? (40 + _wave(x, y), 90 + _wave(x, y), 190 + _wave(x, y))
              : _room(x, y),
        ),
      );
      expect(water.measure().coverage, greaterThan(WATER_SCENE_MIN_RATIO / 2));
      final run = _Run()..feed(30, [_d(person)], water);
      expect(monitorStatus(run.last), MonitorStatus.standby);
      expect(run.highest, AlertLevel.none);
    });

    test('a drawn zone is used instead of the automatic one', () {
      const zone = PoolZone(
        points: [
          Offset(0.02, 0.4),
          Offset(0.3, 0.4),
          Offset(0.3, 0.74),
          Offset(0.02, 0.74),
        ],
        enabled: true,
        landscape: true,
      );
      final run = _Run()..feed(30, [_d(_floating)], _outdoorWater, zone: zone);
      expect(run.last.autoZone, isFalse);
      expect(run.last.maskActive, isTrue);
      expect(run.last.people, isEmpty, reason: 'outside the drawn zone');
    });

    test('someone standing on the deck in front of the pool never alarms', () {
      const deck = Rect.fromLTRB(0.45, 0.45, 0.53, 0.80);
      final run = _Run()..feed(40, [_d(deck)], _outdoorWater);
      expect(run.highest, AlertLevel.none);
    });
  });

  group('1b: water colors', () {
    test('the pool is found, the sky is not part of it', () {
      final rect = _outdoorWater.poolRect!;
      expect(rect.top, closeTo(0.38, 0.03));
      expect(rect.bottom, closeTo(0.75, 0.03));
      expect(_outdoorWater.measure().coverage, closeTo(0.37, 0.03));
    });

    test('glare, deep blue and turquoise are water', () {
      // A third of the surface is washed out to pale cyan or white.
      final glare = WaterMap.of(
        _frame(
          (x, y) => math.sin(x * 60) + math.sin(y * 50) > 0.6
              ? ((x * 10).floor().isEven ? (215, 238, 242) : (252, 254, 254))
              : _pool(x, y),
        ),
      );
      expect(glare.measure().coverage, greaterThan(0.85));
      for (final (r, g, b) in const [
        (20, 70, 160), // deep blue
        (0, 150, 200), // blue
        (64, 224, 208), // turquoise
        (90, 200, 190), // green-blue
      ]) {
        expect(isWaterColor(r / 255, g / 255, b / 255), isTrue);
      }
    });

    test('white and pale walls are not, whatever the light', () {
      for (final wall in const [(255, 255, 255), (222, 230, 238)]) {
        final map = WaterMap.of(_frame((_, _) => wall));
        expect(map.measure().coverage, 0);
        expect(map.poolRect, isNull);
      }
    });

    test('camera frames (YUV) give the same colors as RGB ones', () {
      // BT.601, full range: the turquoise (70, 190, 215).
      const r = 70, g = 190, b = 215;
      final y = (0.299 * r + 0.587 * g + 0.114 * b).round();
      final u = (128 + (b - y) / 1.772).round();
      final v = (128 + (r - y) / 1.402).round();
      Yuv420Frame frame(int u, int v) => Yuv420Frame(
        y: Uint8List(64 * 48)..fillRange(0, 64 * 48, y),
        u: Uint8List(32 * 24)..fillRange(0, 32 * 24, u),
        v: Uint8List(32 * 24)..fillRange(0, 32 * 24, v),
        width: 64,
        height: 48,
        yRowStride: 64,
        uvRowStride: 32,
        uvPixelStride: 1,
        rotation: 90,
      );
      expect(WaterMap.of(frame(u, v)).water.every((c) => c == 1), isTrue);
      // Swapped planes would turn the pool orange.
      expect(WaterMap.of(frame(v, u)).water.every((c) => c == 0), isTrue);
    });
  });

  group('2: the startup period is real time', () {
    test('4 real seconds, however slowly frames arrive', () {
      var real = Duration.zero;
      final monitor = GuardianMonitor(clock: () => real);
      MonitorSnapshot frame(double videoTime) => monitor.process(
        const [],
        now: videoTime,
        aspectRatio: 16 / 9,
        settings: const GuardianSettings(),
        zone: const PoolZone(),
        water: _outdoorWater,
      );
      // The reported case: 0.2 s of video takes 0.85 s to analyze.
      expect(frame(0).graceSeconds, 4);
      real = const Duration(milliseconds: 850);
      expect(frame(0.2).graceSeconds, closeTo(3.15, 1e-6));
      // It also counts down between two frames.
      real = const Duration(milliseconds: 3900);
      expect(monitor.refresh().graceSeconds, closeTo(0.1, 1e-6));
      real = const Duration(seconds: 4);
      expect(frame(0.8).graceSeconds, 0);
    });

    test('a test video keeps up with real time by skipping frames', () {
      Duration ms(int v) => Duration(milliseconds: v);
      Duration next(int shown, int playhead) => nextVideoPosition(
        shown: ms(shown),
        playhead: ms(playhead),
        step: ms(100),
      );
      expect(next(1000, 1030), ms(1100), reason: 'fast phone: waits');
      expect(next(1000, 1850), ms(1850), reason: 'slow phone: skips');
      expect(next(1000, 4000), ms(2000), reason: 'never more than 1 s');
    });
  });

  group('3: only humans', () {
    test('trees behind the pool are neither drawn, tracked nor scored', () {
      // The person net sees two real people, far smaller than the treeline.
      final persons = [
        _d(const Rect.fromLTRB(0.10, 0.28, 0.13, 0.42), net: true),
        _d(const Rect.fromLTRB(0.55, 0.45, 0.58, 0.52), net: true),
      ];
      final run = _Run()..feed(30, [_trees], _outdoorWater, persons: persons);
      expect(run.last.people, isEmpty);
      expect(run.last.sightings, isEmpty);
      expect(run.highest, AlertLevel.none);
    });

    test('a drowning box on a human in the pool stays and alarms', () {
      final run = _Run()
        ..feed(12, [
          _d(_floating, state: SwimmerState.drowning),
        ], _outdoorWater);
      expect(run.last.alarms.single.reason, AlarmReason.drowning);
    });

    test('the human may be missed by the net for a moment', () {
      final gate = HumanGate()
        ..see([_d(_floating, confidence: 0.3, net: true)], 0);
      final box = [_d(_floating, state: SwimmerState.drowning)];
      gate.see(const [], 2);
      expect(gate.apply(box), hasLength(1));
      gate.see(const [], 2 + HUMAN_MEMORY_SECONDS);
      expect(gate.apply(box), isEmpty);
    });

    test('the net looks closer at boxes nobody has confirmed', () {
      final gate = HumanGate();
      const other = Rect.fromLTRB(0.7, 0.5, 0.76, 0.6);
      final boxes = [
        _d(other, confidence: 0.9),
        _d(_floating, state: SwimmerState.drowning),
        _d(const Rect.fromLTRB(0.2, 0.5, 0.26, 0.6)),
      ];
      List<Rect> looks(double now) => gate.nextLooks(
        now,
        aspectRatio: 16 / 9,
        isStrong: (d) => d.confidence >= 0.35,
      );
      gate.apply(boxes, water: _outdoorWater);
      final first = looks(0);
      expect(first, hasLength(CLOSER_LOOKS_PER_FRAME));
      // Drowning first, then the others in turn.
      expect(first[0].center.dx, closeTo(_floating.center.dx, 1e-6));
      expect(first[0].width, closeTo(3 * _floating.width, 1e-6));
      expect(first[1].contains(other.center), isTrue);
      expect(looks(0.4)[1].contains(const Offset(0.23, 0.55)), isTrue);
      // Not at trees, nor at anyone already known.
      gate.apply(
        [_trees, boxes[1]],
        water: _outdoorWater,
        verified: [_floating],
      );
      expect(looks(1), isEmpty);
    });

    test('what it finds there verifies the swimmer', () {
      final run = _Run();
      const closer = [
        Detection(box: _floating, confidence: 0.4, fromPersonNet: true),
      ];
      for (var i = 0; i < 100; i++) {
        run
          ..last = run.monitor.process(
            [_d(_floating)],
            now: run.now,
            aspectRatio: 16 / 9,
            settings: const GuardianSettings(),
            zone: const PoolZone(),
            water: _outdoorWater,
            persons: i.isEven ? const [] : null,
            closerLooks: i.isEven ? const [] : closer,
          )
          ..now += 0.2
          ..real += const Duration(milliseconds: 200);
      }
      expect(run.last.alarms.single.reason, AlarmReason.stationary);
    });

    test('a drowning box in a dry room is only a person', () {
      final gate = HumanGate()..see([_d(_floating, net: true)], 0);
      final shown = gate.apply([
        _d(_floating, state: SwimmerState.drowning),
      ], water: _roomWater);
      expect(shown.single.label, 'person');
    });

    test('one box per swimmer', () {
      const body = Rect.fromLTRB(0.40, 0.40, 0.50, 0.65);
      const head = Rect.fromLTRB(0.42, 0.40, 0.48, 0.50);
      List<Detection> merge(List<Detection> all) =>
          onePerPerson(all, isTrackable: (d) => d.confidence >= 0.28);
      final kept = merge([
        _d(body, net: true),
        _d(head, state: SwimmerState.drowning),
        _d(body.shift(const Offset(0.01, 0.01)), confidence: 0.5),
      ]);
      expect(kept, hasLength(1));
      expect(kept.single.fromPersonNet, isFalse);
      // Shoulder to shoulder: still two.
      expect(
        merge([_d(body), _d(body.shift(const Offset(0.035, 0)))]),
        hasLength(2),
      );
      // A hardly visible box does not hide a clear one.
      expect(
        merge([_d(body, confidence: 0.15), _d(body, net: true)]).single.label,
        'person',
      );
    });

    test('a box flipping between head and body stays one track', () {
      const body = Rect.fromLTRB(0.40, 0.45, 0.50, 0.68);
      const head = Rect.fromLTRB(0.43, 0.45, 0.47, 0.53);
      final run = _Run();
      for (var i = 0; i < 40; i++) {
        run.feed(0.2, [
          i.isEven ? _d(head) : _d(body, net: true),
        ], _outdoorWater);
        expect(run.last.people.length, lessThanOrEqualTo(1));
      }
      expect(run.last.people.single.id, 1);
    });
  });

  group('4: interface', () {
    Future<void> show(
      WidgetTester tester,
      MonitorStatus status, {
      required double width,
      VoidCallback? onUnmute,
    }) async {
      tester.view
        ..physicalSize = Size(width, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: MonitorTopBar(
                status: status,
                source: 'Test Video',
                swimmers: 12,
                onUnmute: onUnmute,
                onSettings: () {},
                leading: const BackButton(),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('no status is ever cut off', (tester) async {
      for (final width in [320.0, 360.0, 393.0, 412.0]) {
        for (final status in MonitorStatus.values) {
          await show(tester, status, width: width, onUnmute: () {});
          expect(tester.takeException(), isNull);
          final text = tester.renderObject<RenderBox>(find.text(status.label));
          final needed = TextPainter(
            text: tester
                .widget<RichText>(
                  find.descendant(
                    of: find.text(status.label),
                    matching: find.byType(RichText),
                  ),
                )
                .text,
            textDirection: TextDirection.ltr,
          )..layout();
          expect(
            text.size.width,
            greaterThanOrEqualTo(needed.width - 0.5),
            reason: '${status.label} at $width',
          );
        }
      }
    });

    testWidgets('muting is obvious and undone with one tap', (tester) async {
      var on = 0;
      await show(tester, MonitorStatus.safe, width: 393, onUnmute: () => on++);
      await tester.tap(find.byKey(const ValueKey('mutedChip')));
      expect(on, 1);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: AlertOverlay(
              snapshot: const MonitorSnapshot(
                alarms: [DrowningAlarm(1, AlarmReason.stationary)],
              ),
              onAcknowledge: () {},
              onUnmute: () => on++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Sound is off · Turn on'));
      expect(on, 2);
    });

    test('the app never starts muted', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      await SettingsStore().saveDisplay(
        const DisplaySettings(alarmSound: false),
      );
      expect((await SettingsStore().loadDisplay()).alarmSound, isTrue);
    });

    testWidgets('labels never cover each other', (tester) async {
      final taken = <Rect>[];
      await tester.pumpWidget(
        CustomPaint(size: const Size(400, 300), painter: _Labels(taken)),
      );
      expect(taken.length, greaterThan(2));
      for (var i = 0; i < taken.length; i++) {
        for (var j = i + 1; j < taken.length; j++) {
          expect(taken[i].overlaps(taken[j]), isFalse);
        }
      }
    });
  });
}

class _Labels extends CustomPainter {
  _Labels(this.taken);

  final List<Rect> taken;

  @override
  void paint(Canvas canvas, Size size) {
    taken.clear();
    for (var i = 0; i < 6; i++) {
      paintTag(
        canvas,
        size,
        Rect.fromLTWH(100 + 6.0 * i, 100 + 4.0 * i, 60, 80),
        '#$i SWIMMING 70%',
        AppColors.safe,
        taken: taken,
      );
    }
  }

  @override
  bool shouldRepaint(_Labels oldDelegate) => true;
}
