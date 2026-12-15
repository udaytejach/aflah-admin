import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../data/repositories.dart';
import 'auth_store.dart';

/// Sends a test email to every address in the list; throws on failure.
typedef TestEmailSender = Future<void> Function();

/// Calls the `sendTestOrderEmail` Cloud Function.
Future<void> cloudTestEmail() =>
    FirebaseFunctions.instanceFor(region: 'asia-south1')
        .httpsCallable('sendTestOrderEmail')
        .call<void>();

/// The email addresses told about each new storefront order. Listens only
/// while an admin is signed in, since the database refuses everyone else.
class NotificationStore extends ChangeNotifier {
  NotificationStore(this.repo, this._auth, {TestEmailSender? sendTest})
    : _sendTest = sendTest ?? cloudTestEmail {
    _auth.addListener(_syncWithAuth);
    _syncWithAuth();
  }

  final SettingsRepository repo;
  final AuthStore _auth;
  final TestEmailSender _sendTest;
  StreamSubscription<List<String>?>? _sub;

  List<String>? _saved;
  bool _loaded = false;
  String? _error;

  /// The saved list, or the default address until one is saved.
  List<String> get emails =>
      List.unmodifiable(_saved ?? [NotificationSettings.defaultEmail]);
  bool get loaded => _loaded;
  String? get error => _error;

  void _syncWithAuth() {
    if (_auth.isSignedIn && _sub == null) {
      _sub = repo.watchOrderEmails().listen(
        (list) {
          _saved = list;
          _loaded = true;
          _error = null;
          notifyListeners();
        },
        onError: (Object e) {
          debugPrint('NotificationStore: $e');
          _loaded = true;
          _error = '$e'.contains('permission-denied')
              ? 'This account may not read this, or the latest Firestore '
                    'rules are not deployed.'
              : 'Could not load the email list.';
          notifyListeners();
        },
      );
    } else if (!_auth.isSignedIn && _sub != null) {
      _sub?.cancel();
      _sub = null;
      _saved = null;
      _loaded = false;
      notifyListeners();
    }
  }

  /// Returns an error message, or null when added.
  Future<String?> add(String email) async {
    final e = email.trim().toLowerCase();
    final bad = NotificationSettings.checkEmail(e);
    if (bad != null) return bad;
    if (emails.contains(e)) return '$e is already on the list';
    if (emails.length >= NotificationSettings.maxEmails) {
      return 'Up to ${NotificationSettings.maxEmails} addresses';
    }
    return _save([...emails, e]);
  }

  /// Returns an error message, or null when removed.
  Future<String?> remove(String email) async {
    if (emails.length <= 1) {
      return 'Keep at least one address, or nobody hears about new orders. '
          'Add the new one first, then remove this one.';
    }
    return _save([...emails]..remove(email));
  }

  Future<String?> _save(List<String> list) async {
    try {
      await repo.saveOrderEmails(list);
      return null;
    } catch (e) {
      debugPrint('NotificationStore: $e');
      return 'Could not save the email list. Check your connection and that '
          'you are signed in as an admin.';
    }
  }

  /// Returns an error message, or null when the test email was sent.
  Future<String?> sendTest() async {
    try {
      await _sendTest();
      return null;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('NotificationStore: ${e.code} ${e.message}');
      return e.code == 'failed-precondition' && e.message != null
          ? e.message
          : 'Could not send the test email (${e.code}).';
    } catch (e) {
      debugPrint('NotificationStore: $e');
      return 'Could not send the test email.';
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    _sub?.cancel();
    super.dispose();
  }
}
