import 'package:flutter/widgets.dart';

import '../features/auth/cloud_backend.dart';
import '../features/auth/firebase_backend.dart';
import '../features/auth/session_controller.dart';
import '../features/sync/cloud_sync.dart';
import '../state/app_prefs.dart';
import '../state/incident_log.dart';
import 'app_preferences.dart';

/// What lives as long as the app does. Tests pass their own [backend] and
/// in-memory [prefs].
class AppServices {
  AppServices({CloudBackend? backend, TextPrefs? prefs, IncidentLog? log})
    : this._(
        backend ?? FirebaseBackend(),
        prefs ?? DeviceTextPrefs(),
        log ?? IncidentLog(),
      );

  AppServices._(CloudBackend backend, TextPrefs prefs, this.log)
    : preferences = AppPreferences(prefs: prefs),
      session = SessionController(backend: backend, prefs: prefs) {
    sync = CloudSync(backend: backend, session: session, log: log);
  }

  final AppPreferences preferences;
  final SessionController session;
  final IncidentLog log;
  late final CloudSync sync;

  void dispose() {
    sync.dispose();
    session.dispose();
    preferences.dispose();
    log.dispose();
  }
}

/// Hands the [AppServices] to every screen: `AppScope.of(context)`.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
