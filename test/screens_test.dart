import 'dart:io';

import 'package:ai_beach_guardian/models/input_source.dart';
import 'package:ai_beach_guardian/screens/logs_screen.dart';
import 'package:ai_beach_guardian/screens/rescue_net_screen.dart';
import 'package:ai_beach_guardian/screens/sources_screen.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/state/app_prefs.dart';
import 'package:ai_beach_guardian/state/incident_log.dart';
import 'package:ai_beach_guardian/state/rescue_net_controller.dart';
import 'package:ai_beach_guardian/state/source_controller.dart';
import 'package:ai_beach_guardian/theme/app_theme.dart';
import 'package:ai_beach_guardian/widgets/monitor_hud.dart';
import 'package:ai_beach_guardian/widgets/source_standby.dart';
import 'package:ai_beach_guardian/widgets/telemetry_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A narrow phone, where overflows would show up.
void _usePhone(WidgetTester tester, {Size size = const Size(360, 720)}) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) => MaterialApp(theme: buildAppTheme(), home: home);

void main() {
  testWidgets('sources show pairing, URL status and standby telemetry', (
    tester,
  ) async {
    _usePhone(tester);
    final sources = SourceController(prefs: MemoryTextPrefs());
    InputSource? selected;
    await tester.pumpWidget(
      _app(
        SourcesScreen(
          sources: sources,
          settings: ValueNotifier(const GuardianSettings()),
          zone: ValueNotifier(const PoolZone()),
          enabled: true,
          onSelect: (s) => selected = s,
          onAnalyzePhoto: () {},
        ),
      ),
    );

    for (final source in InputSource.values) {
      expect(find.text(source.title), findsOneWidget);
    }
    expect(find.text(kDroneStandby), findsNWidgets(4));
    expect(find.text('Not configured'), findsNWidgets(2));

    final url = find.widgetWithText(TextField, 'RTSP / MJPEG URL');
    await tester.ensureVisible(url);
    await tester.enterText(url, 'rtsp://10.0.0.2/live');
    await tester.pump();
    expect(find.text('Saved · not connected'), findsOneWidget);

    final use = find.text('Use this source').last;
    await tester.ensureVisible(use);
    await tester.tap(use);
    expect(selected, InputSource.drone);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rescue net is labelled as a simulation and stops', (
    tester,
  ) async {
    _usePhone(tester);
    final net = RescueNetController(prefs: MemoryTextPrefs());
    await tester.pumpWidget(_app(RescueNetScreen(net: net)));
    expect(find.text('Simulation / Hardware Pending'), findsOneWidget);

    // A tap is not enough: raising must be held.
    final raise = find.text('Hold to raise');
    await tester.ensureVisible(raise);
    await tester.tap(raise);
    await tester.pump(const Duration(seconds: 2));
    expect(net.state, NetState.lowered);
    final hold = await tester.startGesture(tester.getCenter(raise));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 1600));
    await hold.up();
    await tester.pump();
    expect(find.text('Raised (simulated)'), findsOneWidget);

    await tester.ensureVisible(find.text('Emergency Stop'));
    await tester.tap(find.text('Emergency Stop'));
    await tester.pump();
    expect(net.state, NetState.stopped);
    expect(find.text('Reset stop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logs switch to the rescue assistant', (tester) async {
    _usePhone(tester);
    final directory = Directory.systemTemp.createTempSync('logs');
    addTearDown(() => directory.deleteSync(recursive: true));
    late IncidentLog log;
    await tester.runAsync(() async {
      log = IncidentLog(directory: () async => directory);
      await log.settled;
    });
    var section = LogsSection.incidents;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => LogsScreen(
            log: log,
            section: section,
            onSectionChanged: (s) => setState(() => section = s),
          ),
        ),
      ),
    );
    expect(find.textContaining('No incidents.'), findsOneWidget);
    await tester.tap(find.text('Rescue Assistant'));
    await tester.pump();
    expect(find.textContaining('CPR Metronome'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('monitor chrome fits a narrow phone', (tester) async {
    _usePhone(tester, size: const Size(320, 640));
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Column(
            children: [
              MonitorTopBar(
                status: MonitorStatus.alarm,
                source: 'Fixed Pool IP Camera',
                swimmers: 12,
                onUnmute: () {},
                onSettings: () {},
              ),
              const PerfPill(
                model: 'ddt_v2',
                fps: 14.2,
                inferenceMs: 80,
                details: ['Pipeline: 95 ms'],
              ),
              Expanded(
                child: SourceStandby(
                  source: InputSource.drone,
                  url: '',
                  onOpenSources: () {},
                ),
              ),
              QuickDock(
                haptics: false,
                actions: [
                  for (final label in ['Test video', 'Zone', 'Sound', 'Log'])
                    DockAction(
                      icon: Icons.pool,
                      label: label,
                      onPressed: () {},
                    ),
                  DockAction(
                    icon: Icons.vertical_align_top,
                    label: 'Net',
                    onPressed: () {},
                  ),
                  DockAction(
                    icon: Icons.emergency,
                    label: 'SOS',
                    filled: true,
                    onPressed: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NOT MONITORING'), findsOneWidget);
    expect(find.text('DROWNING ALERT'), findsOneWidget);
    expect(find.byKey(const ValueKey('mutedChip')), findsOneWidget);
    await tester.tap(find.byType(PerfPill));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('ESP32: Offline / Ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
