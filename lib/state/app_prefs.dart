import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small saved texts, behind an interface so tests need no platform plugin.
abstract interface class TextPrefs {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class DeviceTextPrefs implements TextPrefs {
  late final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);
}

class MemoryTextPrefs implements TextPrefs {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Saving a convenience value must never crash the app.
Future<void> writeQuietly(TextPrefs prefs, String key, String value) async {
  try {
    await prefs.write(key, value);
  } catch (error) {
    debugPrint('Could not save $key: $error');
  }
}
