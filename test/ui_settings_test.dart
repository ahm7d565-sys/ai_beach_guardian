import 'package:ai_beach_guardian/models/input_source.dart';
import 'package:ai_beach_guardian/screens/settings_screen.dart';
import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/drowning_filter.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/settings_store.dart';
import 'package:ai_beach_guardian/state/app_prefs.dart';
import 'package:ai_beach_guardian/state/display_settings.dart';
import 'package:ai_beach_guardian/state/rescue_net_controller.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/alert_overlay.dart';
import 'package:ai_beach_guardian/widgets/command_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Widget _app(Widget home) => MaterialApp(theme: buildAppTheme(), home: home);

void _usePhone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(400, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('persistence', () {
    setUp(
      () => SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty(),
    );

    test('defaults are safe: alarm sound on, net auto-trigger off', () async {
      final store = SettingsStore();
      expect(await store.loadDisplay(), const DisplaySettings());
      final settings = await store.loadSettings();
      expect(settings, const GuardianSettings());
      expect(settings.sustainedDrowningAlarm, isTrue);
      expect(settings.sustainedDrowningSeconds, 3);
      expect(const DisplaySettings().alarmSound, isTrue);

      final net = RescueNetController(prefs: MemoryTextPrefs());
      await net.load();
      expect(net.autoTrigger, isFalse);
    });

    test('every setting survives a restart, clamped to its range', () async {
      const settings = GuardianSettings(
        submersionSeconds: 9,
        stationarySeconds: 12,
        sustainedDrowningAlarm: false,
        sustainedDrowningSeconds: 7,
        drowningConfidence: 0.4,
      );
      const display = DisplaySettings(
        showSightings: false,
        showDebugHud: true,
        alarmSound: false,
        haptics: false,
        frameFit: false,
      );
      await SettingsStore().saveSettings(settings);
      await SettingsStore().saveDisplay(display);
      expect(await SettingsStore().loadSettings(), settings);
      // All but the mute, which ends with the app.
      expect(
        await SettingsStore().loadDisplay(),
        display.copyWith(alarmSound: true),
      );

      await SettingsStore().saveSettings(
        settings.copyWith(sustainedDrowningSeconds: 99),
      );
      expect(
        (await SettingsStore().loadSettings()).sustainedDrowningSeconds,
        GuardianSettings.maxSustained,
      );
    });

    test('the net auto-trigger is saved', () async {
      final prefs = MemoryTextPrefs();
      RescueNetController(prefs: prefs).autoTrigger = true;
      await Future<void>.delayed(Duration.zero);
      final reopened = RescueNetController(prefs: prefs);
      await reopened.load();
      expect(reopened.autoTrigger, isTrue);
    });
  });

  testWidgets('settings apply at once and reset after confirmation', (
    tester,
  ) async {
    final list = find.byType(Scrollable).first;
    // Scrolls until found, then fully into view, so taps land on it.
    Future<void> reveal(Finder finder, double delta) async {
      // Sections that just opened or closed must finish moving first.
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(finder, delta, scrollable: list);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    _usePhone(tester);
    final settings = ValueNotifier(const GuardianSettings());
    final display = ValueNotifier(const DisplaySettings());
    final net = RescueNetController(prefs: MemoryTextPrefs());
    var resets = 0;
    var tests = 0;
    await tester.pumpWidget(
      _app(
        SettingsScreen(
          settings: settings,
          display: display,
          net: net,
          zone: ValueNotifier(const PoolZone()),
          source: InputSource.phoneCamera,
          onTestAlarm: () => tests++,
          onResetZone: () {},
          onResetAll: () => resets++,
        ),
      ),
    );

    for (final title in [
      'AI & DETECTION',
      'ALERT & TIMING RULES',
      'POOL ZONE & INPUT',
      'HARDWARE / RESCUE NET (ESP32)',
      'GENERAL',
    ]) {
      await reveal(find.text(title), 200);
      expect(find.text(title), findsOneWidget);
    }

    await reveal(find.text('Performance HUD'), -200);
    await tester.ensureVisible(find.text('Performance HUD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Performance HUD'));
    await tester.pump();
    expect(display.value.showDebugHud, isTrue);

    await reveal(find.text('Sustained drowning alarm'), 200);
    await tester.tap(find.text('Sustained drowning alarm'));
    await tester.pump();
    expect(settings.value.sustainedDrowningAlarm, isFalse);

    await reveal(find.text('Test alarm (3 s)'), 200);
    await tester.tap(find.text('Test alarm (3 s)'));
    expect(tests, 1);

    await reveal(find.text('Auto-trigger net on Level 2 alarm'), 200);
    expect(net.autoTrigger, isFalse);
    expect(find.text('Not connected · hardware pending'), findsOneWidget);

    final reset = find.text('Reset all settings to defaults');
    await reveal(reset, 200);
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(resets, 0);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();
    expect(resets, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Level 2 alarm is dismissed only by sliding', (tester) async {
    _usePhone(tester);
    var acknowledged = 0;
    final snapshot = MonitorSnapshot(
      alarms: const [DrowningAlarm(3, AlarmReason.drowning)],
      people: [
        TrackedPerson(
          id: 3,
          detection: const Detection(
            box: Rect.fromLTRB(0.4, 0.4, 0.5, 0.6),
            confidence: 0.8,
            state: SwimmerState.drowning,
          ),
          level: AlertLevel.alarm,
          monitored: true,
        ),
      ],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AlertOverlay(
            snapshot: snapshot,
            haptics: false,
            onAcknowledge: () => acknowledged++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('DROWNING ALARM'), findsOneWidget);
    expect(find.textContaining('#3 has looked like'), findsOneWidget);

    final thumb = find.byKey(const ValueKey('slideThumb'));
    await tester.tap(thumb);
    await tester.drag(thumb, const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(acknowledged, 0, reason: 'a tap or a short drag does nothing');

    await tester.drag(thumb, const Offset(600, 0));
    await tester.pump();
    expect(acknowledged, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the hold button needs the full hold', (tester) async {
    var raised = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Center(
            child: HoldToConfirm(
              label: 'Hold to raise net',
              haptics: false,
              onConfirmed: () => raised++,
            ),
          ),
        ),
      ),
    );
    final button = find.text('Hold to raise net');
    final short = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 700));
    await short.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(raised, 0);

    final long = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 1600));
    await long.up();
    expect(raised, 1);
  });

  test('the sustained drowning alarm follows its settings', () {
    MonitorSnapshot run(GuardianSettings settings, double seconds) {
      final monitor = GuardianMonitor.rulesOnly();
      late MonitorSnapshot last;
      for (var i = 0; i < (seconds * 10).round(); i++) {
        last = monitor.process(
          [
            const Detection(
              box: Rect.fromLTRB(0.45, 0.4, 0.55, 0.5),
              confidence: 0.8,
              state: SwimmerState.drowning,
            ),
          ],
          now: i / 10,
          aspectRatio: 9 / 16,
          settings: settings,
          zone: const PoolZone(
            points: [
              Offset(0.1, 0.1),
              Offset(0.9, 0.1),
              Offset(0.9, 0.9),
              Offset(0.1, 0.9),
            ],
            enabled: true,
          ),
        );
      }
      return last;
    }

    const base = GuardianSettings(stationaryRule: false);
    // Warning from 1.9 s; 5 s more with the slider at 5 s.
    final five = base.copyWith(sustainedDrowningSeconds: 5);
    expect(run(five, 6.8).level, AlertLevel.warning);
    expect(run(five, 7.0).alarms.single.reason, AlarmReason.drowning);
    expect(run(five, 6.8).warning!.alarmProgress, closeTo(0.96, 0.03));
    // Switched off, it only ever warns.
    final off = base.copyWith(sustainedDrowningAlarm: false);
    expect(run(off, 30).level, AlertLevel.warning);
    expect(run(off, 30).warning!.alarmIn, isNull);
  });
}
