/// The signed-in account.
typedef CloudUser = ({String uid, String email});

/// A Firestore document as last seen. [data] is null when it does not exist.
/// [fromServer] is false for the phone's own copy, which means offline (or not
/// connected yet).
typedef CloudDocument = ({Map<String, Object?>? data, bool fromServer});

/// Something Firebase refused or could not do. [code] is Firebase's own, e.g.
/// `invalid-credential` or `permission-denied`.
class CloudFailure implements Exception {
  const CloudFailure(this.code, [this.message = '']);

  final String code;
  final String message;

  @override
  String toString() => 'CloudFailure($code) $message';
}

/// Everything the app uses Firebase for, behind an interface so that the app
/// runs (and is tested) without it. Every call may throw a [CloudFailure].
abstract interface class CloudBackend {
  Future<void> init();

  /// Remembered across restarts, also offline.
  CloudUser? get currentUser;

  Future<CloudUser> signIn(String email, String password);
  Future<CloudUser> signUp(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// `users/{uid}`, kept up to date.
  Stream<CloudDocument> watchProfile(String uid);

  // Firestore keeps writes made offline and sends them later, so the futures of
  // these may stay open for a long time. Never wait for them in the interface.
  Future<void> saveProfile(String uid, Map<String, Object?> data);
  Future<void> saveAlert(String id, Map<String, Object?> data);
  Future<void> saveStatus(Map<String, Object?> data);

  /// The account's `drowning_alerts`.
  Stream<List<Map<String, Object?>>> watchAlerts(String uid);
  Future<void> deleteAlerts(String uid);

  /// Writes to and reads back from the server itself.
  Future<void> testRoundTrip(String? uid);
}
