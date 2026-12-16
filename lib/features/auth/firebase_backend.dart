import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';
import 'cloud_backend.dart';

/// Collections: `users/{uid}`, `drowning_alerts/{incidentId}` and the document
/// `system_status/live`. See `firestore.rules` for who may touch them.
class FirebaseBackend implements CloudBackend {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _store => FirebaseFirestore.instance;

  DocumentReference<Map<String, Object?>> get _status =>
      _store.collection('system_status').doc('live');

  Query<Map<String, Object?>> _alertsOf(String uid) =>
      _store.collection('drowning_alerts').where('uid', isEqualTo: uid);

  @override
  Future<void> init() => _guard(
    () =>
        Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
  );

  @override
  CloudUser? get currentUser => _userOf(_auth.currentUser);

  @override
  Future<CloudUser> signIn(String email, String password) => _guard(() async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return _userOf(result.user)!;
  });

  @override
  Future<CloudUser> signUp(String email, String password) => _guard(() async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    return _userOf(result.user)!;
  });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  @override
  Stream<CloudDocument> watchProfile(String uid) => _store
      .collection('users')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      .map<CloudDocument>(
        (s) => (data: s.data(), fromServer: !s.metadata.isFromCache),
      )
      .handleError((Object error) => throw _failure(error));

  @override
  Future<void> saveProfile(String uid, Map<String, Object?> data) => _guard(
    () => _store.collection('users').doc(uid).set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> saveAlert(String id, Map<String, Object?> data) => _guard(
    () => _store.collection('drowning_alerts').doc(id).set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> saveStatus(Map<String, Object?> data) => _guard(
    () => _status.set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  // No orderBy: together with the filter it would need an index made by hand.
  @override
  Stream<List<Map<String, Object?>>> watchAlerts(String uid) =>
      _alertsOf(uid)
          .limit(200)
          .snapshots()
          .map((s) => [for (final d in s.docs) d.data()])
          .handleError((Object error) => throw _failure(error));

  @override
  Future<void> deleteAlerts(String uid) => _guard(() async {
    final found = await _alertsOf(uid).limit(400).get();
    final batch = _store.batch();
    for (final doc in found.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  });

  @override
  Future<void> testRoundTrip(String? uid) => _guard(() async {
    await _status.set({
      'lastSyncTest': FieldValue.serverTimestamp(),
      'lastSyncTestBy': uid ?? 'guest',
    }, SetOptions(merge: true));
    await _status.get(const GetOptions(source: Source.server));
  });

  static CloudUser? _userOf(User? user) =>
      user == null ? null : (uid: user.uid, email: user.email ?? '');

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw _failure(error);
    }
  }

  static CloudFailure _failure(Object error) => switch (error) {
    CloudFailure() => error,
    FirebaseException(:final code, :final message) => CloudFailure(
      code,
      message ?? '',
    ),
    _ => CloudFailure('unknown', '$error'),
  };
}
