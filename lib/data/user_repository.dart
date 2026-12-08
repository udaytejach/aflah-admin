import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/app_user.dart';

/// Thrown with a message fit to show on screen.
class UserRepoFailure implements Exception {
  const UserRepoFailure(this.message);
  final String message;
}

/// Customer and business-owner accounts. Customers sign up on the store
/// website; business owners are created here by an admin.
abstract class UserRepository {
  Stream<List<AppUser>> watchAll();
  Future<AppUser> createBusinessOwner(NewBusinessOwner owner);
  Future<void> setActive(String uid, bool active);

  /// Emails [email] a link to choose a new password. Passwords themselves
  /// are never readable, by anyone.
  Future<void> sendPasswordReset(String email);
}

AppUser userFromMap(String uid, Map<String, dynamic> d) => AppUser(
  uid: uid,
  role: UserRole.parse(d['role']),
  name: (d['name'] as String?) ?? '',
  email: (d['email'] as String?) ?? '',
  phone: (d['phone'] as String?) ?? '',
  businessName: (d['businessName'] as String?) ?? '',
  active: (d['active'] as bool?) ?? true,
  createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
);

class FirestoreUserRepository implements UserRepository {
  FirestoreUserRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  @override
  Stream<List<AppUser>> watchAll() => _users.snapshots().map(
    (s) => s.docs.map((d) => userFromMap(d.id, d.data())).toList(),
  );

  /// Creates the login on a second Firebase app, so the admin's own session
  /// is not replaced by the new account. The profile is then written as the
  /// admin, which the security rules require for the business role.
  @override
  Future<AppUser> createBusinessOwner(NewBusinessOwner o) async {
    final app = Firebase.apps.any((a) => a.name == 'account-creator')
        ? Firebase.app('account-creator')
        : await Firebase.initializeApp(
            name: 'account-creator',
            options: Firebase.app().options,
          );
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.setPersistence(Persistence.NONE);

    final String uid;
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: o.email,
        password: o.password,
      );
      uid = cred.user!.uid;
      await cred.user!.updateDisplayName(o.name);
    } on FirebaseAuthException catch (e) {
      throw UserRepoFailure(switch (e.code) {
        'email-already-in-use' => 'An account with this email already exists.',
        'invalid-email' => 'That email address is not valid.',
        'weak-password' => 'The password must be at least 6 characters.',
        'network-request-failed' => 'No connection. Check your internet.',
        _ => 'Could not create the login (${e.code}).',
      });
    } finally {
      await auth.signOut();
    }

    try {
      await _users.doc(uid).set({
        'role': UserRole.business.name,
        'name': o.name,
        'email': o.email,
        'phone': o.phone,
        'businessName': o.businessName,
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': FirebaseAuth.instance.currentUser?.uid,
      });
    } on FirebaseException catch (e) {
      throw UserRepoFailure(
        'The login was created but saving the profile failed (${e.code}). '
        'Contact support before trying again with the same email.',
      );
    }

    return AppUser(
      uid: uid,
      role: UserRole.business,
      name: o.name,
      email: o.email,
      phone: o.phone,
      businessName: o.businessName,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<void> setActive(String uid, bool active) async {
    try {
      await _users.doc(uid).update({'active': active});
    } on FirebaseException catch (e) {
      throw UserRepoFailure('Could not update the account (${e.code}).');
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw UserRepoFailure(switch (e.code) {
        'user-not-found' => 'No login exists for $email.',
        'invalid-email' => 'That email address is not valid.',
        'network-request-failed' => 'No connection. Check your internet.',
        _ => 'Could not send the reset email (${e.code}).',
      });
    }
  }
}

/// In-memory accounts, for tests.
class MemoryUserRepository implements UserRepository {
  MemoryUserRepository([List<AppUser> seed = const []]) : _users = [...seed];
  final List<AppUser> _users;
  late final _changes = StreamController<List<AppUser>>.broadcast(
    onListen: _emit,
  );

  void _emit() => _changes.add(List.unmodifiable(_users));

  @override
  Stream<List<AppUser>> watchAll() => _changes.stream;

  @override
  Future<AppUser> createBusinessOwner(NewBusinessOwner o) async {
    if (_users.any((u) => u.email == o.email)) {
      throw const UserRepoFailure('An account with this email already exists.');
    }
    final u = AppUser(
      uid: 'u${_users.length + 1}',
      role: UserRole.business,
      name: o.name,
      email: o.email,
      phone: o.phone,
      businessName: o.businessName,
      createdAt: DateTime.now(),
    );
    _users.add(u);
    _emit();
    return u;
  }

  @override
  Future<void> setActive(String uid, bool active) async {
    final i = _users.indexWhere((u) => u.uid == uid);
    if (i >= 0) _users[i] = _users[i].copyWith(active: active);
    _emit();
  }

  final resetEmailsSent = <String>[];

  @override
  Future<void> sendPasswordReset(String email) async =>
      resetEmailsSent.add(email);
}
