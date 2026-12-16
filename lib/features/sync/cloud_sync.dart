import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/incident.dart';
import '../../services/guardian_monitor.dart' show AlarmReason;
import '../../services/verification.dart';
import '../../state/incident_log.dart';
import '../auth/cloud_backend.dart';
import '../auth/session_controller.dart';

/// How a sync test went: the time it took, or the Firebase error code.
typedef SyncTest = ({Duration? took, String? failure});

/// Copies incidents to `drowning_alerts` and the monitor's state to
/// `system_status/live` while someone is signed in. The pictures stay on the
/// phone. The log works the same without any of this.
class CloudSync extends ChangeNotifier {
  CloudSync({
    required this.backend,
    required this.session,
    required this.log,
    this.statusInterval = const Duration(seconds: 3),
    this.testTimeout = const Duration(seconds: 15),
  }) {
    session.addListener(_onSession);
    log.addListener(_push);
    _onSession();
  }

  final CloudBackend backend;
  final SessionController session;
  final IncidentLog log;
  final Duration statusInterval;
  final Duration testTimeout;

  String? _uid;
  List<Incident> _remote = const [];
  StreamSubscription<List<Map<String, Object?>>>? _watch;

  /// Versions on their way, so that a change of the log does not send them
  /// twice.
  final Set<String> _sending = {};

  Map<String, Object?>? _lastStatus;
  Map<String, Object?>? _nextStatus;
  Timer? _statusTimer;

  /// The phone's incidents and those of the same account from other phones,
  /// newest first.
  List<Incident> get incidents {
    final local = {for (final e in log.entries) e.id};
    return [
      ...log.entries.where(_isMine),
      for (final e in _remote)
        if (!local.contains(e.id)) e,
    ]..sort((a, b) => b.time.compareTo(a.time));
  }

  /// Others who use this phone keep their history to themselves.
  bool _isMine(Incident incident) =>
      incident.ownerUid == null || incident.ownerUid == _uid;

  void _onSession() {
    final uid = session.uid;
    if (uid != _uid) {
      _uid = uid;
      log.ownerUid = uid;
      unawaited(_watch?.cancel());
      _watch = null;
      _remote = const [];
      _sending.clear();
      _lastStatus = null;
      if (uid != null) {
        _watch = backend
            .watchAlerts(uid)
            .listen(
              _receive,
              onError: (Object error) => debugPrint('Alert sync: $error'),
            );
      }
      notifyListeners();
    }
    _push();
    _sendStatus();
  }

  void _receive(List<Map<String, Object?>> documents) {
    final found = <Incident>[];
    for (final data in documents) {
      try {
        found.add(Incident.fromJson(data).copyWith(synced: true));
      } catch (error) {
        debugPrint('Skipped an unreadable cloud alert: $error');
      }
    }
    _remote = found;
    notifyListeners();
  }

  /// Sends what the cloud does not have yet.
  void _push() {
    final uid = _uid;
    if (uid == null) return;
    for (final incident in log.entries) {
      if (incident.ownerUid != uid || incident.synced) continue;
      final version = '${incident.id}/${incident.status.name}';
      if (!_sending.add(version)) continue;
      unawaited(
        backend
            .saveAlert(incident.id, alertDocument(incident, uid))
            .then((_) => log.markSynced(incident))
            .catchError((Object error) {
              debugPrint('Could not sync an alert: $error');
            })
            .whenComplete(() => _sending.remove(version)),
      );
    }
  }

  /// Deletes the log on the phone and, when signed in, in the cloud.
  Future<void> clearHistory() async {
    await log.clear(where: _isMine);
    final uid = _uid;
    if (uid == null) return;
    _remote = const [];
    notifyListeners();
    unawaited(
      backend.deleteAlerts(uid).catchError((Object error) {
        debugPrint('Could not clear the cloud history: $error');
      }),
    );
  }

  /// The monitor's state changed. Only the latest one is sent, and only while
  /// connected, so that nothing piles up offline.
  void publishStatus(Map<String, Object?> status) {
    if (mapEquals(status, _nextStatus ?? _lastStatus)) return;
    _nextStatus = status;
    _sendStatus();
  }

  void _sendStatus() {
    final next = _nextStatus;
    final uid = _uid;
    if (next == null ||
        uid == null ||
        session.cloud != CloudState.synced ||
        _statusTimer != null) {
      return;
    }
    _nextStatus = null;
    _lastStatus = next;
    unawaited(
      backend.saveStatus({...next, 'uid': uid}).catchError((Object error) {
        debugPrint('Could not publish the status: $error');
      }),
    );
    _statusTimer = Timer(statusInterval, () {
      _statusTimer = null;
      _sendStatus();
    });
  }

  /// The "Test Firebase Sync" button. Never throws.
  Future<SyncTest> test() async {
    if (!session.cloudAvailable) return (took: null, failure: 'unavailable');
    final clock = Stopwatch()..start();
    try {
      await backend.testRoundTrip(_uid).timeout(testTimeout);
      return (
        took: Duration(milliseconds: math.max(1, clock.elapsedMilliseconds)),
        failure: null,
      );
    } on TimeoutException {
      return (took: null, failure: 'timeout');
    } on CloudFailure catch (error) {
      return (took: null, failure: error.code);
    } catch (error) {
      return (took: null, failure: '$error');
    }
  }

  @override
  void dispose() {
    session.removeListener(_onSession);
    log.removeListener(_push);
    unawaited(_watch?.cancel());
    _statusTimer?.cancel();
    super.dispose();
  }
}

/// What is stored in `drowning_alerts`: the incident as in the log, plus fields
/// that read well in the Firebase console.
Map<String, Object?> alertDocument(Incident incident, String uid) => {
  ...incident.toJson()
    ..remove('thumbnail')
    ..remove('synced')
    ..remove('ownerUid'),
  'uid': uid,
  'timestamp': incident.time.toUtc(),
  'trigger': switch (incident.reason) {
    AlarmReason.drowning => 'primary_model',
    AlarmReason.stationary => 'stillness_fallback',
    AlarmReason.submerged => 'submersion',
  },
  'geminiVerified': incident.verifiedBy == VerifiedBy.ai,
};
