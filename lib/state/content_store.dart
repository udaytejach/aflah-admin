import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/content_repository.dart';
import '../models/content.dart';
import 'auth_store.dart';

/// Promotions and warehouses; live while an admin is signed in.
class ContentStore extends ChangeNotifier {
  ContentStore(this.repo, this._auth) {
    _auth.addListener(_sync);
    _sync();
  }

  final ContentRepository repo;
  final AuthStore _auth;
  final _subs = <StreamSubscription<Object?>>[];

  List<Promotion> _promotions = [];
  List<Warehouse> _warehouses = [];
  String? _error;

  /// In slider order.
  List<Promotion> get promotions => List.unmodifiable(_promotions);

  /// By name.
  List<Warehouse> get warehouses => List.unmodifiable(_warehouses);
  String? get error => _error;

  Warehouse? warehouseById(String id) =>
      _warehouses.where((w) => w.id == id).firstOrNull;

  /// The warehouse's name, or "No warehouse" for an empty id.
  String warehouseName(String id) => id.isEmpty
      ? 'No warehouse'
      : warehouseById(id)?.name ?? 'Removed warehouse';

  void _sync() {
    if (_auth.isSignedIn && _subs.isEmpty) {
      void failed(Object e) {
        debugPrint('ContentStore: $e');
        _error = '$e'.contains('permission-denied')
            ? 'The latest Firestore rules are not deployed yet.'
            : 'Could not load. Check your connection.';
        notifyListeners();
      }

      _subs.add(
        repo.watchPromotions().listen((l) {
          _promotions = l
            ..sort((a, b) {
              final c = a.sortOrder.compareTo(b.sortOrder);
              return c != 0 ? c : a.id.compareTo(b.id);
            });
          notifyListeners();
        }, onError: failed),
      );
      _subs.add(
        repo.watchWarehouses().listen((l) {
          _warehouses = l
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
          notifyListeners();
        }, onError: failed),
      );
    } else if (!_auth.isSignedIn && _subs.isNotEmpty) {
      for (final s in _subs) {
        s.cancel();
      }
      _subs.clear();
      _promotions = [];
      _warehouses = [];
      notifyListeners();
    }
  }

  Future<String?> _run(Future<void> Function() f) async {
    try {
      await f();
      return null;
    } catch (e) {
      debugPrint('ContentStore: $e');
      return 'Could not save. Check your connection, or that the latest '
          'Firestore rules are deployed.';
    }
  }

  Promotion newPromotion() => Promotion(
    id: repo.newId('promotions'),
    imageUrl: '',
    sortOrder: _promotions.isEmpty ? 0 : _promotions.last.sortOrder + 1,
  );

  Future<String?> savePromotion(Promotion p) =>
      _run(() => repo.savePromotion(p));
  Future<String?> deletePromotion(Promotion p) =>
      _run(() => repo.deletePromotion(p.id));

  /// Moves [p] one place up (-1) or down (+1) in the slider.
  Future<void> movePromotion(Promotion p, int by) async {
    final list = [..._promotions];
    final i = list.indexOf(p);
    final j = i + by;
    if (i < 0 || j < 0 || j >= list.length) return;
    list.insert(j, list.removeAt(i));
    for (final (n, x) in list.indexed) {
      if (x.sortOrder != n) {
        x.sortOrder = n;
        await _run(() => repo.savePromotion(x));
      }
    }
  }

  Warehouse newWarehouse() => Warehouse(id: repo.newId('warehouses'), name: '');

  Future<String?> saveWarehouse(Warehouse w) =>
      _run(() => repo.saveWarehouse(w));
  Future<String?> deleteWarehouse(Warehouse w) =>
      _run(() => repo.deleteWarehouse(w.id));

  @override
  void dispose() {
    _auth.removeListener(_sync);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
