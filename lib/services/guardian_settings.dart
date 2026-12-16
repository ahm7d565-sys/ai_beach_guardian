import 'package:flutter/foundation.dart';

import '../config/detection_config.dart';
import 'detection.dart';
import 'detector_models.dart';
import 'yolo_postprocessor.dart' show kDisplayConfidence;

/// Values the user can change while the app is running.
@immutable
class GuardianSettings {
  const GuardianSettings({
    this.cameraAngle = CameraAngle.side,
    this.showSkeleton = false,
    this.submersionSeconds = SUBMERSION_SECONDS,
    this.stationaryRule = true,
    this.stationarySeconds = STILLNESS_SECONDS,
    this.motionRadiusFactor = MOVEMENT_TOLERANCE,
    this.drowningConfidence = DROWNING_CONF,
    this.swimmingConfidence = PERSON_CONF,
    this.hybridPersonNet = true,
    this.sustainedDrowningAlarm = true,
    this.sustainedDrowningSeconds = 3,
    this.trackingConfidence = 0.28,
    this.focusOnZone = true,
    this.fullSafetyNet = false,
    this.gpuDelegate = false,
    this.highResCamera = false,
    this.stationaryAlarm = true,
    this.waterMinRatio = WATER_SCENE_MIN_RATIO,
    this.geminiVerifier = ENABLE_GEMINI_VERIFIER,
  });

  /// Least confidence of the current detection for the stationary timer to
  /// run, besides the class threshold.
  static const double stationaryMinConfidence = 0.45;

  /// In Balanced mode the person safety net runs on every this-many frames.
  static const int balancedPersonEvery = 2;

  static const double minConfidence = 0.10;
  static const double maxConfidence = 0.80;

  static const double minSubmersion = 3;
  static const double maxSubmersion = 15;
  static const double minStationary = 4;
  static const double maxStationary = 20;
  static const double minMotionRadius = 0.2;
  static const double maxMotionRadius = 1.5;
  static const double minSustained = 1;
  static const double maxSustained = 10;
  static const double minTracking = 0.10;
  static const double maxTracking = 0.50;
  static const double maxWaterRatio = 0.60;

  /// Selects the detector model.
  final CameraAngle cameraAngle;

  /// Whether the pose model runs to draw skeletons. Costs frame rate.
  final bool showSkeleton;

  /// How long a swimmer may be missing from the pool interior (Rule 3).
  final double submersionSeconds;

  /// Whether lack of progress (immobility) also warns and alarms.
  final bool stationaryRule;

  /// Time without horizontal progress that raises the alarm.
  final double stationarySeconds;

  /// Whether the stationary rule raises a Level 2 alarm when its timer runs
  /// out; off, it only ever warns (from half time on).
  final bool stationaryAlarm;

  /// Movement smaller than this many box sizes is not progress.
  final double motionRadiusFactor;

  /// Smallest confidence for a `drowning` box to be drawn and tracked.
  final double drowningConfidence;

  /// The same for `swimming` and `person` boxes.
  final double swimmingConfidence;

  /// Share of the pool zone that must look like water before any alarm rule
  /// applies. Zero switches the water checks off.
  final double waterMinRatio;

  bool get waterGate => waterMinRatio > 0;

  /// Whether Gemini checks a picture of every alert before the alarm sounds.
  final bool geminiVerifier;

  /// Whether people found only by the person model are followed too. The model
  /// runs either way: it verifies that a track is human.
  final bool hybridPersonNet;

  /// Whether a Rule 1 warning that lasts raises a Level 2 alarm.
  final bool sustainedDrowningAlarm;

  /// How long the Rule 1 warning must last, without a break, to do so.
  final double sustainedDrowningSeconds;

  /// Detection floor for drawing and tracking: a detection this confident may
  /// start a track and is boxed, so that small or half-hidden swimmers in a
  /// crowd are followed. Alerts still need the class thresholds ([isStrong]):
  /// only those detections arm a track.
  final double trackingConfidence;

  /// Whether the detector runs on the pool zone's bounding box (+10%) instead
  /// of the whole frame, while a zone applies. More pixels per swimmer.
  final bool focusOnZone;

  /// Performance mode. Off (Balanced, the default): the person safety net runs
  /// on every [balancedPersonEvery]-th frame. On (Full): on every frame.
  final bool fullSafetyNet;

  /// Runs the drowning detector on the GPU delegate, falling back to XNNPACK
  /// and then the CPU. Off by default: GPU drivers vary between phones.
  final bool gpuDelegate;

  /// Streams the camera at 720p instead of 480p: sharper for small swimmers
  /// with [focusOnZone], but more work per frame on a phone.
  final bool highResCamera;

  /// How often the person safety net runs: 1 is every frame.
  int get personNetEvery => fullSafetyNet ? 1 : balancedPersonEvery;

  /// Whether [d] may start a track and be drawn: it reaches the tracking floor
  /// or its class threshold, whichever is lower. `out_of_water` is never
  /// tracked and keeps its own threshold.
  bool isTrackable(Detection d) =>
      isStrong(d) ||
      (d.state != SwimmerState.outOfWater &&
          d.confidence >= trackingConfidence);

  /// Whether [d] reaches the threshold of its class.
  bool isStrong(Detection d) =>
      d.confidence >=
      switch (d.state) {
        SwimmerState.drowning => drowningConfidence,
        SwimmerState.swimming => swimmingConfidence,
        SwimmerState.outOfWater => kDisplayConfidence,
      };

  GuardianSettings copyWith({
    CameraAngle? cameraAngle,
    bool? showSkeleton,
    double? submersionSeconds,
    bool? stationaryRule,
    double? stationarySeconds,
    double? motionRadiusFactor,
    double? drowningConfidence,
    double? swimmingConfidence,
    bool? hybridPersonNet,
    bool? sustainedDrowningAlarm,
    double? sustainedDrowningSeconds,
    double? trackingConfidence,
    bool? focusOnZone,
    bool? fullSafetyNet,
    bool? gpuDelegate,
    bool? highResCamera,
    bool? stationaryAlarm,
    double? waterMinRatio,
    bool? geminiVerifier,
  }) => GuardianSettings(
    cameraAngle: cameraAngle ?? this.cameraAngle,
    showSkeleton: showSkeleton ?? this.showSkeleton,
    submersionSeconds: submersionSeconds ?? this.submersionSeconds,
    stationaryRule: stationaryRule ?? this.stationaryRule,
    stationarySeconds: stationarySeconds ?? this.stationarySeconds,
    motionRadiusFactor: motionRadiusFactor ?? this.motionRadiusFactor,
    drowningConfidence: drowningConfidence ?? this.drowningConfidence,
    swimmingConfidence: swimmingConfidence ?? this.swimmingConfidence,
    hybridPersonNet: hybridPersonNet ?? this.hybridPersonNet,
    sustainedDrowningAlarm:
        sustainedDrowningAlarm ?? this.sustainedDrowningAlarm,
    sustainedDrowningSeconds:
        sustainedDrowningSeconds ?? this.sustainedDrowningSeconds,
    trackingConfidence: trackingConfidence ?? this.trackingConfidence,
    focusOnZone: focusOnZone ?? this.focusOnZone,
    fullSafetyNet: fullSafetyNet ?? this.fullSafetyNet,
    gpuDelegate: gpuDelegate ?? this.gpuDelegate,
    highResCamera: highResCamera ?? this.highResCamera,
    stationaryAlarm: stationaryAlarm ?? this.stationaryAlarm,
    waterMinRatio: waterMinRatio ?? this.waterMinRatio,
    geminiVerifier: geminiVerifier ?? this.geminiVerifier,
  );

  @override
  bool operator ==(Object other) =>
      other is GuardianSettings &&
      other.cameraAngle == cameraAngle &&
      other.showSkeleton == showSkeleton &&
      other.submersionSeconds == submersionSeconds &&
      other.stationaryRule == stationaryRule &&
      other.stationarySeconds == stationarySeconds &&
      other.motionRadiusFactor == motionRadiusFactor &&
      other.drowningConfidence == drowningConfidence &&
      other.swimmingConfidence == swimmingConfidence &&
      other.hybridPersonNet == hybridPersonNet &&
      other.sustainedDrowningAlarm == sustainedDrowningAlarm &&
      other.sustainedDrowningSeconds == sustainedDrowningSeconds &&
      other.trackingConfidence == trackingConfidence &&
      other.focusOnZone == focusOnZone &&
      other.fullSafetyNet == fullSafetyNet &&
      other.gpuDelegate == gpuDelegate &&
      other.highResCamera == highResCamera &&
      other.stationaryAlarm == stationaryAlarm &&
      other.waterMinRatio == waterMinRatio &&
      other.geminiVerifier == geminiVerifier;

  @override
  int get hashCode => Object.hash(
    cameraAngle,
    showSkeleton,
    submersionSeconds,
    stationaryRule,
    stationarySeconds,
    motionRadiusFactor,
    drowningConfidence,
    swimmingConfidence,
    hybridPersonNet,
    sustainedDrowningAlarm,
    sustainedDrowningSeconds,
    trackingConfidence,
    focusOnZone,
    fullSafetyNet,
    gpuDelegate,
    highResCamera,
    stationaryAlarm,
    waterMinRatio,
    geminiVerifier,
  );
}
