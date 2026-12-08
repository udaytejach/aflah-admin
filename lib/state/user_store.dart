import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/user_repository.dart';
import '../models/app_user.dart';
import 'auth_store.dart';

/// Live list of customer and business-owner accounts. Listens only while an
/// admin is signed in, since the database refuses everyone else.
class UserStore extends ChangeNotifier {
  UserStore(this.repo, this._auth) {
    _auth.addListener(_syncWithAuth);
    _syncWithAuth();
  }

  final UserRepository repo;
  final AuthStore _auth;
  StreamSubscription<List<AppUser>>? _sub;

  List<AppUser> _users = [];
  bool _loading = false;
  String? _error;

  bool get loading => _loading;
  String? get error => _error;

  /// Customers and business owners, newest first. Admin accounts are hidden.
  List<AppUser> get users =>
      _users.where((u) => u.role != UserRole.admin).toList()..sort(
        (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );

  int count(UserRole role) => users.where((u) => u.role == role).length;

  void _syncWithAuth() {
    if (_auth.isSignedIn && _sub == null) {
      _loading = true;
      _error = null;
      _sub = repo.watchAll().listen(
        (list) {
          _users = list;
          _loading = false;
          _error = null;
          notifyListeners();
        },
        onError: (Object e) {
          _loading = false;
          _error = 'Could not load accounts. Check your connection.';
          notifyListeners();
        },
      );
    } else if (!_auth.isSignedIn && _sub != null) {
      _sub!.cancel();
      _sub = null;
      _users = [];
      notifyListeners();
    }
  }

  /// Throws [UserRepoFailure] with a message to show.
  Future<AppUser> createBusinessOwner(NewBusinessOwner o) =>
      repo.createBusinessOwner(o);

  /// Returns an error message, or null on success.
  Future<String?> setActive(AppUser u, bool active) async {
    try {
      await repo.setActive(u.uid, active);
      return null;
    } on UserRepoFailure catch (f) {
      return f.message;
    }
  }

  /// Returns an error message, or null once the email is sent.
  Future<String?> sendPasswordReset(AppUser u) async {
    try {
      await repo.sendPasswordReset(u.email);
      return null;
    } on UserRepoFailure catch (f) {
      return f.message;
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    _sub?.cancel();
    super.dispose();
  }
}
