import 'package:flutter/foundation.dart';

/// Who had the last word on a candidate alarm.
enum VerifiedBy {
  ai('AI Verified'),
  local('Local Mode');

  const VerifiedBy(this.label);
  final String label;
}

/// The outcome of the second-stage check of a candidate alarm.
@immutable
class Verification {
  /// The local decision stands: the check is off, or failed for [reason].
  const Verification.local([this.reason = ''])
    : by = VerifiedBy.local,
      isPoolScene = true,
      isHumanInWater = true,
      isInDanger = true,
      confidence = null;

  const Verification.ai({
    required this.isPoolScene,
    required this.isHumanInWater,
    required this.isInDanger,
    required this.confidence,
    required this.reason,
  }) : by = VerifiedBy.ai;

  /// Reads the model's answer. Throws a [FormatException] unless it has
  /// exactly the requested fields.
  factory Verification.fromJson(Object? json) {
    if (json case {
      'is_water_or_pool_scene': final bool pool,
      'is_human_in_water': final bool human,
      'is_drowning_or_distress': final bool danger,
      'confidence': final num confidence,
      'reason': final String reason,
    }) {
      return Verification.ai(
        isPoolScene: pool,
        isHumanInWater: human,
        isInDanger: danger,
        confidence: confidence.toDouble(),
        reason: reason.trim(),
      );
    }
    throw FormatException('Unexpected answer: $json');
  }

  final VerifiedBy by;
  final bool isPoolScene;
  final bool isHumanInWater;
  final bool isInDanger;
  final double? confidence;
  final String reason;

  /// Whether the alarm is suppressed.
  bool get dismisses => !(isPoolScene && isHumanInWater && isInDanger);
}
