import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/foundation.dart';

import '../state/app_prefs.dart';

/// Theme, language and emergency number. Saved on every change, and applied at
/// once by the `MaterialApp`, which listens to this.
class AppPreferences extends ChangeNotifier {
  AppPreferences({TextPrefs? prefs, Locale? deviceLocale})
    : _prefs = prefs ?? DeviceTextPrefs(),
      _locale = _supported(
        (deviceLocale ?? PlatformDispatcher.instance.locale).languageCode,
      );

  static const _themeKey = 'ui.themeMode';
  static const _localeKey = 'ui.language';
  static const _numberKey = 'ui.emergencyNumber';

  /// Reaches emergency services from mobile phones in most countries.
  static const String defaultEmergencyNumber = '112';

  final TextPrefs _prefs;
  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale;
  String _emergencyNumber = defaultEmergencyNumber;

  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;

  /// Offered by the emergency screens; a person still has to press call.
  String get emergencyNumber => _emergencyNumber;

  set themeMode(ThemeMode value) {
    if (value == _themeMode) return;
    _themeMode = value;
    notifyListeners();
    writeQuietly(_prefs, _themeKey, value.name);
  }

  set locale(Locale value) {
    final next = _supported(value.languageCode);
    if (next == _locale) return;
    _locale = next;
    notifyListeners();
    writeQuietly(_prefs, _localeKey, next.languageCode);
  }

  void toggleLanguage() =>
      locale = Locale(_locale.languageCode == 'ar' ? 'en' : 'ar');

  set emergencyNumber(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
    final next = digits.isEmpty ? defaultEmergencyNumber : digits;
    if (next == _emergencyNumber) return;
    _emergencyNumber = next;
    notifyListeners();
    writeQuietly(_prefs, _numberKey, next);
  }

  /// The device's language and theme apply until something was chosen.
  Future<void> load() async {
    try {
      final theme = await _prefs.read(_themeKey);
      final language = await _prefs.read(_localeKey);
      final number = await _prefs.read(_numberKey);
      _themeMode = ThemeMode.values.asNameMap()[theme] ?? _themeMode;
      if (language != null) _locale = _supported(language);
      if (number != null && number.isNotEmpty) _emergencyNumber = number;
      notifyListeners();
    } catch (error) {
      debugPrint('Could not load the app preferences: $error');
    }
  }

  static Locale _supported(String language) =>
      Locale(language == 'ar' ? 'ar' : 'en');
}
