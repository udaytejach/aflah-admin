import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// A signed-in admin, independent of the auth provider.
class AuthUser {
  const AuthUser({required this.email, this.displayName});
  final String email;
  final String? displayName;
}

/// Thrown by an [AuthBackend] with a message fit to show on screen.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
}

/// Where sign-in actually happens. Firebase in the app, in-memory in tests.
abstract class AuthBackend {
  AuthUser? get currentUser;
  Stream<AuthUser?> userChanges();
  Future<void> signIn(String email, String password);
  Future<void> signOut();
}

/// Firebase login, limited to accounts that carry the `admin: true` custom
/// claim. Customers and business owners share this Firebase project, so a
/// valid password alone is not enough. The claim is set only with the
/// Admin SDK (tool/admin_claims), never from an app, and the Firestore and
/// Storage rules check the same claim.
class FirebaseAuthBackend implements AuthBackend {
  FirebaseAuthBackend([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  static const notAdmin = 'This account does not have admin access.';

  /// Signs out a restored session that isn't an admin. Call once at
  /// startup, before building the [AuthStore].
  Future<void> dropNonAdminSession() async {
    final u = _auth.currentUser;
    if (u != null && await _adminProblem(u) != null) await _auth.signOut();
  }

  /// Why [u] may not use the admin panel, or null if they may. The token is
  /// refreshed, so a claim granted or revoked since the last sign-in counts.
  Future<String?> _adminProblem(User u) async {
    try {
      final token = await u.getIdTokenResult(true);
      return isAdminClaims(token.claims) ? null : notAdmin;
    } on FirebaseAuthException catch (e) {
      return e.code == 'user-disabled'
          ? 'This account has been disabled.'
          : notAdmin;
    }
  }

  /// True only for the exact claim `admin: true`.
  static bool isAdminClaims(Map<String, dynamic>? claims) =>
      claims?['admin'] == true;

  static AuthUser? _map(User? u) => u == null
      ? null
      : AuthUser(email: u.email ?? '', displayName: u.displayName);

  @override
  AuthUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AuthUser?> userChanges() => _auth.authStateChanges().map(_map);

  @override
  Future<void> signIn(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final problem = await _adminProblem(cred.user!);
      if (problem != null) {
        await _auth.signOut();
        throw AuthFailure(problem);
      }
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e.code));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  static String _message(String code) => switch (code) {
    'invalid-email' => 'That email address is not valid.',
    'user-disabled' => 'This account has been disabled.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' ||
    'INVALID_LOGIN_CREDENTIALS' => 'Incorrect email or password.',
    'too-many-requests' =>
      'Too many attempts. Please wait a moment and try again.',
    'network-request-failed' => 'No connection. Check your internet.',
    'operation-not-allowed' || 'configuration-not-found' =>
      'Email sign-in is not enabled for this Firebase project.',
    _ => 'Sign-in failed ($code).',
  };
}

/// Accepts only the placeholder login. Used by tests.
class MemoryAuthBackend implements AuthBackend {
  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> userChanges() => _changes.stream;

  @override
  Future<void> signIn(String email, String password) async {
    if (email != AuthStore.placeholderEmail ||
        password != AuthStore.placeholderPassword) {
      throw const AuthFailure('Incorrect email or password.');
    }
    _changes.add(_user = AuthUser(email: email));
  }

  @override
  Future<void> signOut() async => _changes.add(_user = null);
}

/// Admin session state for the UI and router.
class AuthStore extends ChangeNotifier {
  /// The only login the in-memory test backend accepts. Never shown in the
  /// app: the login screen starts empty.
  static const placeholderEmail = 'admin@aflah.qa';
  static const placeholderPassword = 'aflah2026';

  AuthStore(this._backend) : _user = _backend.currentUser {
    _sub = _backend.userChanges().listen((u) {
      // signIn() settles the user itself once the admin check is done.
      if (_busy) return;
      _user = u;
      notifyListeners();
    });
  }

  final AuthBackend _backend;
  late final StreamSubscription<AuthUser?> _sub;
  AuthUser? _user;
  bool _busy = false;

  bool get isSignedIn => _user != null;
  bool get busy => _busy;
  String get email => _user?.email ?? '';
  String get name {
    final n = _user?.displayName?.trim();
    return (n == null || n.isEmpty) ? 'Store Admin' : n;
  }

  /// Returns an error message, or null on success.
  Future<String?> signIn(String email, String password) async {
    final e = email.trim().toLowerCase();
    if (e.isEmpty || password.isEmpty) return 'Enter your email and password.';
    _busy = true;
    notifyListeners();
    try {
      await _backend.signIn(e, password);
      // Don't wait for the change stream: the router checks this right away.
      _user = _backend.currentUser;
      return null;
    } on AuthFailure catch (f) {
      _user = _backend.currentUser;
      return f.message;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() => _backend.signOut();

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
