import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_services.dart';
import '../../core/l10n/engine_labels.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../models/input_source.dart';
import '../../screens/rescue_net_screen.dart';
import '../../screens/settings_screen.dart';
import '../../screens/sources_screen.dart';
import '../../services/alarm_player.dart';
import '../../services/alarm_verifier.dart';
import '../../services/detector_models.dart';
import '../../services/detector_service.dart';
import '../../services/drowning_filter.dart';
import '../../services/guardian_settings.dart';
import '../../services/pool_zone.dart';
import '../../services/pose_service.dart';
import '../../services/screen_orientation.dart';
import '../../services/settings_store.dart';
import '../../state/display_settings.dart';
import '../../state/incident_recorder.dart';
import '../../state/rescue_net_controller.dart';
import '../../state/source_controller.dart';
import '../../widgets/emergency_sheet.dart';
import '../../widgets/image_detection_screen.dart';
import '../../widgets/live_camera_view.dart';
import '../../widgets/monitor_hud.dart';
import '../../widgets/source_standby.dart';
import '../../widgets/video_test_screen.dart';
import '../learn/learn_screen.dart';
import '../monitor/monitor_dashboard.dart';
import '../profile/profile_screen.dart';
import '../safety/first_aid_screen.dart';
import '../safety/safety_screen.dart';

/// Bottom navigation tabs, in order.
enum HomeTab { monitor, learn, safety, profile }

/// The app shell. Owns the models (one detector, plus the pose model while
/// wanted) and the monitoring state, and keeps all four tabs alive so that live
/// monitoring continues while another tab is shown.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  DetectorService? _detector;
  bool _loadFailed = false;

  /// Null unless skeletons are switched on and the pose model is loaded.
  final ValueNotifier<PoseService?> _pose = ValueNotifier(null);
  bool _poseLoading = false;

  /// The detector model that last failed to load.
  CameraAngle? _failedAngle;

  final SettingsStore _store = SettingsStore();
  final ValueNotifier<GuardianSettings> _settings = ValueNotifier(
    const GuardianSettings(),
  );
  final ValueNotifier<PoolZone> _zone = ValueNotifier(const PoolZone());

  /// Overlay, sound and haptics preferences; saved on every change.
  final ValueNotifier<DisplaySettings> _display = ValueNotifier(
    const DisplaySettings(),
  );

  /// True while "Test alarm" sounds.
  final ValueNotifier<bool> _testAlarm = ValueNotifier(false);
  Timer? _testAlarmTimer;

  /// Sounds the siren and the test while there is no live monitor, which has the
  /// only player otherwise: two would take the audio focus from each other.
  final AlarmPlayer _player = AlarmPlayer();

  /// Bumped to open the pool zone editor on the live monitor.
  final ValueNotifier<int> _zoneEditRequests = ValueNotifier(0);

  /// Zone drawn on test videos, kept until the app closes.
  PoolZone _videoZone = const PoolZone();

  /// The phone camera's model. Only this one is saved: the models chosen for
  /// other sources must not carry over to the next start.
  CameraAngle _phoneAngle = const GuardianSettings().cameraAngle;

  final SourceController _sources = SourceController();
  final RescueNetController _net = RescueNetController();

  late final AppServices _services = AppScope.of(context);
  late final IncidentRecorder _liveRecorder = IncidentRecorder(_services.log);

  /// One for live and test videos, so that they share its rate limit.
  final AlarmVerifier _verifier = AlarmVerifier();

  /// The siren switched on by hand.
  final ValueNotifier<bool> _siren = ValueNotifier(false);

  /// Live alert level, shown on the Monitor tab's icon.
  final ValueNotifier<AlertLevel> _alertLevel = ValueNotifier(AlertLevel.none);
  int _alarmCount = 0;

  /// What the live monitor is doing, for the dashboard and the cloud.
  final ValueNotifier<LiveSummary> _summary = ValueNotifier(
    const LiveSummary(),
  );

  HomeTab _tab = HomeTab.monitor;
  SafetySection _safetySection = SafetySection.incidents;

  /// The live monitor exists. It keeps running behind the dashboard and the
  /// other tabs until it is stopped.
  bool _liveOpen = false;

  /// The live monitor, not the dashboard, is on the Monitor tab.
  bool _liveShown = false;
  bool _paused = false;

  /// True while the picker, a test video or an image is in front of the camera.
  bool _inGallery = false;

  @override
  void initState() {
    super.initState();
    _sources.addListener(_onSourceChanged);
    _summary.addListener(_publishStatus);
    _siren.addListener(_updateSound);
    _testAlarm.addListener(_updateSound);
    unawaited(_sources.load());
    unawaited(_net.load());
    _load();
  }

  @override
  void dispose() {
    ScreenOrientation.follow(this, false);
    _settings.removeListener(_onSettings);
    _display.removeListener(_saveDisplay);
    _testAlarmTimer?.cancel();
    _player.dispose();
    _display.dispose();
    _testAlarm.dispose();
    _zoneEditRequests.dispose();
    _sources.removeListener(_onSourceChanged);
    _detector?.dispose();
    _pose.value?.dispose();
    _pose.dispose();
    _settings.dispose();
    _zone.dispose();
    _sources.dispose();
    _net.dispose();
    _verifier.dispose();
    _siren.dispose();
    _alertLevel.dispose();
    _summary.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final settings = await _store.loadSettings();
      final zone = await _store.loadZone();
      final display = await _store.loadDisplay();
      if (!mounted) return;
      _settings.value = settings;
      _phoneAngle = settings.cameraAngle;
      _zone.value = zone;
      _display.value = display;
    } catch (error) {
      debugPrint('Could not load saved settings: $error');
    }
    if (!mounted) return;
    _display.addListener(_saveDisplay);
    try {
      final detector = await DetectorService.load(
        _settings.value.cameraAngle,
        gpu: _settings.value.gpuDelegate,
      );
      if (!mounted) {
        detector.dispose();
        return;
      }
      setState(() => _detector = detector);
      _settings.addListener(_onSettings);
      _onSettings();
    } catch (error) {
      debugPrint('Could not load the detection models: $error');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _onSourceChanged() => setState(() {});

  /// Brings the loaded models in line with the settings.
  void _onSettings() {
    if (_sources.active == InputSource.phoneCamera) {
      _phoneAngle = _settings.value.cameraAngle;
    }
    _applyDetector();
    _applyPersonNet();
    _applyPose();
    _applyGpu();
  }

  Future<void> _applyGpu() async {
    final detector = _detector;
    if (detector == null) return;
    try {
      // Does nothing when it is already in that state.
      await detector.setGpu(_settings.value.gpuDelegate);
    } catch (error) {
      _showError('Could not reload the detector', 'تعذّر تحميل الكاشف', error);
    }
  }

  Future<void> _applyDetector() async {
    final detector = _detector;
    if (detector == null) return;
    final angle = _settings.value.cameraAngle;
    try {
      // Does nothing when this model is already loaded.
      await detector.switchTo(angle);
    } catch (error) {
      if (!mounted) return;
      _showError(
        'Could not load the ${angle.title} model',
        'تعذّر تحميل نموذج ${angle.label(context)}',
        error,
      );
      // Go back to the other model rather than running without a detector,
      // unless that one is what has just failed too.
      final other = CameraAngle.values.firstWhere((a) => a != angle);
      if (_settings.value.cameraAngle == angle && _failedAngle != other) {
        _failedAngle = angle;
        _settings.value = _settings.value.copyWith(cameraAngle: other);
      }
      return;
    }
    if (detector.angle == _settings.value.cameraAngle) _failedAngle = null;
  }

  Future<void> _applyPersonNet() async {
    final detector = _detector;
    if (detector == null) return;
    try {
      // Always on: it verifies that a track is human, and without it no alarm
      // can be raised. Does nothing when it is already loaded.
      await detector.setPersonNet(true);
    } catch (error) {
      _showError(
        'Could not load the person model',
        'تعذّر تحميل نموذج كشف الأشخاص',
        error,
      );
    }
  }

  Future<void> _applyPose() async {
    if (!_settings.value.showSkeleton) {
      final pose = _pose.value;
      _pose.value = null;
      pose?.dispose();
      return;
    }
    if (_pose.value != null || _poseLoading) return;
    _poseLoading = true;
    try {
      final pose = await PoseService.load();
      // It may have been switched off while loading.
      if (!mounted || !_settings.value.showSkeleton) {
        pose.dispose();
      } else {
        _pose.value = pose;
      }
    } catch (error) {
      if (!mounted) return;
      _showError('Could not load the pose model', 'تعذّر تحميل الهيكل', error);
      _settings.value = _settings.value.copyWith(showSkeleton: false);
    } finally {
      _poseLoading = false;
    }
  }

  /// [error] goes to the log only; it means nothing to the user.
  void _showError(String english, String arabic, [Object? error]) {
    if (error != null) debugPrint('$english: $error');
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr(english, arabic))));
  }

  /// The detailed settings. [source] is what is being watched.
  Future<void> _openSettings(BuildContext context, InputSource source) async {
    final canDraw =
        _liveOpen &&
        !_paused &&
        source.producesFrames &&
        source != InputSource.testVideo;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (route) => SettingsScreen(
          settings: _settings,
          display: _display,
          net: _net,
          zone: _zone,
          source: source,
          geminiConfigured: _verifier.isConfigured,
          onTestAlarm: _testAlarmSound,
          onEditZone: canDraw
              ? () {
                  Navigator.of(route).pop();
                  _showLive();
                  _zoneEditRequests.value++;
                }
              : null,
          onResetZone: () => _setZone(const PoolZone()),
          onResetAll: _resetAll,
        ),
      ),
    );
    if (mounted) await _saveSettings();
  }

  void _updateSound() =>
      _player.setPlaying(!_liveOpen && (_siren.value || _testAlarm.value));

  void _saveDisplay() => _persist(() => _store.saveDisplay(_display.value));

  /// Sounds the alarm for 3 seconds through the one shared player.
  void _testAlarmSound() {
    if (_display.value.haptics) HapticFeedback.heavyImpact();
    _testAlarmTimer?.cancel();
    _testAlarm.value = true;
    _testAlarmTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) _testAlarm.value = false;
    });
  }

  /// Every setting back to its default. The model follows the active source;
  /// the zone, the ESP32 address and the log are kept.
  void _resetAll() {
    _settings.value = GuardianSettings(
      cameraAngle:
          _sources.active.pairedAngle ?? const GuardianSettings().cameraAngle,
    );
    _display.value = const DisplaySettings();
    _net.autoTrigger = false;
    _saveSettings();
  }

  Future<void> _saveSettings() => _persist(
    () =>
        _store.saveSettings(_settings.value.copyWith(cameraAngle: _phoneAngle)),
  );

  Future<void> _persist(Future<void> Function() save) async {
    try {
      await save();
    } catch (error) {
      _showError('Could not save', 'تعذّر الحفظ', error);
    }
  }

  void _setZone(PoolZone zone) {
    _zone.value = zone;
    _persist(() => _store.saveZone(zone));
  }

  void _selectSource(InputSource source) {
    if (source == InputSource.testVideo) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      _testVideo();
      return;
    }
    if (source == _sources.active) return;
    // The source first, so the new model is not taken for the phone's.
    _sources.select(source);
    _settings.value = _settings.value.copyWith(cameraAngle: source.pairedAngle);
    if (source == InputSource.phoneCamera) {
      // Not left to the settings listener: the model may not have changed.
      _phoneAngle = _settings.value.cameraAngle;
      _saveSettings();
    }
    if (source == InputSource.fixedCamera &&
        _zone.value.isDefined &&
        !_zone.value.enabled) {
      _setZone(_zone.value.copyWith(enabled: true));
    }
    if (!source.producesFrames) {
      _showError(
        'Phone monitoring is stopped. ${source.title} cannot be watched yet.',
        'توقفت المراقبة بالهاتف. لا يمكن مراقبة ${source.label(context)} بعد.',
      );
    }
  }

  Future<void> _testVideo() async {
    final detector = _detector;
    if (detector == null || _inGallery) return;
    // Releases the camera: live monitoring stops during the test.
    setState(() => _inGallery = true);
    try {
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VideoTestScreen(
            detector: detector,
            pose: _pose,
            path: file.path,
            settings: _settings,
            display: _display,
            initialZone: _videoZone,
            onZoneChanged: (zone) => _videoZone = zone,
            onOpenSettings: (context) =>
                _openSettings(context, InputSource.testVideo),
            recorder: IncidentRecorder(_services.log),
            verifier: _verifier,
            onFirstAid: _openFirstAid,
          ),
        ),
      );
    } catch (error) {
      _showError('Could not open the video', 'تعذّر فتح الفيديو', error);
    } finally {
      if (mounted) setState(() => _inGallery = false);
    }
  }

  Future<void> _pickImage() async {
    final detector = _detector;
    if (detector == null || _inGallery) return;
    setState(() => _inGallery = true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImageDetectionScreen(
            detector: detector,
            bytes: bytes,
            settings: _settings.value,
          ),
        ),
      );
    } catch (error) {
      _showError('Could not open the picture', 'تعذّر فتح الصورة', error);
    } finally {
      if (mounted) setState(() => _inGallery = false);
    }
  }

  /// The first-aid guide is in front.
  bool _firstAidOpen = false;

  Future<void> _openFirstAid() async {
    if (_firstAidOpen) return;
    _firstAidOpen = true;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const FirstAidScreen()));
    _firstAidOpen = false;
  }

  void _openSources() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SourcesScreen(
        sources: _sources,
        settings: _settings,
        zone: _zone,
        enabled: _detector != null,
        onSelect: _selectSource,
        onAnalyzePhoto: _pickImage,
      ),
    ),
  );

  void _openNet() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => RescueNetScreen(net: _net)));

  void _openEmergency() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => EmergencySheet(
        siren: _siren,
        net: _net,
        onFirstAid: () {
          Navigator.pop(sheet);
          _openFirstAid();
        },
      ),
    );
  }

  /// Starts the live monitor, or brings it back.
  void _showLive() {
    if (_detector == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _liveOpen = true;
      _liveShown = true;
      _tab = HomeTab.monitor;
    });
    _updateSound();
  }

  /// Back to the dashboard. Monitoring goes on behind it, except that a latched
  /// alarm must be acknowledged first.
  void _hideLive() {
    if (_alarmCount > 0) {
      _showError('Acknowledge the alarm first.', 'أكّد استلام الإنذار أولاً.');
      return;
    }
    setState(() => _liveShown = false);
  }

  void _stopLive() {
    setState(() {
      _liveOpen = false;
      _liveShown = false;
      _paused = false;
    });
    _siren.value = false;
    _updateSound();
    _alarmCount = 0;
    _alertLevel.value = AlertLevel.none;
    _summary.value = const LiveSummary();
  }

  /// A newly latched alarm brings the live monitor forward and, when
  /// auto-trigger is on, starts the rescue net countdown; acknowledging all
  /// alarms cancels it.
  void _onAlerts(AlertLevel level, int alarms) {
    _alertLevel.value = level;
    final raised = alarms > _alarmCount;
    _alarmCount = alarms;
    if (raised && _net.autoTrigger) _net.startCountdown();
    if (alarms == 0) _net.cancelCountdown();
    if (!raised) return;
    // Out of any page or sheet in front, but never out of the CPR guide.
    if (!_firstAidOpen) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    if (!_liveShown || _tab != HomeTab.monitor) _showLive();
  }

  /// Keeps `system_status/live` up to date while signed in.
  void _publishStatus() {
    final summary = _summary.value;
    _services.sync.publishStatus({
      'monitoring': summary.status != MonitorStatus.offline,
      'state': summary.status.name,
      'swimmers': summary.swimmers ?? 0,
      'source': _sources.active.name,
      'aiMode': _geminiOn ? 'gemini' : 'local',
    });
  }

  bool get _geminiOn =>
      _verifier.isConfigured && _settings.value.geminiVerifier;

  void _showTab(HomeTab tab) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final live = _liveShown && _tab == HomeTab.monitor;
    // Only the live monitor follows the phone's physical orientation.
    ScreenOrientation.follow(this, live);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final dark = live || Theme.of(context).brightness == Brightness.dark;
    final shell = PopScope(
      // Back returns to the dashboard before it leaves the app.
      canPop: _tab == HomeTab.monitor && !_liveShown,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != HomeTab.monitor) {
          _showTab(HomeTab.monitor);
        } else {
          _hideLive();
        }
      },
      child: Scaffold(
        backgroundColor: live ? AppColors.background : null,
        body: SafeArea(
          bottom: live && landscape,
          child: Column(
            children: [
              Expanded(child: _buildTabs(context)),
              _SirenBar(siren: _siren),
            ],
          ),
        ),
        // The picture gets the whole height of a phone held sideways.
        bottomNavigationBar: live && landscape
            ? null
            : live
            ? Theme(
                data: buildAppTheme(arabic: context.isArabic),
                child: Builder(builder: _buildBar),
              )
            : _buildBar(context),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: shell,
    );
  }

  Widget _buildTabs(BuildContext context) => IndexedStack(
    index: _tab.index,
    sizing: StackFit.expand,
    children: [
      IndexedStack(
        index: _liveShown ? 1 : 0,
        sizing: StackFit.expand,
        children: [
          ValueListenableBuilder(
            valueListenable: _settings,
            builder: (context, _, _) => MonitorDashboard(
              session: _services.session,
              summary: _summary,
              running: _liveOpen,
              source: _sources.active,
              ready: _detector != null,
              loadFailed: _loadFailed,
              onLive: _showLive,
              onTestVideo: _testVideo,
              onStop: _stopLive,
              onFirstAid: _openFirstAid,
              onSources: _openSources,
              onPhoto: _pickImage,
              onNet: _openNet,
              onProfile: () => _showTab(HomeTab.profile),
            ),
          ),
          if (_liveOpen)
            Theme(
              // High contrast for the picture, in light mode too.
              data: buildAppTheme(arabic: context.isArabic),
              child: Material(
                color: AppColors.background,
                child: _buildLive(context),
              ),
            )
          else
            const SizedBox.shrink(),
        ],
      ),
      const LearnScreen(),
      SafetyScreen(
        log: _services.log,
        sync: _services.sync,
        section: _safetySection,
        onSectionChanged: (s) => setState(() => _safetySection = s),
        onFirstAid: _openFirstAid,
      ),
      ProfileScreen(
        settings: _settings,
        display: _display,
        geminiConfigured: _verifier.isConfigured,
        onSettingsChanged: _saveSettings,
        onAdvanced: () => _openSettings(context, _sources.active),
      ),
    ],
  );

  Widget _buildBar(BuildContext context) => NavigationBar(
    selectedIndex: _tab.index,
    onDestinationSelected: (i) => _showTab(HomeTab.values[i]),
    destinations: [
      NavigationDestination(
        icon: ValueListenableBuilder(
          valueListenable: _alertLevel,
          builder: (context, level, child) => Badge(
            isLabelVisible: level != AlertLevel.none,
            backgroundColor: level == AlertLevel.alarm
                ? context.palette.alarm
                : context.palette.warning,
            child: child,
          ),
          child: const Icon(Icons.monitor_heart_outlined),
        ),
        selectedIcon: const Icon(Icons.monitor_heart),
        label: context.tr('Monitor', 'المراقبة'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.school_outlined),
        selectedIcon: const Icon(Icons.school),
        label: context.tr('Learn & AI', 'التعلم'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.health_and_safety_outlined),
        selectedIcon: const Icon(Icons.health_and_safety),
        label: context.tr('Safety', 'السلامة'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.person_outline),
        selectedIcon: const Icon(Icons.person),
        label: context.tr('Profile', 'الملف'),
      ),
    ],
  );

  Widget _buildLive(BuildContext context) {
    final source = _sources.active;
    return LiveCameraView(
      detector: _detector!,
      pose: _pose,
      active: source.producesFrames && !_inGallery && !_paused,
      settings: _settings,
      zone: _zone,
      onZoneChanged: _setZone,
      source: source,
      standby: source.producesFrames
          ? null
          : SourceStandby(
              source: source,
              url: _sources.urlOf(source),
              onOpenSources: _openSources,
            ),
      recorder: _liveRecorder,
      verifier: _verifier,
      net: _net,
      siren: _siren,
      onAlerts: _onAlerts,
      onOpenSettings: () => _openSettings(context, _sources.active),
      onEmergency: _openEmergency,
      display: _display,
      onDisplayChanged: (value) => _display.value = value,
      testAlarm: _testAlarm,
      zoneEditRequests: _zoneEditRequests,
      paused: _paused,
      onTogglePause: () => setState(() => _paused = !_paused),
      onBack: _hideLive,
      onFirstAid: _openFirstAid,
      onSummary: (value) => _summary.value = value,
    );
  }
}

/// Shown on every tab while the manual siren is on.
class _SirenBar extends StatelessWidget {
  const _SirenBar({required this.siren});

  final ValueNotifier<bool> siren;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: siren,
    builder: (context, on, _) => !on
        ? const SizedBox.shrink()
        : Material(
            color: AppColors.alarmSurface,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.campaign, color: Colors.white),
              title: Text(
                context.tr('Manual siren is on', 'الصفارة اليدوية تعمل'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.alarmSurface,
                ),
                onPressed: () => siren.value = false,
                child: Text(context.tr('Stop siren', 'إيقاف الصفارة')),
              ),
            ),
          ),
  );
}
