import 'package:flutter/foundation.dart';

import '../models/input_source.dart';
import 'app_prefs.dart';

/// The selected input source and the saved stream URLs.
///
/// The selection is not saved: every start begins on the phone camera, so the
/// app never comes up watching a source it cannot decode.
class SourceController extends ChangeNotifier {
  SourceController({TextPrefs? prefs}) : _prefs = prefs ?? DeviceTextPrefs();

  final TextPrefs _prefs;
  InputSource _active = InputSource.phoneCamera;
  final Map<InputSource, String> _urls = {};

  InputSource get active => _active;

  String urlOf(InputSource source) => _urls[source] ?? '';

  /// [InputSource.testVideo] is a screen of its own and cannot be selected.
  void select(InputSource source) {
    assert(source != InputSource.testVideo);
    if (source == _active) return;
    _active = source;
    notifyListeners();
  }

  void setUrl(InputSource source, String url) {
    if (url == urlOf(source)) return;
    _urls[source] = url;
    notifyListeners();
    writeQuietly(_prefs, _key(source), url);
  }

  Future<void> load() async {
    for (final source in InputSource.values) {
      if (source.urlSchemes.isEmpty) continue;
      try {
        final url = await _prefs.read(_key(source));
        // Anything typed meanwhile wins.
        if (url != null) _urls.putIfAbsent(source, () => url);
      } catch (error) {
        debugPrint('Could not load a stream URL: $error');
      }
    }
    notifyListeners();
  }

  static String _key(InputSource source) => 'streamUrl.${source.name}';
}
