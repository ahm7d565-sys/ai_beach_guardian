import 'package:flutter/foundation.dart';

/// How the app presents what the monitor concludes: overlays, sound and
/// haptics. None of these change the detection or the alarm rules.
@immutable
class DisplaySettings {
  const DisplaySettings({
    this.showSightings = true,
    this.showDebugHud = false,
    this.alarmSound = true,
    this.haptics = true,
    this.frameFit = true,
    this.showOutsideZone = false,
  });

  /// Draw thin boxes for detections that are not (yet) tracked people.
  final bool showSightings;

  /// Also draw (gray) the boxes of people outside the pool zone, such as
  /// bystanders on the deck. Off by default.
  final bool showOutsideZone;

  /// Show the compact FPS / latency / model pill.
  final bool showDebugHud;

  /// Play the alarm sound on a Level 2 alarm. The manual siren and the visual
  /// alarm are not affected.
  final bool alarmSound;

  /// Vibrate on new alarms and confirmations.
  final bool haptics;

  /// Line the overlay up with the camera preview when the image stream and
  /// the preview have different aspect ratios.
  final bool frameFit;

  DisplaySettings copyWith({
    bool? showSightings,
    bool? showDebugHud,
    bool? alarmSound,
    bool? haptics,
    bool? frameFit,
    bool? showOutsideZone,
  }) => DisplaySettings(
    showSightings: showSightings ?? this.showSightings,
    showDebugHud: showDebugHud ?? this.showDebugHud,
    alarmSound: alarmSound ?? this.alarmSound,
    haptics: haptics ?? this.haptics,
    frameFit: frameFit ?? this.frameFit,
    showOutsideZone: showOutsideZone ?? this.showOutsideZone,
  );

  @override
  bool operator ==(Object other) =>
      other is DisplaySettings &&
      other.showSightings == showSightings &&
      other.showDebugHud == showDebugHud &&
      other.alarmSound == alarmSound &&
      other.haptics == haptics &&
      other.frameFit == frameFit &&
      other.showOutsideZone == showOutsideZone;

  @override
  int get hashCode => Object.hash(
    showSightings,
    showDebugHud,
    alarmSound,
    haptics,
    frameFit,
    showOutsideZone,
  );
}
