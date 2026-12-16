import 'package:ai_beach_guardian/models/input_source.dart';
import 'package:ai_beach_guardian/screens/settings_screen.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/verification.dart';
import 'package:ai_beach_guardian/state/app_prefs.dart';
import 'package:ai_beach_guardian/state/display_settings.dart';
import 'package:ai_beach_guardian/state/rescue_net_controller.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/alert_overlay.dart';
import 'package:ai_beach_guardian/widgets/monitor_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _danger = Verification.ai(
  isPoolScene: true,
  isHumanInWater: true,
  isInDanger: true,
  confidence: 0.92,
  reason: 'Face down and motionless.',
);

Future<void> _show(
  WidgetTester tester,
  MonitorSnapshot snapshot, {
  Size size = const Size(390, 844),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                MonitorTopBar(
                  status: monitorStatus(snapshot),
                  source: 'Phone Camera',
                  swimmers: 12,
                  onUnmute: () {},
                  onSettings: () {},
                  leading: const BackButton(),
                ),
                ?monitorNotice(snapshot, personNet: true),
              ],
            ),
            AlertOverlay(snapshot: snapshot, onAcknowledge: () {}),
          ],
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  test('the states, most urgent first', () {
    const of = monitorStatus;
    expect(of(const MonitorSnapshot(maskActive: true)), MonitorStatus.safe);
    expect(of(const MonitorSnapshot()), MonitorStatus.alertsOff);
    expect(
      of(const MonitorSnapshot(poolDetected: false)),
      MonitorStatus.standby,
    );
    expect(of(const MonitorSnapshot(graceSeconds: 2)), MonitorStatus.starting);
    expect(
      of(
        const MonitorSnapshot(
          poolDetected: false,
          alarms: [DrowningAlarm(1, AlarmReason.drowning)],
        ),
      ),
      MonitorStatus.alarm,
    );
  });

  testWidgets('Standby says that alarms are blocked', (tester) async {
    await _show(tester, const MonitorSnapshot(poolDetected: false));
    expect(find.text('STANDBY'), findsOneWidget);
    expect(find.textContaining('No pool detected'), findsOneWidget);
  });

  testWidgets('a candidate is shown as being verified, without a slider', (
    tester,
  ) async {
    await _show(
      tester,
      const MonitorSnapshot(pending: [DrowningAlarm(3, AlarmReason.submerged)]),
    );
    expect(find.textContaining('verifying with AI'), findsOneWidget);
    expect(find.text('DROWNING ALARM'), findsNothing);
  });

  testWidgets('the alarm carries its badge and reason', (tester) async {
    await _show(
      tester,
      const MonitorSnapshot(
        alarms: [
          DrowningAlarm(3, AlarmReason.stationary, verification: _danger),
        ],
      ),
    );
    expect(find.text('AI Verified · 92%'), findsOneWidget);
    expect(find.text('Face down and motionless.'), findsOneWidget);
    await _show(
      tester,
      const MonitorSnapshot(
        alarms: [
          DrowningAlarm(
            4,
            AlarmReason.stationary,
            verification: Verification.local('Offline'),
          ),
        ],
      ),
    );
    expect(find.text('Local Mode'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(740, 360)]) {
    testWidgets('no overflow at $size', (tester) async {
      for (final snapshot in const [
        MonitorSnapshot(poolDetected: false),
        MonitorSnapshot(graceSeconds: 3),
        MonitorSnapshot(dismissal: _danger),
        MonitorSnapshot(pending: [DrowningAlarm(3, AlarmReason.submerged)]),
        MonitorSnapshot(
          alarms: [
            DrowningAlarm(3, AlarmReason.drowning, verification: _danger),
            DrowningAlarm(4, AlarmReason.submerged, verification: _danger),
          ],
        ),
      ]) {
        await _show(tester, snapshot, size: size);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Gemini can be switched off first thing in Settings', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = ValueNotifier(const GuardianSettings());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: SettingsScreen(
          settings: settings,
          display: ValueNotifier(const DisplaySettings()),
          net: RescueNetController(prefs: MemoryTextPrefs()),
          zone: ValueNotifier(const PoolZone()),
          source: InputSource.phoneCamera,
          geminiConfigured: true,
          onTestAlarm: () {},
          onResetZone: () {},
          onResetAll: () {},
        ),
      ),
    );
    await tester.tap(find.text('Dual-Stage AI Verification'));
    await tester.pump();
    expect(settings.value.geminiVerifier, isFalse);
    expect(tester.takeException(), isNull);
  });
}
