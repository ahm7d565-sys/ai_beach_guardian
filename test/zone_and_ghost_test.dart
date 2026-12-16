import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/screen_orientation.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/state/display_settings.dart';
import 'package:ai_beach_guardian/widgets/pool_zone_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A perspective trapezoid: the far edge (top) is narrower.
const _zone = PoolZone(
  points: PoolZone.startingCorners,
  enabled: true,
  landscape: true,
);

const _swimmer = Rect.fromLTRB(0.45, 0.5, 0.52, 0.62);

/// Standing on the far deck: only the feet reach over the far edge.
const _farDeck = Rect.fromLTRB(0.45, 0.15, 0.52, 0.37);

/// On the slanted side deck: center just inside, 57% of the box inside.
const _sideDeck = Rect.fromLTRB(0.08, 0.5, 0.20, 0.7);

Detection _d(Rect box, double confidence, [SwimmerState? state]) => Detection(
  box: box,
  confidence: confidence,
  state: state ?? SwimmerState.swimming,
);

MonitorSnapshot _run(
  GuardianMonitor monitor,
  List<Detection> Function(double now) frames, {
  required double from,
  required double to,
  GuardianSettings settings = const GuardianSettings(),
}) {
  var last = const MonitorSnapshot();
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
  group('strict pool zone', () {
    test('overlap is the share of the box inside the polygon', () {
      const square = PoolZone(
        points: [Offset(0, 0), Offset(0.5, 0), Offset(0.5, 1), Offset(0, 1)],
      );
      expect(
        square.overlapFraction(const Rect.fromLTRB(0.25, 0.2, 0.75, 0.4)),
        closeTo(0.5, 1e-9),
      );
      expect(_zone.overlapFraction(_swimmer), closeTo(1, 1e-9));
      expect(_zone.overlapFraction(_farDeck), closeTo(0.091, 0.001));
      expect(_zone.overlapFraction(_sideDeck), closeTo(0.568, 0.001));
      expect(_zone.overlapFraction(const Rect.fromLTRB(0.9, 0, 1, 0.1)), 0);
    });

    test('in the water needs the center inside and 60% of the box', () {
      expect(_zone.containsBox(_swimmer), isTrue);
      // Its feet are over the edge (the old bottom-center rule said inside).
      expect(_zone.contains(_farDeck.bottomCenter), isTrue);
      expect(_zone.containsBox(_farDeck), isFalse);
      // Center inside, but only 57% of the box.
      expect(_zone.contains(_sideDeck.center), isTrue);
      expect(_zone.containsBox(_sideDeck), isFalse);
      // A swimmer at the far wall, 67% inside, still counts.
      expect(
        _zone.containsBox(const Rect.fromLTRB(0.45, 0.31, 0.52, 0.43)),
        isTrue,
      );
    });

    test('people on the deck are never tracked, timed or alarmed', () {
      final last = _run(
        GuardianMonitor.rulesOnly(),
        (_) => [_d(_farDeck, 0.9), _d(_sideDeck, 0.9)],
        from: 0,
        to: 20,
      );
      expect(last.people, isEmpty);
      expect(last.alarms, isEmpty);
      expect(last.level, AlertLevel.none);
      // Seen, but outside: drawn only with "Show outside-zone boxes".
      expect(last.sightings.map((s) => s.insideZone), [false, false]);
      expect(const DisplaySettings().showOutsideZone, isFalse);
    });

    test('a new corner goes into the nearest edge', () {
      final points = PoolZone.withCorner(
        PoolZone.startingCorners,
        const Offset(0.5, 0.92),
      );
      // Between the two bottom corners, so the outline does not cross.
      expect(points, [
        const Offset(0.2, 0.35),
        const Offset(0.8, 0.35),
        const Offset(0.95, 0.9),
        const Offset(0.5, 0.92),
        const Offset(0.05, 0.9),
      ]);
    });
  });

  group('ghost boxes', () {
    test('a single weak detection is never drawn', () {
      final monitor = GuardianMonitor.rulesOnly();
      // 19%: under the 0.28 floor.
      var last = _run(monitor, (_) => [_d(_swimmer, 0.19)], from: 0, to: 3);
      expect(last.people, isEmpty);
      expect(last.sightings, isEmpty);
      // 30%: trackable, but not drawn before two frames in a row.
      final fresh = GuardianMonitor.rulesOnly();
      last = _run(fresh, (_) => [_d(_swimmer, 0.30)], from: 0, to: 0.1);
      expect(last.people, isEmpty);
      expect(last.sightings, isEmpty, reason: 'below the class threshold');
      last = _run(fresh, (_) => [_d(_swimmer, 0.30)], from: 0.1, to: 0.2);
      expect(last.people, hasLength(1));
    });

    test('defaults: floor 0.28, stationary 12 s with Level 2', () {
      const settings = GuardianSettings();
      expect(settings.trackingConfidence, 0.28);
      expect(settings.stationarySeconds, 12);
      expect(settings.stationaryAlarm, isTrue);
      expect(GuardianSettings.stationaryMinConfidence, 0.45);
    });
  });

  group('stationary rule', () {
    test('an armed swimmer under 45% never shows or raises STILL', () {
      // 40%: above the swimming threshold (armed), under 45%.
      final last = _run(
        GuardianMonitor.rulesOnly(),
        (_) => [_d(_swimmer, 0.40)],
        from: 0,
        to: 30,
      );
      final person = last.people.single;
      expect(person.armed, isTrue);
      expect(person.stillTime, isNull);
      expect(person.tag, isNot(contains('STILL')));
      expect(last.alarms, isEmpty);
    });

    test('a confident still swimmer alarms after 12 s from arming', () {
      final monitor = GuardianMonitor.rulesOnly();
      var last = _run(monitor, (_) => [_d(_swimmer, 0.8)], from: 0, to: 13);
      expect(last.alarms, isEmpty);
      expect(last.level, AlertLevel.warning);
      last = _run(monitor, (_) => [_d(_swimmer, 0.8)], from: 13, to: 14);
      expect(last.alarms.single.reason, AlarmReason.stationary);
    });

    test('over a second under 45% restarts the timer', () {
      final monitor = GuardianMonitor.rulesOnly();
      _run(monitor, (_) => [_d(_swimmer, 0.8)], from: 0, to: 10);
      _run(monitor, (_) => [_d(_swimmer, 0.40)], from: 10, to: 11.2);
      final last = _run(
        monitor,
        (_) => [_d(_swimmer, 0.8)],
        from: 11.2,
        to: 21,
      );
      expect(last.alarms, isEmpty);
      expect(last.people.single.stillTime, closeTo(9.8, 0.11));
    });

    test('warning only: the timer runs out without a Level 2 alarm', () {
      final last = _run(
        GuardianMonitor.rulesOnly(),
        (_) => [_d(_swimmer, 0.8)],
        from: 0,
        to: 30,
        settings: const GuardianSettings(stationaryAlarm: false),
      );
      expect(last.alarms, isEmpty);
      expect(last.level, AlertLevel.warning);
      expect(last.warning!.status, startsWith('STILL '));
    });
  });

  group('zone editor', () {
    Future<List<Offset>> edit(
      WidgetTester tester,
      List<Offset> start,
      Future<void> Function() gesture,
    ) async {
      var points = start;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 300,
              child: StatefulBuilder(
                builder: (context, setState) => PoolZoneLayer(
                  points: points,
                  onChanged: (next) => setState(() => points = next),
                ),
              ),
            ),
          ),
        ),
      );
      await gesture();
      await tester.pump();
      return points;
    }

    Offset at(WidgetTester tester, double x, double y) =>
        tester.getTopLeft(find.byType(PoolZoneLayer)) +
        Offset(x * 400, y * 300);

    testWidgets('taps place corners only until there are 4', (tester) async {
      final placed = await edit(tester, const [], () async {
        for (final (x, y) in [(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)]) {
          await tester.tapAt(at(tester, x, y));
          await tester.pump(const Duration(milliseconds: 400));
        }
      });
      expect(placed, hasLength(4));
      final again = await edit(tester, PoolZone.startingCorners, () async {
        await tester.tapAt(at(tester, 0.5, 0.6));
      });
      expect(again, PoolZone.startingCorners);
    });

    testWidgets('each corner is dragged on its own', (tester) async {
      final moved = await edit(tester, PoolZone.startingCorners, () async {
        final from = at(tester, 0.2, 0.35);
        await tester.dragFrom(from, const Offset(40, 30));
      });
      expect(moved[0].dx, closeTo(0.3, 0.01));
      expect(moved[0].dy, closeTo(0.45, 0.01));
      expect(moved.sublist(1), PoolZone.startingCorners.sublist(1));
    });

    testWidgets('a long press adds a corner, but not on a handle', (
      tester,
    ) async {
      final added = await edit(tester, PoolZone.startingCorners, () async {
        await tester.longPressAt(at(tester, 0.5, 0.92));
      });
      expect(added, hasLength(5));
      final onHandle = await edit(tester, PoolZone.startingCorners, () async {
        await tester.longPressAt(at(tester, 0.8, 0.35));
      });
      expect(onHandle, PoolZone.startingCorners);
    });
  });

  test('monitoring screens follow the physical orientation', () async {
    final calls = <Object?>[];
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('ai_beach_guardian/orientation'),
          (call) async {
            calls.add(call.arguments);
            return null;
          },
        );
    final monitor = Object();
    final video = Object();
    ScreenOrientation.follow(monitor, true);
    ScreenOrientation.follow(video, true);
    ScreenOrientation.follow(monitor, false);
    expect(ScreenOrientation.followsSensor, isTrue);
    ScreenOrientation.follow(video, false);
    await Future<void>.delayed(Duration.zero);
    // Only the changes are sent: on, then off when nobody wants it.
    expect(calls, [true, false]);
  });

  test('the new switches are saved', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    expect(await SettingsStore().loadSettings(), const GuardianSettings());
    const settings = GuardianSettings(
      stationaryAlarm: false,
      stationarySeconds: 15,
    );
    await SettingsStore().saveSettings(settings);
    expect(await SettingsStore().loadSettings(), settings);
    const display = DisplaySettings(showOutsideZone: true);
    await SettingsStore().saveDisplay(display);
    expect(await SettingsStore().loadDisplay(), display);
  });
}
