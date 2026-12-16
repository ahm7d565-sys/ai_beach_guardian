import 'dart:async';

import 'package:camera/camera.dart';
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
import '../services/stage_times.dart';
import '../services/verification.dart';
import '../services/water_scene.dart';
import '../state/display_settings.dart';
import '../state/incident_recorder.dart';
import '../state/rescue_net_controller.dart';
import '../theme/app_theme.dart';
import 'alert_overlay.dart';
import 'command_ui.dart';
import 'monitor_hud.dart';
import 'pool_view.dart';
import 'stats_hud.dart';

/// The Monitor tab: camera preview with live detection, tracking and drowning
/// alerts. It stays mounted while other tabs are shown, so monitoring goes on.
///
/// Only one frame is in flight at a time; frames arriving while the detector is
/// busy are dropped, so the preview stays smooth however slow inference is.
class LiveCameraView extends StatefulWidget {
  const LiveCameraView({
    super.key,
    required this.detector,
    required this.pose,
    required this.active,
    required this.settings,
    required this.zone,
    required this.onZoneChanged,
    required this.source,
    required this.standby,
    required this.recorder,
    required this.verifier,
    required this.net,
    required this.siren,
    required this.onAlerts,
    required this.onOpenSettings,
    required this.onEmergency,
    required this.display,
    required this.onDisplayChanged,
    required this.testAlarm,
    required this.zoneEditRequests,
    required this.paused,
    required this.onTogglePause,
    required this.onBack,
    required this.onFirstAid,
    required this.onSummary,
  });

  /// Monitoring was paused by hand. [active] is false too then.
  final bool paused;
  final VoidCallback onTogglePause;

  /// Back to the dashboard; monitoring goes on.
  final VoidCallback onBack;
  final VoidCallback onFirstAid;

  /// Told what the dashboard should show, after every change.
  final ValueChanged<LiveSummary> onSummary;

  /// Overlay, sound and haptics preferences.
  final ValueListenable<DisplaySettings> display;
  final ValueChanged<DisplaySettings> onDisplayChanged;

  /// True while the Settings "Test alarm" sounds.
  final ValueListenable<bool> testAlarm;

  /// Notifies when the pool zone editor should open (from Settings).
  final Listenable zoneEditRequests;

  /// Read on every frame, so changes apply immediately.
  final ValueListenable<GuardianSettings> settings;

  /// The camera's pool zone. [onZoneChanged] must update it.
  final ValueListenable<PoolZone> zone;
  final ValueChanged<PoolZone> onZoneChanged;

  final DetectorService detector;

  /// Non-null while skeletons are to be drawn.
  final ValueListenable<PoseService?> pose;

  /// Set to false to release the camera, e.g. while another screen is shown.
  final bool active;

  /// The selected input source, named in the HUD.
  final InputSource source;

  /// Shown instead of the camera for a source without frames.
  final Widget? standby;

  final IncidentRecorder recorder;

  /// Second-stage check of candidate alarms.
  final AlarmVerifier verifier;

  /// Its countdown is shown on the alarm screen.
  final RescueNetController net;

  /// Whether the user has switched the siren on by hand.
  final ValueListenable<bool> siren;

  /// Told the alert level and number of latched alarms after every change.
  final void Function(AlertLevel level, int alarms) onAlerts;

  final VoidCallback onOpenSettings;
  final VoidCallback onEmergency;

  @override
  State<LiveCameraView> createState() => _LiveCameraViewState();
}

class _LiveCameraViewState extends State<LiveCameraView>
    with WidgetsBindingObserver {
  CameraController? _controller;
  String? _error;
  bool _foreground = true;
  bool _busy = false;

  /// Serializes camera start and stop, which must never overlap.
  Future<void> _pendingOperation = Future.value();

  /// Bumped whenever the camera stops, to discard late results.
  int _generation = 0;

  final ValueNotifier<_LiveState> _state = ValueNotifier(const _LiveState());
  final Stopwatch _sinceLastResult = Stopwatch();
  double? _frameInterval;

  final GuardianMonitor _monitor = GuardianMonitor();
  final PipelineDebugLog _debugLog = PipelineDebugLog(
    InputSource.phoneCamera.title,
  );

  /// Skeletons arrive separately from detections: pose runs every 2nd frame
  /// and is never waited for.
  final ValueNotifier<List<PersonPose>> _poses = ValueNotifier(const []);
  bool _poseBusy = false;
  int _frameCount = 0;

  /// The detector model the current tracks come from.
  CameraAngle? _angle;
  final AlarmPlayer _alarmPlayer = AlarmPlayer();

  /// Monotonic time base of the monitor.
  final Stopwatch _clock = Stopwatch()..start();

  PoolZone get _zone => widget.zone.value;

  /// Polygon being edited, or null outside of edit mode.
  List<Offset>? _draft;

  /// Orientation of the latest camera frame, and of the polygon being edited.
  bool _landscape = false;
  bool _draftLandscape = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.zone.addListener(_onZoneNotified);
    widget.siren.addListener(_updateSound);
    widget.testAlarm.addListener(_updateSound);
    widget.display.addListener(_updateSound);
    widget.zoneEditRequests.addListener(_onZoneEditRequested);
    widget.settings.addListener(_onSettingsForCamera);
    _sync();
  }

  /// The resolution the running camera was opened with.
  bool? _highRes;

  /// Screen orientation at the last build, for [_checkRotation].
  bool _screenLandscape = false;

  /// Since when frames have been in the other orientation than the screen.
  Duration? _mismatchSince;

  /// The screen orientation the camera was last reopened for.
  bool? _reopenedFor;

  /// Self-healing for sideways frames. The camera plugin rotates frames by the
  /// screen orientation, but only learns of a new one from its next sensor
  /// reading after the turn; a phone held perfectly still may send none, and
  /// the models would keep getting sideways frames. Reopening the camera makes
  /// the plugin read the current orientation. At most once per orientation.
  void _checkRotation(Frame frame) {
    final frameLandscape = frame.uprightWidth > frame.uprightHeight;
    if (frameLandscape == _screenLandscape) {
      _mismatchSince = null;
      _reopenedFor = null;
      return;
    }
    final now = _clock.elapsed;
    final since = _mismatchSince ??= now;
    if (now - since < const Duration(milliseconds: 1500) ||
        _reopenedFor == _screenLandscape) {
      return;
    }
    _reopenedFor = _screenLandscape;
    _mismatchSince = null;
    debugPrint('Frames are sideways to the screen: reopening the camera.');
    _pendingOperation = _pendingOperation.then((_) async {
      if (mounted && _controller != null) await _stop();
    });
    _sync();
  }

  /// Reopens the camera when its resolution setting changes.
  void _onSettingsForCamera() {
    final wanted = widget.settings.value.highResCamera;
    if (_highRes == null || _highRes == wanted) return;
    // Set now, so that further setting changes do not restart it again.
    _highRes = wanted;
    _pendingOperation = _pendingOperation.then((_) async {
      if (!mounted || _controller == null) return;
      await _stop();
    });
    _sync();
  }

  void _onZoneEditRequested() {
    if (mounted && widget.standby == null && _controller != null) _editZone();
  }

  @override
  void didUpdateWidget(LiveCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is ignored on purpose: the permission dialog triggers it.
    if (state == AppLifecycleState.paused) {
      _foreground = false;
      _sync();
    } else if (state == AppLifecycleState.resumed && !_foreground) {
      _foreground = true;
      // The permission may have been granted in the system settings.
      _error = null;
      _sync();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.zone.removeListener(_onZoneNotified);
    widget.siren.removeListener(_updateSound);
    widget.testAlarm.removeListener(_updateSound);
    widget.display.removeListener(_updateSound);
    widget.zoneEditRequests.removeListener(_onZoneEditRequested);
    widget.settings.removeListener(_onSettingsForCamera);
    _graceTicker?.cancel();
    _alarmPlayer.dispose();
    final last = _pendingOperation.then((_) => _stop());
    unawaited(
      last.whenComplete(() {
        _state.dispose();
        _poses.dispose();
      }),
    );
    super.dispose();
  }

  /// Starts or stops the camera to match what is currently wanted.
  void _sync() {
    _pendingOperation = _pendingOperation.then((_) async {
      if (!mounted) return;
      final wanted = widget.active && _foreground;
      if (wanted && _controller == null && _error == null) {
        await _start();
      } else if (!wanted && _controller != null) {
        await _stop();
      }
    });
  }

  Future<void> _start() async {
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('noCamera', 'No camera was found.');
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // 480p by default: the models see 448 or 320 pixels anyway, and the
      // camera plugin copies every streamed frame, dropped or not.
      final highRes = widget.settings.value.highResCamera;
      controller = CameraController(
        camera,
        highRes ? ResolutionPreset.high : ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _highRes = highRes;
      await controller.initialize();
      final generation = _generation;
      await controller.startImageStream(
        (image) => _onFrame(image, controller!, generation),
      );
      _controller = controller;
    } catch (error) {
      await controller?.dispose();
      _error = error is CameraException
          ? '${error.code}: ${error.description ?? 'camera error'}'
          : '$error';
      debugPrint('Could not start the camera: $error');
    }
    if (mounted) setState(() {});
  }

  Future<void> _stop() async {
    final controller = _controller;
    if (controller == null) return;
    _controller = null;
    _generation++;
    _sinceLastResult
      ..stop()
      ..reset();
    _frameInterval = null;
    if (mounted) {
      _poses.value = const [];
      // Tracks mean nothing after a pause; alarms stay until acknowledged.
      _publish(_LiveState(snapshot: _monitor.interrupt()));
      setState(() {});
    }
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } on CameraException catch (error) {
      debugPrint('Could not stop the image stream: $error');
    }
    await controller.dispose();
  }

  Future<void> _onFrame(
    CameraImage image,
    CameraController controller,
    int generation,
  ) async {
    if (_busy || generation != _generation || image.planes.length < 3) return;
    _busy = true;
    try {
      final total = Stopwatch()..start();
      final settings = widget.settings.value;
      final capturedAt = _clock.elapsedMicroseconds / 1e6;
      final frame = _toFrame(image, controller);
      final source = total.elapsed;
      _landscape = frame.uprightWidth > frame.uprightHeight;
      _checkRotation(frame);
      // With "Focus AI on pool zone", only the pool is analyzed, which gives
      // swimmers more model pixels.
      final shape = frame.uprightWidth / frame.uprightHeight;
      final zone = _zone.appliesTo(shape) ? _zone : _monitor.autoZone(shape);
      final roi = settings.focusOnZone ? zone?.cropFor(shape) : null;
      unawaited(_estimatePose(frame, roi, generation));
      final result = await widget.detector.detect(
        frame,
        roi: roi,
        isUsable: settings.isTrackable,
        personEvery: settings.personNetEvery,
        addMissedPersons: settings.hybridPersonNet,
        lookCloser: _monitor.nextLooks(shape),
        closeUp: _monitor.nextCloseUp(roi, shape),
      );
      if (!mounted || generation != _generation) return;
      // Made by a model that has been switched away from meanwhile.
      if (result.angle != widget.settings.value.cameraAngle) return;
      // Tracks of one model are not continued with the other.
      if (_angle != null && _angle != result.angle) _monitor.interrupt();
      _angle = result.angle;
      final verify = settings.geminiVerifier && widget.verifier.isConfigured;
      final tracking = Stopwatch()..start();
      final snapshot = _monitor.process(
        result.detections,
        now: capturedAt,
        aspectRatio: result.imageWidth / result.imageHeight,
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
        source: source,
        track: tracking.elapsed,
        total: total.elapsed,
        pose: widget.pose.value?.lastTime,
      );
      _debugLog.record(result, snapshot, settings, times: times);
      if (verify) widget.verifier.check(snapshot, frame, _onVerified);
      widget.recorder.observe(
        snapshot,
        source: InputSource.phoneCamera.title,
        angle: result.angle,
        frame: frame,
      );
      _publish(
        _LiveState(
          result: result,
          fps: _updateFps(),
          snapshot: snapshot,
          times: times,
        ),
      );
    } catch (error) {
      debugPrint('Detection failed: $error');
      if (mounted && generation == _generation) {
        _publish(
          _LiveState(
            error: '$error',
            snapshot: MonitorSnapshot(alarms: _monitor.alarms),
          ),
        );
      }
    } finally {
      _busy = false;
    }
  }

  /// Starts a pose estimate on every 2nd frame, without holding up detection.
  Future<void> _estimatePose(Frame frame, Rect? roi, int generation) async {
    final pose = widget.pose.value;
    if (pose == null) {
      if (_poses.value.isNotEmpty) _poses.value = const [];
      return;
    }
    if ((_frameCount++).isOdd || _poseBusy) return;
    _poseBusy = true;
    try {
      final poses = await pose.estimate(frame, roi: roi);
      if (mounted &&
          generation == _generation &&
          identical(widget.pose.value, pose)) {
        _poses.value = poses;
      }
    } catch (error) {
      // Also reached when the toggle is switched off mid-estimate.
      debugPrint('Pose estimation failed: $error');
    } finally {
      _poseBusy = false;
    }
  }

  /// Counts the startup period down between frames.
  Timer? _graceTicker;

  void _publish(_LiveState state) {
    _state.value = state;
    if (state.snapshot.graceSeconds <= 0) {
      _graceTicker?.cancel();
      _graceTicker = null;
    } else {
      _graceTicker ??= Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) _republish(_monitor.refresh());
      });
    }
    _updateSound();
    widget.onAlerts(state.snapshot.level, state.snapshot.alarms.length);
    widget.onSummary(
      LiveSummary(
        status: _statusOf(state),
        swimmers: _isLive && state.result != null
            ? state.snapshot.people.length
            : null,
      ),
    );
  }

  bool get _isLive => widget.standby == null && _controller != null;

  MonitorStatus _statusOf(_LiveState state) =>
      // A latched alarm outranks everything, even a stopped camera.
      state.snapshot.level == AlertLevel.alarm
      ? MonitorStatus.alarm
      : !_isLive || state.result == null
      ? MonitorStatus.offline
      : monitorStatus(state.snapshot);

  /// One player for alarms and the manual siren: two would take the audio focus
  /// from each other.
  /// The manual siren and the alarm test always sound; a Level 2 alarm only
  /// while the alarm sound is on.
  void _updateSound() => _alarmPlayer.setPlaying(
    (_state.value.snapshot.level == AlertLevel.alarm &&
            widget.display.value.alarmSound) ||
        widget.siren.value ||
        widget.testAlarm.value,
  );

  void _acknowledge() {
    _republish(_monitor.acknowledge());
    widget.recorder.acknowledged();
  }

  void _onVerified(DrowningAlarm candidate, Verification result) {
    if (mounted) _republish(_monitor.resolve(candidate, result));
  }

  /// The same frame with a new conclusion.
  void _republish(MonitorSnapshot snapshot) {
    final current = _state.value;
    _publish(
      _LiveState(
        result: current.result,
        fps: current.fps,
        error: current.error,
        times: current.times,
        snapshot: snapshot,
      ),
    );
  }

  void _editZone() => setState(() {
    _draftLandscape = _landscape;
    _draft = _zone.landscape == _landscape && _zone.isDefined
        ? [..._zone.points]
        : [...PoolZone.startingCorners];
  });

  void _onZoneNotified() => setState(() {});

  void _setZone(PoolZone zone) {
    setState(() => _draft = null);
    widget.onZoneChanged(zone);
    _publish(_LiveState(snapshot: _monitor.interrupt()));
  }

  /// Smoothed number of frames processed by the detector per second.
  double? _updateFps() {
    if (_sinceLastResult.isRunning) {
      final interval = _sinceLastResult.elapsedMicroseconds / 1e6;
      final previous = _frameInterval;
      _frameInterval = previous == null
          ? interval
          : previous * 0.8 + interval * 0.2;
    }
    _sinceLastResult
      ..reset()
      ..start();
    final interval = _frameInterval;
    return interval == null || interval <= 0 ? null : 1 / interval;
  }

  Yuv420Frame _toFrame(CameraImage image, CameraController controller) {
    final [y, u, v] = image.planes;
    return Yuv420Frame(
      y: y.bytes,
      u: u.bytes,
      v: v.bytes,
      width: image.width,
      height: image.height,
      yRowStride: y.bytesPerRow,
      uvRowStride: u.bytesPerRow,
      uvPixelStride: u.bytesPerPixel ?? 1,
      rotation: _rotationFor(controller),
    );
  }

  /// Clockwise rotation that makes a sensor frame match the preview.
  int _rotationFor(CameraController controller) {
    final value = controller.value;
    final device = switch (value.lockedCaptureOrientation ??
        value.deviceOrientation) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };
    final sensor = controller.description.sensorOrientation;
    final front =
        controller.description.lensDirection == CameraLensDirection.front;
    return (front ? sensor + device : sensor - device + 360) % 360;
  }

  /// Height kept free above the bottom edge for the dock.
  static const double _dockHeight = 92;

  /// Width of the dock down the side in landscape.
  static const double _dockWidth = 88;

  @override
  Widget build(BuildContext context) {
    final landscapeScreen =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    _screenLandscape = landscapeScreen;
    // Only while there is a picture to draw the zone on.
    final draft = widget.standby == null && _controller != null ? _draft : null;
    final sideDock = landscapeScreen && draft == null;
    return ListenableBuilder(
      listenable: widget.display,
      builder: (context, _) {
        final display = widget.display.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: AppColors.background,
              child: widget.standby ?? _buildCamera(display),
            ),
            // Hidden while editing, so that no corner is behind it.
            if (draft == null)
              Positioned(
                left: AppSpacing.sm,
                top: AppSpacing.sm,
                right: sideDock ? _dockWidth + AppSpacing.sm : AppSpacing.sm,
                child: ListenableBuilder(
                  listenable: Listenable.merge([_state, widget.settings]),
                  builder: (context, _) => _buildHud(_state.value, display),
                ),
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
                    PoolZone(
                      points: draft,
                      enabled: true,
                      landscape: _draftLandscape,
                    ),
                  ),
                  onReset: () => setState(() => _draft = []),
                  onToggle: () =>
                      _setZone(_zone.copyWith(enabled: !_zone.enabled)),
                  onCancel: () => setState(() => _draft = null),
                ),
              )
            else if (sideDock)
              Positioned(
                top: AppSpacing.sm,
                bottom: AppSpacing.sm,
                right: AppSpacing.sm,
                child: Center(child: _buildDock(display, vertical: true)),
              )
            else
              Positioned(
                left: AppSpacing.sm,
                right: AppSpacing.sm,
                bottom: AppSpacing.sm,
                child: _buildDock(display, vertical: false),
              ),
            // Above everything, so an alarm survives camera errors and
            // restarts.
            ValueListenableBuilder(
              valueListenable: _state,
              builder: (context, state, _) => AlertOverlay(
                snapshot: state.snapshot,
                onAcknowledge: _acknowledge,
                net: widget.net,
                haptics: display.haptics,
                bottomInset: sideDock ? 0 : _dockHeight,
                onUnmute: display.alarmSound ? null : () => _setSound(true),
                onFirstAid: widget.onFirstAid,
              ),
            ),
          ],
        );
      },
    );
  }

  void _setSound(bool on) =>
      widget.onDisplayChanged(widget.display.value.copyWith(alarmSound: on));

  Widget _buildDock(DisplaySettings display, {required bool vertical}) =>
      QuickDock(
        vertical: vertical,
        haptics: display.haptics,
        actions: [
          DockAction(
            icon: Icons.pentagon_outlined,
            label: context.tr('Pool zone', 'المنطقة'),
            selected: _zone.enabled && _zone.isDefined,
            onPressed: widget.standby == null && _controller != null
                ? _editZone
                : null,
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
            icon: widget.paused ? Icons.play_arrow : Icons.pause,
            label: widget.paused
                ? context.tr('Resume', 'استئناف')
                : context.tr('Pause', 'إيقاف مؤقت'),
            selected: widget.paused,
            onPressed: widget.standby == null ? widget.onTogglePause : null,
          ),
          DockAction(
            icon: Icons.emergency,
            label: context.tr('Emergency', 'طوارئ'),
            filled: true,
            color: AppColors.alarm,
            onPressed: widget.onEmergency,
          ),
        ],
      );

  Widget _buildHud(_LiveState state, DisplaySettings display) {
    final live = _isLive;
    final result = live ? state.result : null;
    final zoneLine = describeZone(
      _zone,
      landscape: _landscape,
      zoom: result?.zoom,
      automatic: state.snapshot.autoZone,
    );
    final notice = !live
        ? null
        : state.error != null
        ? HudNotice(
            text: 'Detection is interrupted. Trying again…',
            arabic: 'توقف الكشف مؤقتاً. تتم إعادة المحاولة…',
            color: AppColors.alarm,
          )
        : result == null
        ? null
        : monitorNotice(state.snapshot, personNet: result.personNet);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MonitorTopBar(
          status: _statusOf(state),
          source: widget.source.label(context),
          swimmers: result == null ? null : state.snapshot.people.length,
          onUnmute: display.alarmSound ? null : () => _setSound(true),
          onSettings: widget.onOpenSettings,
          leading: BackButton(onPressed: widget.onBack),
        ),
        AnimatedSize(
          duration: AppMotion.medium,
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (display.showDebugHud && live) ...[
                const SizedBox(height: AppSpacing.xs),
                PerfPill(
                  model: widget.settings.value.cameraAngle.shortName,
                  fps: result == null ? null : state.fps,
                  inferenceMs: state.times?.totalMs,
                  stages: state.times?.compact,
                  details: [...state.describe(), zoneLine],
                ),
              ],
              if (notice != null) ...[
                const SizedBox(height: AppSpacing.xs),
                notice,
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCamera(DisplaySettings display) {
    if (widget.paused) {
      return MonitorMessage(
        icon: Icons.pause_circle_outline,
        title: context.tr('Monitoring is paused', 'المراقبة متوقفة مؤقتاً'),
        text: context.tr(
          'No swimmer is being watched.',
          'لا يُراقَب أي سبّاح الآن.',
        ),
        action: FilledButton.icon(
          onPressed: widget.onTogglePause,
          icon: const Icon(Icons.play_arrow),
          label: Text(context.tr('Resume monitoring', 'استئناف المراقبة')),
        ),
      );
    }
    if (_error case final error?) {
      final denied = error.startsWith('CameraAccess');
      return MonitorMessage(
        icon: Icons.no_photography_outlined,
        title: context.tr('Camera unavailable', 'الكاميرا غير متاحة'),
        text: denied
            ? context.tr(
                'SAVER needs the camera to watch the pool. Allow it in the '
                    'phone settings, then try again. Test videos work without '
                    'it.',
                'يحتاج SAVER إلى الكاميرا لمراقبة المسبح. اسمح بها من إعدادات '
                    'الهاتف ثم أعد المحاولة. فيديوهات الاختبار تعمل بدونها.',
              )
            : context.tr(
                'Close other apps that use the camera, then try again.',
                'أغلق التطبيقات الأخرى التي تستخدم الكاميرا ثم أعد المحاولة.',
              ),
        action: FilledButton(
          onPressed: () {
            setState(() => _error = null);
            _sync();
          },
          child: Text(context.tr('Try again', 'إعادة المحاولة')),
        ),
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const Center(child: PulsingDot(color: AppColors.accent, size: 16));
    }
    return Center(
      // The overlays are children of the preview, so they share its bounds.
      child: Directionality(
        // Picture coordinates do not mirror in Arabic.
        textDirection: TextDirection.ltr,
        child: CameraPreview(
          controller,
          child: ListenableBuilder(
            listenable: Listenable.merge([_state, _poses, widget.pose]),
            builder: (context, _) => _buildOverlays(_state.value, display),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlays(_LiveState state, DisplaySettings display) {
    final result = state.result;
    return FrameFit(
      frameAspectRatio: result == null || !display.frameFit
          ? null
          : result.imageWidth / result.imageHeight,
      child: PoolOverlays(
        showSightings: display.showSightings,
        showOutsideZone: display.showOutsideZone,
        snapshot: state.snapshot,
        poses: widget.pose.value == null ? const [] : _poses.value,
        zone: _zone,
        landscape: _landscape,
        draft: _draft,
        onDraftChanged: (points) => setState(() => _draft = points),
      ),
    );
  }
}

@immutable
class _LiveState {
  const _LiveState({
    this.result,
    this.fps,
    this.error,
    this.snapshot = const MonitorSnapshot(),
    this.times,
  });

  final DetectionResult? result;
  final StageTimes? times;
  final double? fps;
  final String? error;
  final MonitorSnapshot snapshot;

  List<String> describe() {
    final error = this.error;
    if (error != null) return const ['Detection interrupted'];
    final result = this.result;
    if (result == null) return const ['Waiting for first frame…'];
    return [
      'Model: ${result.angle.title} (${result.angle.shortName})',
      'Backend: ${result.backend}',
      if (times case final times?) ...[
        'Frame ${times.totalMs} ms · slowest: ${times.bottleneck}',
        'Source ${times.sourceMs} · preprocess ${times.preprocessMs} · '
            'detector ${times.drowningModelMs} ms',
        'Person net ${times.personModelMs ?? '–'} · '
            'pose ${times.poseMs ?? '–'} · post ${times.postprocessMs} ms',
      ],
      'Person safety net: ${personNetState(result)}',
      'Tracked: ${snapshot.people.length} · '
          'missing: ${snapshot.missing.length}',
    ];
  }
}
