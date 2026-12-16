import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_prefs.dart';

enum NetState {
  lowered('Lowered'),
  raised('Raised'),
  stopped('Emergency stopped');

  const NetState(this.label);

  final String label;
}

/// State of the rescue net screen.
///
/// SIMULATION ONLY: nothing is sent to any hardware. Stage 3 replaces the
/// bodies of the commands with real ESP32 calls.
class RescueNetController extends ChangeNotifier {
  RescueNetController({TextPrefs? prefs}) : _prefs = prefs ?? DeviceTextPrefs();

  static const _ipKey = 'esp32Ip';
  static const _autoTriggerKey = 'netAutoTrigger';

  /// Time a person has to cancel before the net is raised after an alarm.
  static const int countdownSeconds = 10;

  Timer? _timer;
  int? _countdown;

  /// Seconds left before the (simulated) raise, or null while not counting.
  int? get countdown => _countdown;

  final TextPrefs _prefs;
  String _ip = '';
  bool _auto = false;
  bool _autoTrigger = false;
  NetState _state = NetState.lowered;

  String get ip => _ip;
  bool get auto => _auto;

  /// Whether a new live Level 2 alarm starts the (simulated) raise countdown.
  /// Off by default: the net moves only when a person asks for it.
  bool get autoTrigger => _autoTrigger;

  set autoTrigger(bool value) {
    if (value == _autoTrigger) return;
    _autoTrigger = value;
    if (!value) cancelCountdown();
    notifyListeners();
    writeQuietly(_prefs, _autoTriggerKey, '$value');
  }

  NetState get state => _state;

  set ip(String value) {
    if (value == _ip) return;
    _ip = value;
    notifyListeners();
    writeQuietly(_prefs, _ipKey, value);
  }

  set auto(bool value) {
    if (value == _auto) return;
    _auto = value;
    notifyListeners();
  }

  /// Raise and Lower are for manual mode. [override] is the Emergency Action,
  /// which may raise in either mode. An emergency stop blocks both until reset.
  bool canMove({bool override = false}) =>
      _state != NetState.stopped && (override || !_auto);

  void raise({bool override = false}) {
    if (!canMove(override: override)) return;
    cancelCountdown();
    _set(NetState.raised);
  }

  void lower() {
    if (!canMove()) return;
    cancelCountdown();
    _set(NetState.lowered);
  }

  void emergencyStop() {
    cancelCountdown();
    _set(NetState.stopped);
  }

  /// Call on a new Level 2 alarm. Raises the net in either mode unless
  /// cancelled first. A running countdown is not restarted, and nothing starts
  /// while the net is already raised or stopped.
  void startCountdown() {
    if (_timer != null || _state != NetState.lowered) return;
    _countdown = countdownSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = _countdown! - 1;
      if (left > 0) {
        _countdown = left;
        notifyListeners();
      } else {
        raise(override: true);
      }
    });
    notifyListeners();
  }

  void cancelCountdown() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    _countdown = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Leaves the emergency stop. The net is taken to be lowered.
  void resetStop() {
    if (_state == NetState.stopped) _set(NetState.lowered);
  }

  Future<void> load() async {
    try {
      final trigger = await _prefs.read(_autoTriggerKey);
      if (trigger != null) _autoTrigger = trigger == 'true';
      final saved = await _prefs.read(_ipKey);
      if (saved != null && _ip.isEmpty) _ip = saved;
      notifyListeners();
    } catch (error) {
      debugPrint('Could not load the ESP32 address: $error');
    }
  }

  void _set(NetState next) {
    if (next == _state) return;
    _state = next;
    notifyListeners();
  }
}
