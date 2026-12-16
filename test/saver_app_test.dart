import 'dart:async';
import 'dart:io';

import 'package:ai_beach_guardian/app.dart';
import 'package:ai_beach_guardian/core/app_preferences.dart';
import 'package:ai_beach_guardian/core/app_services.dart';
import 'package:ai_beach_guardian/core/l10n/engine_labels.dart';
import 'package:ai_beach_guardian/core/theme/app_theme.dart';
import 'package:ai_beach_guardian/features/auth/auth_screen.dart';
import 'package:ai_beach_guardian/features/auth/cloud_backend.dart';
import 'package:ai_beach_guardian/features/auth/profile_setup_screen.dart';
import 'package:ai_beach_guardian/features/auth/session_controller.dart';
import 'package:ai_beach_guardian/features/auth/user_profile.dart';
import 'package:ai_beach_guardian/features/chat/chat_controller.dart';
import 'package:ai_beach_guardian/features/chat/offline_answers.dart';
import 'package:ai_beach_guardian/features/learn/academy_videos.dart';
import 'package:ai_beach_guardian/features/learn/learn_screen.dart';
import 'package:ai_beach_guardian/features/monitor/monitor_dashboard.dart';
import 'package:ai_beach_guardian/features/profile/profile_screen.dart';
import 'package:ai_beach_guardian/features/safety/first_aid_screen.dart';
import 'package:ai_beach_guardian/features/safety/safety_screen.dart';
import 'package:ai_beach_guardian/features/splash/splash_screen.dart';
import 'package:ai_beach_guardian/models/first_aid_guide.dart';
import 'package:ai_beach_guardian/models/incident.dart';
import 'package:ai_beach_guardian/models/input_source.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/gemini_client.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/verification.dart';
import 'package:ai_beach_guardian/state/app_prefs.dart';
import 'package:ai_beach_guardian/state/display_settings.dart';
import 'package:ai_beach_guardian/state/incident_log.dart';
import 'package:ai_beach_guardian/state/incident_recorder.dart';
import 'package:ai_beach_guardian/widgets/alert_overlay.dart';
import 'package:ai_beach_guardian/widgets/command_ui.dart';
import 'package:ai_beach_guardian/widgets/monitor_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Firebase in memory, with switches for everything that can go wrong.
class FakeBackend implements CloudBackend {
  FakeBackend({this.broken = false, this.online = true});

  /// Firebase does not start at all.
  final bool broken;
  bool online;

  /// Thrown by the account requests.
  CloudFailure? refusal;

  @override
  CloudUser? currentUser;
  final Map<String, Map<String, Object?>> users = {};
  final Map<String, Map<String, Object?>> alerts = {};
  final List<Map<String, Object?>> statuses = [];
  int alertWrites = 0;

  Future<T> _answer<T>(T value) async {
    if (refusal case final refusal?) throw refusal;
    if (!online) throw const CloudFailure('network-request-failed');
    return value;
  }

  @override
  Future<void> init() async {
    if (broken) throw const CloudFailure('unavailable');
  }

  @override
  Future<CloudUser> signIn(String email, String password) =>
      _answer((uid: 'u1', email: email)).then((user) => currentUser = user);

  @override
  Future<CloudUser> signUp(String email, String password) =>
      signIn(email, password);

  @override
  Future<void> sendPasswordReset(String email) => _answer(null);

  @override
  Future<void> signOut() async => currentUser = null;

  @override
  Stream<CloudDocument> watchProfile(String uid) async* {
    yield (data: online ? users[uid] : null, fromServer: online);
    // Stays open, as Firestore does.
    await Completer<void>().future;
  }

  /// Offline, a write waits for the network.
  Future<void> _write(void Function() action) {
    if (!online) return Completer<void>().future;
    action();
    return Future.value();
  }

  @override
  Future<void> saveProfile(String uid, Map<String, Object?> data) =>
      _write(() => users[uid] = data);

  @override
  Future<void> saveAlert(String id, Map<String, Object?> data) => _write(() {
    alertWrites++;
    alerts[id] = data;
  });

  @override
  Future<void> saveStatus(Map<String, Object?> data) =>
      _write(() => statuses.add(data));

  @override
  Stream<List<Map<String, Object?>>> watchAlerts(String uid) async* {
    yield [...alerts.values];
  }

  @override
  Future<void> deleteAlerts(String uid) => _write(alerts.clear);

  @override
  Future<void> testRoundTrip(String? uid) => _write(() {});
}

Incident _incident(String id) => Incident(
  id: id,
  time: DateTime(2026, 12, 16, 10, 30),
  source: InputSource.phoneCamera.title,
  angle: CameraAngle.side,
  trackId: 3,
  reason: AlarmReason.stationary,
  drowningScore: 0.4,
  verifiedBy: VerifiedBy.ai,
  verifiedReason: 'Face down and motionless.',
  verifiedConfidence: 0.9,
);

const _profile = UserProfile(
  name: 'Sara Ali',
  age: 24,
  role: UserRole.lifeguard,
  emergencyPhone: '0100',
);

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('saver'));
  tearDown(() async {
    // The log may still be writing.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    directory.deleteSync(recursive: true);
  });

  IncidentLog openLog() => IncidentLog(directory: () async => directory);

  AppServices services({FakeBackend? backend, MemoryTextPrefs? prefs}) =>
      AppServices(
        backend: backend ?? FakeBackend(),
        prefs: prefs ?? MemoryTextPrefs(),
        log: openLog(),
      );

  /// Lets queued futures and file writes finish.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  void usePhone(WidgetTester tester, Size size) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('theme and language', () {
    testWidgets('switching is instant, mirrored, and remembered', (
      tester,
    ) async {
      final prefs = MemoryTextPrefs();
      final app = services(prefs: prefs);
      app.preferences
        ..locale = const Locale('en')
        ..themeMode = ThemeMode.light;
      await tester.pumpWidget(
        SaverApp(services: app, home: const AuthScreen()),
      );
      BuildContext context() => tester.element(find.byType(AuthScreen));
      expect(Theme.of(context()).brightness, Brightness.light);
      expect(Directionality.of(context()), TextDirection.ltr);
      expect(find.text('Welcome back'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('language')));
      app.preferences.themeMode = ThemeMode.dark;
      await tester.pumpAndSettle();
      expect(Theme.of(context()).brightness, Brightness.dark);
      expect(Directionality.of(context()), TextDirection.rtl);
      expect(find.text('مرحباً بعودتك'), findsOneWidget);

      final next = AppPreferences(
        prefs: prefs,
        deviceLocale: const Locale('en'),
      );
      await next.load();
      expect(next.themeMode, ThemeMode.dark);
      expect(next.locale, const Locale('ar'));
    });

    test('the device language applies until one is chosen', () {
      Locale of(String code) => AppPreferences(
        prefs: MemoryTextPrefs(),
        deviceLocale: Locale(code),
      ).locale;
      expect(of('ar'), const Locale('ar'));
      expect(of('fr'), const Locale('en'));
    });

    test('Arabic has no letter spacing, which would break its letters', () {
      final text = buildAppTheme(arabic: true).textTheme;
      for (final style in [text.titleLarge, text.bodyMedium, text.labelSmall]) {
        expect(style!.letterSpacing, 0);
      }
    });

    test('engine labels on the boxes are translated whole', () {
      final tag = arabicTag('#3 · DROWNING? · 82% · ALARM IN 2.1s');
      expect(tag, contains('غرق'));
      expect(tag, contains('82%'));
      expect(tag, isNot(matches(RegExp('[A-Z]{2,}'))));
    });
  });

  group('session', () {
    testWidgets('a guest gets in without Firebase, from the splash on', (
      tester,
    ) async {
      usePhone(tester, const Size(390, 844));
      final app = services(backend: FakeBackend(broken: true));
      app.preferences.locale = const Locale('en');
      unawaited(app.session.load());
      await tester.pumpWidget(
        SaverApp(
          services: app,
          home: SessionGate(home: (_) => const Text('HOME')),
        ),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(SessionGate.splashTime);
      await tester.pump(const Duration(milliseconds: 500));

      // An account needs the cloud, and says so instead of hanging.
      await tester.enterText(find.byKey(const ValueKey('email')), 'a@b.co');
      await tester.enterText(find.byKey(const ValueKey('password')), 'secret1');
      await tester.ensureVisible(find.byKey(const ValueKey('submit')));
      await tester.tap(find.byKey(const ValueKey('submit')));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('No answer from the server'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('guest')));
      await tester.tap(find.byKey(const ValueKey('guest')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('HOME'), findsOneWidget);
      expect(app.session.cloud, CloudState.unavailable);
      expect(tester.takeException(), isNull);
    });

    test('the guest choice survives a restart', () async {
      final prefs = MemoryTextPrefs();
      await SessionController(
        backend: FakeBackend(),
        prefs: prefs,
      ).continueAsGuest();
      final next = SessionController(backend: FakeBackend(), prefs: prefs);
      await next.load();
      expect(next.status, SessionStatus.guest);
      await next.signOut();
      expect(next.status, SessionStatus.signedOut);
    });

    testWidgets('signing up leads through the profile step', (tester) async {
      usePhone(tester, const Size(390, 844));
      final backend = FakeBackend();
      final app = services(backend: backend);
      app.preferences.locale = const Locale('en');
      unawaited(app.session.load());
      await tester.pumpWidget(
        SaverApp(
          services: app,
          home: SessionGate(home: (_) => const Text('HOME')),
        ),
      );
      await tester.pump(SessionGate.splashTime);
      await tester.pump(const Duration(milliseconds: 500));

      Future<void> tap(Key key) async {
        await tester.ensureVisible(find.byKey(key));
        await tester.pump();
        await tester.tap(find.byKey(key));
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tap(const ValueKey('switchMode'));
      await tester.enterText(find.byKey(const ValueKey('email')), 's@x.co');
      await tester.enterText(find.byKey(const ValueKey('password')), 'secret1');
      await tester.enterText(find.byKey(const ValueKey('repeat')), 'other');
      await tap(const ValueKey('submit'));
      expect(find.text('The passwords do not match'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('repeat')), 'secret1');
      await tap(const ValueKey('submit'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ProfileSetupScreen), findsOneWidget);

      await tap(const ValueKey('saveProfile'));
      expect(find.text('Enter your name'), findsOneWidget);
      expect(find.text('Choose your age'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('name')), 'Sara Ali');
      await tap(const ValueKey('ageUp'));
      await tap(const ValueKey(UserRole.lifeguard));
      await tap(const ValueKey('saveProfile'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('HOME'), findsOneWidget);
      expect(backend.users['u1'], containsPair('name', 'Sara Ali'));
      expect(backend.users['u1'], containsPair('age', 26));
      expect(backend.users['u1'], containsPair('role', 'lifeguard'));
      expect(app.session.cloud, CloudState.synced);
      expect(tester.takeException(), isNull);
    });

    test('a known user starts offline with their saved profile', () async {
      final prefs = MemoryTextPrefs();
      final backend = FakeBackend();
      final first = SessionController(backend: backend, prefs: prefs);
      await first.load();
      await first.signIn('s@x.co', 'secret1');
      await first.saveProfile(_profile);
      first.dispose();

      backend.online = false;
      final next = SessionController(
        backend: backend,
        prefs: prefs,
        patience: const Duration(milliseconds: 20),
      );
      await next.load();
      expect(next.status, SessionStatus.signedIn);
      expect(next.profile.name, 'Sara Ali');
      expect(next.profile.initials, 'S A');
      await settle();
      expect(next.cloud, CloudState.offline);
      next.dispose();
    });

    test('a new phone gets the profile from the cloud', () async {
      final backend = FakeBackend()..users['u1'] = _profile.toJson();
      final session = SessionController(
        backend: backend,
        prefs: MemoryTextPrefs(),
      );
      await session.load();
      await session.signIn('s@x.co', 'secret1');
      expect(session.status, SessionStatus.signedIn);
      expect(session.profile.role, UserRole.lifeguard);
      session.dispose();
    });
  });

  group('cloud sync', () {
    test('an alert is sent once, and again when it is resolved', () async {
      final backend = FakeBackend();
      final app = services(backend: backend);
      await app.session.load();
      await app.session.signIn('s@x.co', 'secret1');
      await app.session.saveProfile(_profile);

      await app.log.add(_incident('a'));
      await settle();
      expect(backend.alerts['a'], containsPair('uid', 'u1'));
      expect(
        backend.alerts['a'],
        containsPair('trigger', 'stillness_fallback'),
      );
      expect(backend.alerts['a'], containsPair('geminiVerified', true));
      expect(backend.alerts['a'], containsPair('status', 'active'));
      expect(app.log.entries.single.synced, isTrue);
      expect(backend.alertWrites, 1);

      await app.log.resolve('a');
      await settle();
      expect(backend.alerts['a'], containsPair('status', 'resolved'));
      expect(backend.alertWrites, 2);

      app.sync.publishStatus({'state': 'safe'});
      expect(backend.statuses.single, {'state': 'safe', 'uid': 'u1'});

      await app.sync.clearHistory();
      await settle();
      expect(app.sync.incidents, isEmpty);
      expect(backend.alerts, isEmpty);
      app.dispose();
    });

    test('acknowledging after the last frame resolves the incident', () async {
      final log = openLog();
      final recorder = IncidentRecorder(log)
        ..observe(
          const MonitorSnapshot(
            alarms: [DrowningAlarm(1, AlarmReason.stationary)],
          ),
          source: InputSource.testVideo.title,
          angle: CameraAngle.side,
        );
      await log.settled;
      expect(log.entries.single.status, IncidentStatus.active);
      recorder.acknowledged();
      await log.settled;
      expect(log.entries.single.status, IncidentStatus.resolved);
    });

    test('a guest sends nothing; offline nothing breaks', () async {
      final backend = FakeBackend();
      final guest = services(backend: backend);
      await guest.session.load();
      await guest.session.continueAsGuest();
      await guest.log.add(_incident('g'));
      guest.sync.publishStatus({'state': 'safe'});
      await settle();
      expect(backend.alerts, isEmpty);
      expect(backend.statuses, isEmpty);
      expect(guest.sync.incidents, hasLength(1));
      expect((await guest.sync.test()).failure, isNull);
      guest.dispose();

      final offline = AppServices(
        backend: FakeBackend(broken: true),
        prefs: MemoryTextPrefs(),
        log: openLog(),
      );
      await offline.session.load();
      expect((await offline.sync.test()).failure, 'unavailable');
      offline.dispose();
    });

    test('other accounts on this phone do not see each other', () async {
      final app = services();
      await app.session.load();
      await app.session.signIn('s@x.co', 'secret1');
      await app.log.add(_incident('mine'));
      await app.session.signOut();
      await app.session.continueAsGuest();
      expect(app.log.entries, hasLength(1));
      expect(app.sync.incidents, isEmpty);
      app.dispose();
    });

    test('incidents saved by older versions still load', () {
      final json = _incident('old').toJson()
        ..remove('status')
        ..remove('verifiedBy');
      final incident = Incident.fromJson(json);
      expect(incident.status, IncidentStatus.resolved);
      expect(incident.verifiedBy, VerifiedBy.local);
    });
  });

  group('assistant', () {
    test('answers from the app when Gemini cannot be reached', () async {
      for (final client in [
        GeminiClient(apiKey: ''),
        GeminiClient(
          apiKey: 'k',
          models: const ['m'],
          endpoints: [(m) => Uri.parse('http://127.0.0.1:1/$m')],
        ),
      ]) {
        final chat = ChatController(client: client);
        await chat.ask('How do I stay calm & float?');
        expect(chat.messages.last.author, ChatAuthor.offline);
        expect(chat.messages.last.text, contains('Lean back'));
        await chat.ask('كيف أبقى هادئاً وأطفو؟');
        expect(chat.messages.last.isArabic, isTrue);
        expect(chat.busy, isFalse);
        chat.dispose();
      }
    });

    test('sends the conversation and shows plain text', () async {
      // The test binding answers every request itself otherwise.
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await request.drain<void>();
        request.response.write(
          '{"candidates":[{"content":{"parts":[{"text":'
          '"**Float** first\\n* Breathe slowly"}]}}]}',
        );
        await request.response.close();
      });
      final chat = ChatController(
        client: GeminiClient(
          apiKey: 'k',
          models: const ['m'],
          endpoints: [(m) => Uri.parse('http://127.0.0.1:${server.port}/$m')],
        ),
      );
      await chat.ask('Help');
      expect(chat.messages.last.author, ChatAuthor.gemini);
      expect(chat.messages.last.text, 'Float first\n• Breathe slowly');
      chat.dispose();
      await server.close(force: true);
    });

    test('a silent model is passed over for the next one', () async {
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await request.drain<void>();
        if (request.uri.path == '/slow') return;
        request.response.write(
          '{"candidates":[{"content":{"parts":[{"text":"Hi"}]}}]}',
        );
        await request.response.close();
      });
      final client = GeminiClient(
        apiKey: 'k',
        models: const ['slow', 'quick'],
        endpoints: [(m) => Uri.parse('http://127.0.0.1:${server.port}/$m')],
      );
      expect(
        await client.chat(
          [(fromUser: true, text: 'Hello')],
          instructions: '',
          timeout: const Duration(seconds: 20),
          patience: const Duration(seconds: 1),
        ),
        'Hi',
      );
      client.close();
      await server.close(force: true);
    });

    test('the offline answers fit the question', () {
      String en(String q) => offlineAnswer(q, arabic: false);
      expect(
        en('Steps for drowning first aid'),
        startsWith(GuideTopic.drowning.answer(GuideLanguage.english).title),
      );
      expect(en('Pool safety tips for kids'), contains('arm’s reach'));
      expect(en('How do I start learning to swim?'), contains('glide'));
      expect(en('What is the weather?'), contains('offline'));
      expect(
        offlineAnswer('ما خطوات إسعاف الغريق؟', arabic: true),
        startsWith('إسعاف الغريق'),
      );
      expect(
        offlineAnswer('نصائح لسلامة الأطفال في المسبح', arabic: true),
        contains('سترة نجاة'),
      );
    });
  });

  test('no provider, API or raw error is ever named on screen', () {
    final banned = RegExp(r'\b(Gemini|Vertex|APIs?|Google|HTTP|XNNPACK)\b');
    final raw = RegExp(r'\$\{?(_?error|state\.error|code)\b');
    final literal = RegExp(r"'(?:[^'\\\n]|\\.)*'");
    final found = <String>[];
    for (final folder in ['core', 'features', 'screens', 'widgets', 'models']) {
      final files = Directory('lib/$folder')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final file in files) {
        for (final line in file.readAsLinesSync()) {
          final code = line.trimLeft();
          // Comments, imports and the log are not on screen.
          if (code.startsWith('//') ||
              code.startsWith('import') ||
              code.contains('debugPrint(')) {
            continue;
          }
          for (final match in literal.allMatches(line)) {
            final text = match[0]!;
            if (banned.hasMatch(text) ||
                (raw.hasMatch(text) && line.contains('tr('))) {
              found.add('${file.path}: $text');
            }
          }
        }
      }
    }
    expect(found, isEmpty);
  });

  testWidgets('technical reasons become plain words', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    String of(String reason) =>
        verificationReason(context, VerifiedBy.local, reason);
    expect(of('No API key'), 'Decided on the phone.');
    expect(of('API key rejected'), 'Decided on the phone.');
    expect(of('Offline'), startsWith('No internet'));
    expect(of(''), isEmpty);
    expect(
      verificationReason(context, VerifiedBy.ai, 'Face down.'),
      'Face down.',
    );
  });

  test('every academy topic has videos with valid, unique ids', () {
    expect({for (final v in academyVideos) v.id}, hasLength(23));
    for (final video in academyVideos) {
      expect(video.id, matches(RegExp(r'^[\w-]{11}$')));
    }
    for (final topic in VideoTopic.values) {
      final videos = academyVideos.where((v) => v.topic == topic);
      expect(videos.length, greaterThanOrEqualTo(4), reason: topic.name);
    }
  });

  testWidgets('the slider goes the other way in Arabic', (tester) async {
    var confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(arabic: true),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SlideToConfirm(
              label: 'x',
              haptics: false,
              onConfirmed: () => confirmed++,
            ),
          ),
        ),
      ),
    );
    final thumb = find.byKey(const ValueKey('slideThumb'));
    await tester.drag(thumb, const Offset(700, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(confirmed, 0);
    await tester.drag(thumb, const Offset(-780, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(confirmed, 1);
  });

  group('every screen fits', () {
    final summary = ValueNotifier(
      const LiveSummary(status: MonitorStatus.safe, swimmers: 4),
    );

    Map<String, Widget> screens(AppServices app) => {
      'auth': const AuthScreen(),
      'profile setup': const ProfileSetupScreen(),
      'dashboard': Scaffold(
        body: MonitorDashboard(
          session: app.session,
          summary: summary,
          running: true,
          source: InputSource.fixedCamera,
          ready: true,
          loadFailed: false,
          onLive: () {},
          onTestVideo: () {},
          onStop: () {},
          onFirstAid: () {},
          onSources: () {},
          onPhoto: () {},
          onNet: () {},
          onProfile: () {},
        ),
      ),
      'learn': const LearnScreen(),
      'safety': SafetyScreen(
        log: app.log,
        sync: app.sync,
        section: SafetySection.incidents,
        onSectionChanged: (_) {},
        onFirstAid: () {},
      ),
      'assistant': SafetyScreen(
        log: app.log,
        section: SafetySection.assistant,
        onSectionChanged: (_) {},
        onFirstAid: () {},
      ),
      'first aid': const FirstAidScreen(),
      'profile': ProfileScreen(
        settings: ValueNotifier(const GuardianSettings()),
        display: ValueNotifier(const DisplaySettings()),
        geminiConfigured: true,
        onSettingsChanged: () {},
        onAdvanced: () {},
      ),
      'live controls': Builder(
        builder: (context) => Scaffold(
          body: Stack(
            children: [
              MonitorTopBar(
                status: MonitorStatus.safe,
                source: InputSource.phoneCamera.label(context),
                swimmers: 12,
                onUnmute: () {},
                onSettings: () {},
                leading: const BackButton(),
              ),
              AlertOverlay(
                snapshot: const MonitorSnapshot(
                  alarms: [DrowningAlarm(3, AlarmReason.submerged)],
                ),
                onAcknowledge: () {},
                onFirstAid: () {},
                onUnmute: () {},
              ),
            ],
          ),
        ),
      ),
    };

    for (final (name, locale, mode, size) in const [
      ('English, light, small', Locale('en'), ThemeMode.light, Size(320, 600)),
      ('Arabic, light', Locale('ar'), ThemeMode.light, Size(360, 740)),
      ('Arabic, dark, small', Locale('ar'), ThemeMode.dark, Size(320, 600)),
      ('English, dark, sideways', Locale('en'), ThemeMode.dark, Size(740, 360)),
    ]) {
      testWidgets(name, (tester) async {
        usePhone(tester, size);
        late AppServices app;
        // Created in real time, like the files of its log.
        await tester.runAsync(() async {
          app = services();
          app.preferences
            ..locale = locale
            ..themeMode = mode;
          await app.session.load();
          await app.session.continueAsGuest();
          await app.session.saveProfile(_profile);
          await app.log.add(_incident('a'));
        });
        for (final MapEntry(:key, :value) in screens(app).entries) {
          await tester.pumpWidget(
            SaverApp(key: ValueKey(key), services: app, home: value),
          );
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: '$key at $size');
          // Everything further down has to fit as well.
          final page = find.byType(SingleChildScrollView);
          if (page.evaluate().isNotEmpty) {
            await tester.drag(page.first, const Offset(0, -600));
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull, reason: '$key scrolled');
          }
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  testWidgets('first aid is ticked off step by step, offline', (tester) async {
    usePhone(tester, const Size(390, 844));
    final app = services(backend: FakeBackend(broken: true));
    app.preferences.locale = const Locale('en');
    await tester.pumpWidget(
      SaverApp(services: app, home: const FirstAidScreen()),
    );
    expect(find.text('Call emergency · 112'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('step1')));
    await tester.pump();
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('metronome')));
    await tester.tap(find.byKey(const ValueKey('metronome')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('PUSH'), findsOneWidget);
    expect(find.text('3'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('metronome')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('metronome')));
    await tester.pump();
    expect(find.text('PUSH'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
