import 'package:flutter/services.dart';

/// Lets monitoring screens follow the phone's physical orientation, even with
/// the system rotation lock on (see MainActivity.kt). The camera plugin rotates
/// frames by the screen's orientation, so a pool filmed in landscape under a
/// locked portrait screen would reach the models sideways.
class ScreenOrientation {
  ScreenOrientation._();

  static const _channel = MethodChannel('ai_beach_guardian/orientation');

  /// Screens that currently want to follow the sensor.
  static final Set<Object> _holders = {};
  static bool? _applied;

  /// Whether the screen follows the sensor now.
  static bool get followsSensor => _holders.isNotEmpty;

  /// [holder] wants (or no longer wants) the screen to follow the sensor; it
  /// does while any holder wants it.
  static void follow(Object holder, bool wanted) {
    if (wanted) {
      _holders.add(holder);
    } else {
      _holders.remove(holder);
    }
    final follow = _holders.isNotEmpty;
    if (_applied == follow) return;
    _applied = follow;
    // Not available off Android (or in tests): the system default applies.
    _channel
        .invokeMethod<void>('followSensor', follow)
        .catchError((Object _) {});
  }
}
