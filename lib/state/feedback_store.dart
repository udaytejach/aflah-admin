import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/feedback_repository.dart';
import '../models/feedback.dart';
import 'auth_store.dart';

/// Reviews waiting for moderation and back-in-stock requests. Listens only
/// while an admin is signed in, since the database refuses everyone else.
class FeedbackStore extends ChangeNotifier {
  FeedbackStore(this.repo, this._auth) {
    _auth.addListener(_syncWithAuth);
    _syncWithAuth();
  }

  final FeedbackRepository repo;
  final AuthStore _auth;
  final _subs = <StreamSubscription<Object?>>[];

  List<AdminReview> _reviews = [];
  List<StockAlert> _alerts = [];
  bool _reviewsLoaded = false;
  bool _alertsLoaded = false;
  String? _reviewsError;
  String? _alertsError;

  List<AdminReview> get reviews => List.unmodifiable(_reviews);
  List<StockAlert> get alerts => List.unmodifiable(_alerts);
  bool get reviewsLoaded => _reviewsLoaded;
  bool get alertsLoaded => _alertsLoaded;
  String? get reviewsError => _reviewsError;
  String? get alertsError => _alertsError;

  int get pendingReviews =>
      _reviews.where((r) => r.status == ReviewStatus.pending).length;
  int get waitingAlerts =>
      _alerts.where((a) => a.status == AlertStatus.waiting).length;

  static String _loadError(Object e) {
    debugPrint('FeedbackStore: $e');
    return '$e'.contains('permission-denied')
        ? 'This account may not read this, or the latest Firestore rules '
              'are not deployed.'
        : 'Could not load ($e).';
  }

  void _syncWithAuth() {
    if (_auth.isSignedIn && _subs.isEmpty) {
      _subs
        ..add(
          repo.watchReviews().listen(
            (list) {
              _reviews = list;
              _reviewsLoaded = true;
              _reviewsError = null;
              notifyListeners();
            },
            onError: (Object e) {
              _reviewsLoaded = true;
              _reviewsError = _loadError(e);
              notifyListeners();
            },
          ),
        )
        ..add(
          repo.watchStockAlerts().listen(
            (list) {
              _alerts = list;
              _alertsLoaded = true;
              _alertsError = null;
              notifyListeners();
            },
            onError: (Object e) {
              _alertsLoaded = true;
              _alertsError = _loadError(e);
              notifyListeners();
            },
          ),
        );
    } else if (!_auth.isSignedIn && _subs.isNotEmpty) {
      for (final s in _subs) {
        s.cancel();
      }
      _subs.clear();
      _reviews = [];
      _alerts = [];
      _reviewsLoaded = _alertsLoaded = false;
      notifyListeners();
    }
  }

  /// Returns an error message, or null once saved.
  Future<String?> moderate(AdminReview r, ReviewStatus? status) async {
    try {
      await repo.moderate(r, status);
      return null;
    } catch (e) {
      debugPrint('FeedbackStore: could not moderate ${r.key}: $e');
      return 'Could not update the review ($e).';
    }
  }

  /// Returns an error message, or null once saved.
  Future<String?> setAlertStatus(
    Iterable<String> ids,
    AlertStatus status,
  ) async {
    try {
      await repo.setAlertStatus(ids, status);
      return null;
    } catch (e) {
      debugPrint('FeedbackStore: could not update alerts: $e');
      return 'Could not update the requests ($e).';
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
