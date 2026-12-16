import 'dart:ui' show Offset;

import 'package:shared_preferences/shared_preferences.dart';

import '../config/detection_config.dart';
import '../state/display_settings.dart';
import 'detector_models.dart';
import 'guardian_settings.dart';
import 'pool_zone.dart';

/// Keeps the settings and the pool zone across app restarts.
class SettingsStore {
  static const _angle = 'cameraAngle';
  static const _skeleton = 'showSkeleton';
  // `V2`: values saved under the old keys would override the new defaults.
  static const _submersion = 'submersionSecondsV2';
  static const _stationaryRule = 'stationaryRuleV2';
  static const _stationary = 'stationarySecondsV2';
  static const _stationaryAlarm = 'stationaryAlarm';
  static const _motionRadius = 'motionRadiusFactor';
  static const _drowningConfidence = 'drowningConfidence';
  static const _swimmingConfidence = 'swimmingConfidence';
  static const _personNet = 'hybridPersonNet';
  static const _sustainedAlarm = 'sustainedDrowningAlarm';
  static const _sustainedSeconds = 'sustainedDrowningSeconds';
  static const _trackingConfidence = 'trackingConfidenceV2';
  static const _focusOnZone = 'focusOnZone';
  static const _fullSafetyNet = 'fullSafetyNet';
  static const _gpuDelegate = 'gpuDelegate';
  static const _highResCamera = 'highResCamera';
  static const _waterMinRatio = 'waterMinRatio';
  static const _geminiVerifier = 'geminiVerifier';
  static const _signature = 'configSignature';
  static const _showSightings = 'showSightings';
  static const _debugHud = 'showDebugHud';
  static const _haptics = 'haptics';
  static const _frameFit = 'frameFit';
  static const _showOutsideZone = 'showOutsideZone';
  static const _zonePoints = 'zonePoints';
  static const _zoneEnabled = 'zoneEnabled';
  static const _zoneLandscape = 'zoneLandscape';

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  Future<GuardianSettings> loadSettings() async {
    const defaults = GuardianSettings();
    final savedAngle = await _prefs.getString(_angle);
    final angle = CameraAngle.values.firstWhere(
      (a) => a.name == savedAngle,
      orElse: () => defaults.cameraAngle,
    );
    // Saved under other defaults: an edited detection_config.dart wins.
    if (await _prefs.getString(_signature) != CONFIG_SIGNATURE) {
      return defaults.copyWith(cameraAngle: angle);
    }
    return GuardianSettings(
      cameraAngle: angle,
      showSkeleton: await _prefs.getBool(_skeleton) ?? defaults.showSkeleton,
      submersionSeconds:
          (await _prefs.getDouble(_submersion) ?? defaults.submersionSeconds)
              .clamp(
                GuardianSettings.minSubmersion,
                GuardianSettings.maxSubmersion,
              ),
      stationaryRule:
          await _prefs.getBool(_stationaryRule) ?? defaults.stationaryRule,
      stationarySeconds:
          (await _prefs.getDouble(_stationary) ?? defaults.stationarySeconds)
              .clamp(
                GuardianSettings.minStationary,
                GuardianSettings.maxStationary,
              ),
      motionRadiusFactor:
          (await _prefs.getDouble(_motionRadius) ?? defaults.motionRadiusFactor)
              .clamp(
                GuardianSettings.minMotionRadius,
                GuardianSettings.maxMotionRadius,
              ),
      drowningConfidence:
          (await _prefs.getDouble(_drowningConfidence) ??
                  defaults.drowningConfidence)
              .clamp(
                GuardianSettings.minConfidence,
                GuardianSettings.maxConfidence,
              ),
      swimmingConfidence:
          (await _prefs.getDouble(_swimmingConfidence) ??
                  defaults.swimmingConfidence)
              .clamp(
                GuardianSettings.minConfidence,
                GuardianSettings.maxConfidence,
              ),
      hybridPersonNet:
          await _prefs.getBool(_personNet) ?? defaults.hybridPersonNet,
      sustainedDrowningAlarm:
          await _prefs.getBool(_sustainedAlarm) ??
          defaults.sustainedDrowningAlarm,
      sustainedDrowningSeconds:
          (await _prefs.getDouble(_sustainedSeconds) ??
                  defaults.sustainedDrowningSeconds)
              .clamp(
                GuardianSettings.minSustained,
                GuardianSettings.maxSustained,
              ),
      trackingConfidence:
          (await _prefs.getDouble(_trackingConfidence) ??
                  defaults.trackingConfidence)
              .clamp(
                GuardianSettings.minTracking,
                GuardianSettings.maxTracking,
              ),
      focusOnZone: await _prefs.getBool(_focusOnZone) ?? defaults.focusOnZone,
      fullSafetyNet:
          await _prefs.getBool(_fullSafetyNet) ?? defaults.fullSafetyNet,
      gpuDelegate: await _prefs.getBool(_gpuDelegate) ?? defaults.gpuDelegate,
      highResCamera:
          await _prefs.getBool(_highResCamera) ?? defaults.highResCamera,
      stationaryAlarm:
          await _prefs.getBool(_stationaryAlarm) ?? defaults.stationaryAlarm,
      waterMinRatio:
          (await _prefs.getDouble(_waterMinRatio) ?? defaults.waterMinRatio)
              .clamp(0, GuardianSettings.maxWaterRatio),
      geminiVerifier:
          await _prefs.getBool(_geminiVerifier) ?? defaults.geminiVerifier,
    );
  }

  /// The alarm sound is left out on purpose: muting lasts only until the app
  /// is closed, so that it never starts silent.
  Future<DisplaySettings> loadDisplay() async {
    const defaults = DisplaySettings();
    return DisplaySettings(
      showSightings:
          await _prefs.getBool(_showSightings) ?? defaults.showSightings,
      showDebugHud: await _prefs.getBool(_debugHud) ?? defaults.showDebugHud,
      haptics: await _prefs.getBool(_haptics) ?? defaults.haptics,
      frameFit: await _prefs.getBool(_frameFit) ?? defaults.frameFit,
      showOutsideZone:
          await _prefs.getBool(_showOutsideZone) ?? defaults.showOutsideZone,
    );
  }

  Future<void> saveDisplay(DisplaySettings display) async {
    await _prefs.setBool(_showSightings, display.showSightings);
    await _prefs.setBool(_debugHud, display.showDebugHud);
    await _prefs.setBool(_haptics, display.haptics);
    await _prefs.setBool(_frameFit, display.frameFit);
    await _prefs.setBool(_showOutsideZone, display.showOutsideZone);
  }

  Future<void> saveSettings(GuardianSettings settings) async {
    await _prefs.setString(_angle, settings.cameraAngle.name);
    await _prefs.setBool(_skeleton, settings.showSkeleton);
    await _prefs.setDouble(_submersion, settings.submersionSeconds);
    await _prefs.setBool(_stationaryRule, settings.stationaryRule);
    await _prefs.setDouble(_stationary, settings.stationarySeconds);
    await _prefs.setDouble(_motionRadius, settings.motionRadiusFactor);
    await _prefs.setDouble(_drowningConfidence, settings.drowningConfidence);
    await _prefs.setDouble(_swimmingConfidence, settings.swimmingConfidence);
    await _prefs.setBool(_personNet, settings.hybridPersonNet);
    await _prefs.setBool(_sustainedAlarm, settings.sustainedDrowningAlarm);
    await _prefs.setDouble(
      _sustainedSeconds,
      settings.sustainedDrowningSeconds,
    );
    await _prefs.setDouble(_trackingConfidence, settings.trackingConfidence);
    await _prefs.setBool(_focusOnZone, settings.focusOnZone);
    await _prefs.setBool(_fullSafetyNet, settings.fullSafetyNet);
    await _prefs.setBool(_gpuDelegate, settings.gpuDelegate);
    await _prefs.setBool(_highResCamera, settings.highResCamera);
    await _prefs.setBool(_stationaryAlarm, settings.stationaryAlarm);
    await _prefs.setDouble(_waterMinRatio, settings.waterMinRatio);
    await _prefs.setBool(_geminiVerifier, settings.geminiVerifier);
    await _prefs.setString(_signature, CONFIG_SIGNATURE);
  }

  Future<PoolZone> loadZone() async {
    final values = [
      for (final text in await _prefs.getStringList(_zonePoints) ?? <String>[])
        double.tryParse(text),
    ];
    return PoolZone(
      points: [
        for (var i = 0; i + 1 < values.length; i += 2)
          if (values[i] != null && values[i + 1] != null)
            Offset(values[i]!, values[i + 1]!),
      ],
      enabled: await _prefs.getBool(_zoneEnabled) ?? false,
      landscape: await _prefs.getBool(_zoneLandscape) ?? false,
    );
  }

  Future<void> saveZone(PoolZone zone) async {
    await _prefs.setStringList(_zonePoints, [
      for (final p in zone.points) ...['${p.dx}', '${p.dy}'],
    ]);
    await _prefs.setBool(_zoneEnabled, zone.enabled);
    await _prefs.setBool(_zoneLandscape, zone.landscape);
  }
}
