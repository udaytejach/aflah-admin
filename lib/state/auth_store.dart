import 'package:flutter/foundation.dart';

/// Mock admin sign-in. Will be replaced by Firebase Auth.
class AuthStore extends ChangeNotifier {
  static const demoEmail = 'admin@aflah.qa';
  static const demoPassword = 'aflah2026';

  String? _email;
  bool get isSignedIn => _email != null;
  String get email => _email ?? '';
  String get name => 'Store Admin';

  /// Returns an error message, or null on success.
  String? signIn(String email, String password) {
    if (email.trim().toLowerCase() != demoEmail || password != demoPassword) {
      return 'Use the demo login: $demoEmail / $demoPassword';
    }
    _email = demoEmail;
    notifyListeners();
    return null;
  }

  void signOut() {
    _email = null;
    notifyListeners();
  }
}
