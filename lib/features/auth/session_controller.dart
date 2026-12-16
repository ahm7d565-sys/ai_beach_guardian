import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../state/app_prefs.dart';
import 'cloud_backend.dart';
import 'user_profile.dart';

enum SessionStatus {
  /// Finding out who is signed in.
  loading,
  signedOut,

  /// Signed in, but the profile step has not been done.
  needsProfile,

  /// Using the app without an account; everything stays on the phone.
  guest,
  signedIn,
}

/// What the sync dot shows.
enum CloudState {
  /// Firebase could not start on this phone.
  unavailable,

  /// A guest: nothing is synced, by design.
  guest,
  connecting,
  synced,
  offline,

  /// The server refuses this account (Firestore rules).
  denied,
}

/// Who is using the app, their profile, and whether the cloud is reachable.
/// Nothing here can keep the app from opening: every wait has a limit, and a
/// guest needs no network at all.
class SessionController extends ChangeNotifier {
  SessionController({
    required this._backend,
    TextPrefs? prefs,
    this.patience = const Duration(seconds: 8),
    this.authTimeout = const Duration(seconds: 20),
  }) : _prefs = prefs ?? DeviceTextPrefs();

  static const _guestKey = 'session.guest';
  static String _profileKey(String? uid) => 'session.profile.${uid ?? 'guest'}';

  final CloudBackend _backend;
  final TextPrefs _prefs;

  /// How long to wait for the server before carrying on without it.
  final Duration patience;
  final Duration authTimeout;

  SessionStatus _status = SessionStatus.loading;
  CloudState _cloud = CloudState.connecting;
  CloudUser? _user;
  UserProfile _profile = const UserProfile();
  bool _available = false;
  StreamSubscription<CloudDocument>? _watch;
  Timer? _connectTimer;
  bool _disposed = false;

  SessionStatus get status => _status;
  CloudState get cloud => _cloud;

  /// Null for a guest.
  String? get uid => _user?.uid;
  bool get isGuest => _status == SessionStatus.guest;
  UserProfile get profile => _profile;

  /// Whether accounts can be used at all.
  bool get cloudAvailable => _available;

  Future<void> load() async {
    try {
      await _backend.init().timeout(patience);
      _available = true;
    } catch (error) {
      debugPrint('Firebase is not available: $error');
    }
    final user = _available ? _backend.currentUser : null;
    if (user != null) {
      await _enter(user);
      return;
    }
    if (await _read(_guestKey) == 'true') {
      await continueAsGuest();
      return;
    }
    _set(SessionStatus.signedOut);
  }

  Future<void> continueAsGuest() async {
    _stopWatching();
    _user = null;
    _profile = await _cachedProfile(null) ?? const UserProfile();
    _cloud = _available ? CloudState.guest : CloudState.unavailable;
    unawaited(writeQuietly(_prefs, _guestKey, 'true'));
    _set(SessionStatus.guest);
  }

  /// Throws a [CloudFailure].
  Future<void> signIn(String email, String password) async =>
      _enter(await _account(() => _backend.signIn(email.trim(), password)));

  /// Throws a [CloudFailure]. The profile step follows.
  Future<void> signUp(String email, String password) async =>
      _enter(await _account(() => _backend.signUp(email.trim(), password)));

  /// Throws a [CloudFailure].
  Future<void> sendPasswordReset(String email) =>
      _account(() => _backend.sendPasswordReset(email.trim()));

  Future<void> signOut() async {
    _stopWatching();
    unawaited(writeQuietly(_prefs, _guestKey, 'false'));
    if (_user != null) {
      try {
        await _backend.signOut().timeout(patience);
      } catch (error) {
        debugPrint('Could not sign out: $error');
      }
    }
    _user = null;
    _profile = const UserProfile();
    _cloud = CloudState.connecting;
    _set(SessionStatus.signedOut);
  }

  /// Kept on the phone at once; the cloud gets it when it can.
  Future<void> saveProfile(UserProfile next) async {
    final user = _user;
    _profile = user == null ? next : next.copyWith(email: user.email);
    await _cacheProfile();
    if (user != null) {
      _send(() => _backend.saveProfile(user.uid, _profile.toJson()));
      _set(
        _profile.isComplete
            ? SessionStatus.signedIn
            : SessionStatus.needsProfile,
      );
    } else {
      _notify();
    }
  }

  /// Runs an account request with a time limit.
  Future<T> _account<T>(Future<T> Function() request) async {
    if (!_available) {
      // It may have been a hiccup at the start.
      try {
        await _backend.init().timeout(patience);
        _available = true;
      } catch (_) {
        throw const CloudFailure('unavailable');
      }
    }
    return request().timeout(
      authTimeout,
      onTimeout: () => throw const CloudFailure('timeout'),
    );
  }

  Future<void> _enter(CloudUser user) async {
    unawaited(writeQuietly(_prefs, _guestKey, 'false'));
    _user = user;
    _cloud = CloudState.connecting;
    final cached = await _cachedProfile(user.uid);
    _profile = (cached ?? const UserProfile()).copyWith(email: user.email);
    final first = _startWatching(user);
    if (!_profile.isComplete) {
      // On a new phone the profile comes from the server.
      await first.timeout(patience, onTimeout: () {});
      if (_user != user) return;
    }
    _set(
      _profile.isComplete ? SessionStatus.signedIn : SessionStatus.needsProfile,
    );
  }

  /// Completes with the first answer of the server.
  Future<void> _startWatching(CloudUser user) {
    _stopWatching();
    final first = Completer<void>();
    void answered() {
      if (!first.isCompleted) first.complete();
    }

    _connectTimer = Timer(patience, () {
      if (_cloud == CloudState.connecting) _setCloud(CloudState.offline);
    });
    _watch = _backend
        .watchProfile(user.uid)
        .listen(
          (document) {
            final data = document.data;
            if (data != null) {
              final received = UserProfile.fromJson(data)
                  .copyWith(email: user.email);
              if (received.isComplete && received != _profile) {
                _profile = received;
                unawaited(_cacheProfile());
                // It arrived late, while the profile step was already open.
                if (_status == SessionStatus.needsProfile) {
                  _status = SessionStatus.signedIn;
                }
                _notify();
              }
            }
            if (document.fromServer) {
              _connectTimer?.cancel();
              _setCloud(CloudState.synced);
              answered();
            } else if (_cloud == CloudState.synced) {
              _setCloud(CloudState.offline);
            }
          },
          onError: (Object error) {
            debugPrint('Profile sync stopped: $error');
            _setCloud(
              error is CloudFailure && error.code == 'permission-denied'
                  ? CloudState.denied
                  : CloudState.offline,
            );
            answered();
          },
        );
    return first.future;
  }

  void _stopWatching() {
    _connectTimer?.cancel();
    unawaited(_watch?.cancel());
    _watch = null;
  }

  void _send(Future<void> Function() write) => unawaited(
    write().catchError((Object error) {
      debugPrint('Cloud write failed: $error');
    }),
  );

  Future<void> _cacheProfile() =>
      writeQuietly(_prefs, _profileKey(uid), jsonEncode(_profile.toJson()));

  Future<UserProfile?> _cachedProfile(String? uid) async {
    final text = await _read(_profileKey(uid));
    if (text == null) return null;
    try {
      return UserProfile.fromJson(
        (jsonDecode(text) as Map).cast<String, Object?>(),
      );
    } catch (error) {
      debugPrint('Saved profile is unreadable: $error');
      return null;
    }
  }

  Future<String?> _read(String key) async {
    try {
      return await _prefs.read(key);
    } catch (error) {
      debugPrint('Could not read $key: $error');
      return null;
    }
  }

  void _set(SessionStatus status) {
    _status = status;
    _notify();
  }

  void _setCloud(CloudState state) {
    if (state == _cloud) return;
    _cloud = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopWatching();
    super.dispose();
  }
}
