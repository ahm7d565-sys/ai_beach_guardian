import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../models/input_source.dart';
import '../services/alarm_player.dart';
import '../services/alarm_verifier.dart';
import '../services/detection.dart';
import '../services/detector_models.dart';
import '../services/detector_service.dart';
import '../services/drowning_filter.dart';
import '../services/guardian_monitor.dart';
import '../services/guardian_settings.dart';
import '../services/image_preprocessor.dart';
import '../services/pipeline_debug_log.dart';
import '../services/pool_zone.dart';
import '../services/pose_service.dart';
import '../services/screen_orientation.dart';
import '../services/stage_times.dart';
import '../services/verification.dart';
import '../services/video_frames.dart';
import '../services/water_scene.dart';
import '../state/display_settings.dart';
import '../state/incident_recorder.dart';
import '../theme/app_theme.dart';
import 'alert_overlay.dart';
import 'command_ui.dart';
import 'monitor_hud.dart';
import 'pool_view.dart';
import 'stats_hud.dart';

/// Runs the live camera's detection pipeline on the frames of a video file.
///
/// The monitor's clock is the video position, and the video plays in real time
/// however fast the phone processes the frames, so a second is a second.
class VideoTestScreen extends StatefulWidget {
  const VideoTestScreen({
    super.key,
    required this.detector,
    required this.pose,
    required this.path,
    required this.settings,
    required this.initialZone,
    required this.onZoneChanged,
    required this.onOpenSettings,
    required this.recorder,
    required this.verifier,
    required this.display,
    required this.onFirstAid,
  });

  /// Opens the first-aid guide.
  final VoidCallback onFirstAid;

  /// Overlay, sound and haptics preferences, shared with the live monitor.
  final ValueNotifier<DisplaySettings> display;

  /// Logs the alarms raised while playing.
  final IncidentRecorder recorder;

  /// Second-stage check of candidate alarms.
  final AlarmVerifier verifier;

  final DetectorService detector;

  /// Non-null while skeletons are to be drawn.
  final ValueListenable<PoseService?> pose;
  final String path;
  final ValueListenable<GuardianSettings> settings;

  /// A zone of its own: the camera's does not fit another viewpoint.
  final PoolZone initialZone;
  final ValueChanged<PoolZone> onZoneChanged;
  final Future<void> Function(BuildContext context) onOpenSettings;

  @override
  State<VideoTestScreen> createState() => _VideoTestScreenState();
}

class _VideoTestScreenState extends State<VideoTestScreen>
    with WidgetsBindingObserver {
  /// Least video time between analyzed frames.
  static const Duration _step = Duration(milliseconds: 100);

  /// Counts the startup period down between frames.
  Timer? _graceTicker;

  final GuardianMonitor _monitor = GuardianMonitor();
  final PipelineDebugLog _debugLog = PipelineDebugLog(
    InputSource.testVideo.title,
  );
  final AlarmPlayer _alarmPlayer = AlarmPlayer();

  late PoolZone _zone = widget.initialZone;
  List<Offset>? _draft;

  Duration? _duration;
  Duration _position = Duration.zero;
  Duration _next = Duration.zero;
  ui.Image? _image;
  DetectionResult? _result;
  StageTimes? _times;
  MonitorSnapshot _snapshot = const MonitorSnapshot();
  String? _error;
  List<PersonPose> _poses = const [];
  int _frameCount = 0;

  /// The detector model the current tracks come from.
  CameraAngle? _angle;

  bool _playing = false;

  /// The playback loop, while one is running.
  Future<void>? _loop;

  bool get _landscape {
    final image = _image;
    return image != null && image.width > image.height;
  }

  bool get _finished {
    final duration = _duration;
    return duration != null && _next >= duration;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A wide test clip is usually watched with the phone sideways.
    ScreenOrientation.follow(this, true);
    widget.display.addListener(_onDisplay);
    // A test is meant to be heard: it never starts muted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _setSound(true);
    });
    _open();
  }

  void _setSound(bool on) =>
      widget.display.value = widget.display.value.copyWith(alarmSound: on);

  void _onDisplay() {
    if (!mounted) return;
    setState(() => _show(_snapshot));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _pause();
  }

  @override
  void dispose() {
    ScreenOrientation.follow(this, false);
    WidgetsBinding.instance.removeObserver(this);
    widget.display.removeListener(_onDisplay);
    _playing = false;
    _graceTicker?.cancel();
    _alarmPlayer.dispose();
    _image?.dispose();
    unawaited(VideoFrames.close().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final duration = await VideoFrames.open(widget.path);
      final first = await VideoFrames.frameAt(Duration.zero);
      if (first == null || duration <= Duration.zero) {
        throw StateError('This video cannot be decoded.');
      }
      final image = await _toImage(first);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _duration = duration;
        _image = image;
      });
    } catch (error) {
      debugPrint('Could not open the video: $error');
      if (mounted) setState(() => _error = '$error');
    }
  }

  static Future<ui.Image> _toImage(RgbaFrame frame) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      frame.bytes,
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  void _play() {
    if (_playing || _duration == null || _finished) return;
    setState(() {
      _playing = true;
      _draft = null;
      _error = null;
    });
    final previous = _loop ?? Future<void>.value();
    _loop = previous.then((_) => _run());
  }

  void _pause() {
    if (mounted && _playing) setState(() => _playing = false);
  }

  Future<void> _run() async {
    var start = _next;
    final clock = Stopwatch()..start();
    try {
      while (mounted && _playing && !_finished) {
        final shown = _next;
        await _analyze(shown);
        // Not analyzed (paused, or the model was switched): again.
        if (_next == shown) continue;
        final playhead = start + clock.elapsed;
        _next = nextVideoPosition(
          shown: shown,
          playhead: playhead,
          step: _step,
        );
        if (_next > playhead) {
          await Future<void>.delayed(_next - playhead);
        } else if (_next < playhead) {
          // Even skipping cannot keep up: real time continues from here.
          start = _next;
          clock.reset();
        }
      }
    } catch (error) {
      debugPrint('The video analysis stopped: $error');
      if (mounted) _error = '$error';
    }
    if (mounted && (_finished || _error != null)) {
      setState(() => _playing = false);
    }
  }

  Future<void> _analyze(Duration position) async {
    final total = Stopwatch()..start();
    final frame = await VideoFrames.frameAt(position);
    final decoded = total.elapsed;
    if (!mounted || !_playing) return;
    // An undecodable frame is skipped, not treated as an empty pool.
    if (frame == null) {
      _next = position + _step;
      return;
    }
    final settings = widget.settings.value;
    final aspectRatio = frame.width / frame.height;
    final zone = _zone.appliesTo(aspectRatio)
        ? _zone
        : _monitor.autoZone(aspectRatio);
    final roi = settings.focusOnZone ? zone?.cropFor(aspectRatio) : null;
    final result = await widget.detector.detect(
      frame,
      roi: roi,
      isUsable: settings.isTrackable,
      personEvery: settings.personNetEvery,
      addMissedPersons: settings.hybridPersonNet,
      lookCloser: _monitor.nextLooks(aspectRatio),
      closeUp: _monitor.nextCloseUp(roi, aspectRatio),
    );
    final poses = await _estimatePose(frame, roi);
    final image = await _toImage(frame);
    // A result from a model that was just switched away from is dropped, and
    // the same frame analyzed again.
    if (!mounted ||
        !_playing ||
        result.angle != widget.settings.value.cameraAngle) {
      image.dispose();
      return;
    }
    if (_angle != null && _angle != result.angle) _monitor.interrupt();
    _angle = result.angle;
    final verify = settings.geminiVerifier && widget.verifier.isConfigured;
    final tracking = Stopwatch()..start();
    final snapshot = _monitor.process(
      result.detections,
      now: position.inMicroseconds / 1e6,
      aspectRatio: aspectRatio,
      settings: settings,
      zone: _zone,
      personNetSkipped: result.personSkipped,
      persons: result.persons,
      closerLooks: result.closerLooks,
      closeUp: result.closeUp,
      water: settings.waterGate ? WaterMap.of(frame) : null,
      holdAlarms: verify,
    );
    final times = StageTimes.of(
      result,
      source: decoded,
      track: tracking.elapsed,
      total: total.elapsed,
      pose: widget.pose.value?.lastTime,
    );
    _debugLog.record(result, snapshot, settings, times: times);
    if (verify) widget.verifier.check(snapshot, frame, _onVerified);
    widget.recorder.observe(
      snapshot,
      source: InputSource.testVideo.title,
      angle: result.angle,
      frame: frame,
    );
    final old = _image;
    setState(() {
      _image = image;
      _result = result;
      _times = times;
      _poses = poses;
      _position = position;
      _next = position + _step;
      _show(snapshot);
    });
    old?.dispose();
  }

  /// Skeletons for every 2nd analyzed frame; the one between keeps them.
  Future<List<PersonPose>> _estimatePose(Frame frame, Rect? roi) async {
    final pose = widget.pose.value;
    if (pose == null) return const [];
    if ((_frameCount++).isOdd) return _poses;
    try {
      return await pose.estimate(frame, roi: roi);
    } catch (error) {
      debugPrint('Pose estimation failed: $error');
      return const [];
    }
  }

  void _onVerified(DrowningAlarm candidate, Verification result) {
    if (!mounted) return;
    setState(() => _show(_monitor.resolve(candidate, result)));
  }

  void _show(MonitorSnapshot snapshot) {
    _snapshot = snapshot;
    if (snapshot.graceSeconds <= 0) {
      _graceTicker?.cancel();
      _graceTicker = null;
    } else {
      _graceTicker ??= Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() => _show(_monitor.refresh()));
      });
    }
    _alarmPlayer.setPlaying(
      snapshot.level == AlertLevel.alarm && widget.display.value.alarmSound,
    );
  }

  Future<void> _restart() async {
    _playing = false;
    await _loop;
    if (!mounted) return;
    setState(() {
      _show(_monitor.reset());
      _position = Duration.zero;
      _next = Duration.zero;
      _result = null;
      _poses = const [];
    });
    _play();
  }

  void _editZone() {
    _pause();
    setState(() {
      _draft = _zone.landscape == _landscape && _zone.isDefined
          ? [..._zone.points]
          : [...PoolZone.startingCorners];
    });
  }

  void _setZone(PoolZone zone) {
    setState(() {
      _zone = zone;
      _draft = null;
      _show(_monitor.interrupt());
    });
    widget.onZoneChanged(zone);
  }

  /// Height kept free above the bottom edge for the dock.
  static const double _dockHeight = 92;
  static const double _dockWidth = 88;

  @override
  Widget build(BuildContext context) => Theme(
    // The video keeps its dark, high-contrast frame in light mode too.
    data: buildAppTheme(arabic: context.isArabic),
    child: Builder(
      builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(body: SafeArea(child: _buildPlayer(context))),
      ),
    ),
  );

  Widget _buildPlayer(BuildContext context) {
    final image = _image;
    final duration = _duration;
    if (image == null || duration == null) {
      final error = _error;
      return Stack(
        children: [
          if (error == null)
            const Center(child: PulsingDot(color: AppColors.accent, size: 16))
          else
            MonitorMessage(
              icon: Icons.videocam_off_outlined,
              title: context.tr(
                'Could not open the video',
                'تعذّر فتح الفيديو',
              ),
              text: context.tr(
                'Try another file (MP4, H.264).',
                'جرّب ملفاً آخر (MP4 بترميز H.264).',
              ),
            ),
          const PositionedDirectional(
            start: AppSpacing.sm,
            top: AppSpacing.sm,
            child: BackButton(),
          ),
        ],
      );
    }
    final draft = _draft;
    final landscapeScreen =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final sideDock = landscapeScreen && draft == null;
    final display = widget.display.value;
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildFrame(image, display),
        if (draft == null)
          Positioned(
            left: AppSpacing.sm,
            top: AppSpacing.sm,
            right: sideDock ? _dockWidth + AppSpacing.sm : AppSpacing.sm,
            child: _buildHud(context, duration, display),
          ),
        if (draft != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ZoneToolbar(
              draft: draft,
              zone: _zone,
              onSave: () => _setZone(
                PoolZone(points: draft, enabled: true, landscape: _landscape),
              ),
              onReset: () => setState(() => _draft = []),
              onToggle: () => _setZone(_zone.copyWith(enabled: !_zone.enabled)),
              onCancel: () => setState(() => _draft = null),
            ),
          )
        else if (sideDock)
          Positioned(
            top: AppSpacing.sm,
            bottom: AppSpacing.sm,
            right: AppSpacing.sm,
            child: Center(child: _buildDock(context, display, vertical: true)),
          )
        else
          Positioned(
            left: AppSpacing.sm,
            right: AppSpacing.sm,
            bottom: AppSpacing.sm,
            child: _buildDock(context, display, vertical: false),
          ),
        AlertOverlay(
          snapshot: _snapshot,
          haptics: display.haptics,
          bottomInset: sideDock ? 0 : _dockHeight,
          onAcknowledge: () {
            setState(() => _show(_monitor.acknowledge()));
            widget.recorder.acknowledged();
          },
          onUnmute: display.alarmSound ? null : () => _setSound(true),
          onFirstAid: widget.onFirstAid,
        ),
      ],
    );
  }

  Widget _buildDock(
    BuildContext context,
    DisplaySettings display, {
    required bool vertical,
  }) => QuickDock(
    vertical: vertical,
    haptics: display.haptics,
    actions: [
      DockAction(
        icon: Icons.pentagon_outlined,
        label: context.tr('Pool zone', 'المنطقة'),
        selected: _zone.enabled && _zone.isDefined,
        onPressed: _editZone,
      ),
      DockAction(
        icon: display.alarmSound ? Icons.volume_up : Icons.volume_off,
        label: display.alarmSound
            ? context.tr('Sound on', 'الصوت')
            : context.tr('Muted', 'صامت'),
        selected: !display.alarmSound,
        color: AppColors.warning,
        onPressed: () => _setSound(!display.alarmSound),
      ),
      DockAction(
        icon: _playing ? Icons.pause : Icons.play_arrow,
        label: _playing
            ? context.tr('Pause', 'إيقاف مؤقت')
            : context.tr('Play', 'تشغيل'),
        selected: !_playing && !_finished,
        onPressed: _finished
            ? null
            : _playing
            ? _pause
            : _play,
      ),
      DockAction(
        icon: Icons.replay,
        label: context.tr('Restart', 'إعادة'),
        onPressed: _restart,
      ),
      DockAction(
        icon: Icons.medical_services_outlined,
        label: context.tr('First aid', 'إسعاف'),
        color: AppColors.alarm,
        filled: true,
        onPressed: widget.onFirstAid,
      ),
    ],
  );

  /// The frame with its overlays, as large as fits.
  Widget _buildFrame(ui.Image image, DisplaySettings display) => ColoredBox(
    color: AppColors.background,
    child: Center(
      child: AspectRatio(
        aspectRatio: image.width / image.height,
        // Picture coordinates do not mirror in Arabic.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawImage(image: image, fit: BoxFit.fill),
              PoolOverlays(
                snapshot: _snapshot,
                showSightings: display.showSightings,
                showOutsideZone: display.showOutsideZone,
                poses: widget.pose.value == null ? const [] : _poses,
                zone: _zone,
                landscape: _landscape,
                draft: _draft,
                onDraftChanged: (points) => setState(() => _draft = points),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildHud(
    BuildContext context,
    Duration duration,
    DisplaySettings display,
  ) {
    final result = _result;
    final zoneLine = describeZone(
      _zone,
      landscape: _landscape,
      zoom: result?.zoom,
      automatic: _snapshot.autoZone,
    );
    final level = _snapshot.level;
    final status = level == AlertLevel.alarm
        ? MonitorStatus.alarm
        : result == null || !_playing
        ? MonitorStatus.offline
        : monitorStatus(_snapshot);
    final notice = _error != null
        ? HudNotice(
            text: 'The analysis stopped. Press Restart.',
            arabic: 'توقف التحليل. المس «إعادة».',
            color: AppColors.alarm,
          )
        : _finished
        ? const HudNotice(
            text: 'End of video',
            arabic: 'انتهى الفيديو',
            color: AppColors.accent,
          )
        : result == null && !_playing
        ? const HudNotice(
            text: 'Press Play to start the analysis',
            arabic: 'المس «تشغيل» لبدء التحليل',
            color: AppColors.accent,
          )
        : result == null || !_playing
        ? null
        : monitorNotice(_snapshot, personNet: result.personNet);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MonitorTopBar(
          status: status,
          source: InputSource.testVideo.label(context),
          swimmers: result == null ? null : _snapshot.people.length,
          onUnmute: display.alarmSound ? null : () => _setSound(true),
          onSettings: () => widget.onOpenSettings(context),
          leading: const BackButton(),
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            minHeight: 3,
            value: (_position.inMicroseconds / duration.inMicroseconds).clamp(
              0,
              1,
            ),
          ),
        ),
        if (display.showDebugHud) ...[
          const SizedBox(height: AppSpacing.xs),
          ValueListenableBuilder(
            valueListenable: widget.settings,
            builder: (context, settings, _) => PerfPill(
              model: result?.angle.shortName ?? settings.cameraAngle.shortName,
              inferenceMs: _times?.totalMs,
              stages: _times?.compact,
              details: [
                if (_times case final times?)
                  'Frame ${times.totalMs} ms (video decode ${times.sourceMs}) '
                      '· slowest: ${times.bottleneck}',
                if (result != null) 'Backend: ${result.backend}',
                'Video: ${_seconds(_position)} / ${_seconds(duration)}',
                if (result != null)
                  'Person safety net: ${personNetState(result)}',
                'Tracked: ${_snapshot.people.length} · '
                    'missing: ${_snapshot.missing.length}',
                zoneLine,
              ],
            ),
          ),
        ],
        if (notice != null) ...[const SizedBox(height: AppSpacing.xs), notice],
      ],
    );
  }

  static String _seconds(Duration d) =>
      '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
}
