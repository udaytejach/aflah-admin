import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/purchase_repository.dart';
import '../models/purchase.dart';
import 'auth_store.dart';

/// Purchases from suppliers. Listens only while an admin is signed in,
/// since the database refuses everyone else.
class PurchaseStore extends ChangeNotifier {
  PurchaseStore(this.repo, this._auth) {
    _auth.addListener(_syncWithAuth);
    _syncWithAuth();
  }

  final PurchaseRepository repo;
  final AuthStore _auth;
  StreamSubscription<List<Purchase>>? _sub;

  List<Purchase> _items = [];
  bool _loaded = false;
  String? _error;

  /// Newest purchase date first.
  List<Purchase> get purchases => List.unmodifiable(_items);
  bool get loaded => _loaded;
  String? get error => _error;

  /// Headers offered as one-tap choices: the usual ones, then any the admin
  /// has used before, most used first. Keeps spellings consistent, so the
  /// profit & loss breakdown groups them together.
  static const defaultHeaders = ['Logistics', 'Customs & duties', 'Packaging'];

  List<String> get knownHeaders {
    final count = <String, int>{};
    final spelling = <String, String>{};
    for (final p in _items) {
      for (final l in p.lines) {
        final k = l.label.trim().toLowerCase();
        if (k.isEmpty) continue;
        count[k] = (count[k] ?? 0) + 1;
        spelling.putIfAbsent(k, () => l.label.trim());
      }
    }
    final used = count.keys.toList()
      ..sort((a, b) => count[b]!.compareTo(count[a]!));
    final out = <String>[];
    final seen = <String>{};
    for (final h in [
      ...defaultHeaders,
      for (final k in used) spelling[k]!,
      goodsHeader, // for goods not in the catalog
    ]) {
      if (seen.add(h.toLowerCase())) out.add(h);
    }
    return out;
  }

  void _syncWithAuth() {
    if (_auth.isSignedIn && _sub == null) {
      _sub = repo.watchAll().listen(
        (list) {
          _items = list;
          _loaded = true;
          _error = null;
          notifyListeners();
        },
        onError: (Object e) {
          debugPrint('PurchaseStore: $e');
          _loaded = true;
          _error = '$e'.contains('permission-denied')
              ? 'This account may not read purchases, or the latest '
                    'Firestore rules are not deployed.'
              : 'Could not load purchases. Check your connection.';
          notifyListeners();
        },
      );
    } else if (!_auth.isSignedIn && _sub != null) {
      _sub!.cancel();
      _sub = null;
      _items = [];
      _loaded = false;
      notifyListeners();
    }
  }

  /// Saves the purchase and adds its items to stock. Returns a message for
  /// the admin, or throws one.
  Future<String> submit(NewPurchase p) async {
    if (!p.totalMatches) {
      throw 'The total does not match the products and costs.';
    }
    try {
      final (saved, change) = await repo.create(p);
      return '${saved.id} saved · ${_stockNote(change, 'added to')}';
    } catch (e) {
      debugPrint('PurchaseStore.submit: $e');
      throw 'Could not save the purchase. Check your connection and try '
          'again.';
    }
  }

  /// Deletes the purchase and takes its items back out of stock. Returns
  /// a message for the admin, and whether it worked.
  Future<(String, bool)> delete(Purchase p) async {
    try {
      final change = await repo.delete(p);
      return ('${p.id} deleted · ${_stockNote(change, 'removed from')}', true);
    } catch (e) {
      debugPrint('PurchaseStore.delete: $e');
      return ('Could not delete ${p.id}. Check your connection.', false);
    }
  }

  static String _stockNote(StockChange c, String verb) {
    final head = c.units == 0
        ? 'stock unchanged'
        : '${c.units} ${c.units == 1 ? 'unit' : 'units'} $verb stock';
    return c.skipped.isEmpty
        ? head
        : '$head. Not found in products: ${c.skipped.join(', ')}';
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    _sub?.cancel();
    super.dispose();
  }
}
