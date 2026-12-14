import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/purchase.dart';
import 'stock.dart';

/// What a purchase did to stock: units moved, and items whose product or
/// size could no longer be found.
class StockChange {
  const StockChange(this.units, this.skipped);
  final int units;
  final List<String> skipped;
}

/// The admin's purchases from suppliers. Admin only.
abstract class PurchaseRepository {
  /// Newest purchase date first.
  Stream<List<Purchase>> watchAll();

  /// Numbers the purchase (PUR_000001, ...), saves it and adds its items to
  /// product stock, all at once.
  Future<(Purchase, StockChange)> create(NewPurchase p);

  /// Deletes the purchase and takes its items back out of stock.
  Future<StockChange> delete(Purchase p);
}

class FirestorePurchaseRepository implements PurchaseRepository {
  FirestorePurchaseRepository([FirebaseFirestore? db, FirebaseAuth? auth])
    : _db = db ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  @override
  Stream<List<Purchase>> watchAll() => _db
      .collection('purchases')
      .snapshots()
      .map(
        (s) => sortPurchases([
          for (final d in s.docs) Purchase.fromMap(d.id, d.data()),
        ]),
      );

  /// Reads the items' products and queues their stock changes. Call before
  /// any write in [tx], as transactions require. [purchaseId] names the
  /// batches the items go into (+1), or are taken back out of first (-1).
  Future<void Function()> _stock(
    Transaction tx,
    List<PurchaseItem> items,
    int sign,
    String purchaseId,
    void Function(int units, List<String> skipped) report,
  ) async {
    final byProduct = <String, List<PurchaseItem>>{};
    final skipped = <String>[];
    for (final i in items) {
      if (i.productId.isEmpty) {
        skipped.add(i.name);
      } else {
        (byProduct[i.productId] ??= []).add(i);
      }
    }
    final snaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    for (final id in byProduct.keys) {
      snaps[id] = await tx.get(_db.doc('products/$id'));
    }
    final now = DateTime.now();
    return () {
      var units = 0;
      for (final MapEntry(key: id, value: snap) in snaps.entries) {
        final bought = byProduct[id]!;
        final lines = [for (final i in bought) i.toStockLine()];
        if (!snap.exists) {
          skipped.addAll(lines.map((l) => l.name));
          continue;
        }
        final r = adjustVariants(
          (snap.data()!['variants'] as List?) ?? const [],
          lines,
          sign,
          batches: [for (final i in bought) i.batch(purchaseId, now)],
          preferSource: purchaseId,
          now: now,
        );
        skipped.addAll(r.unmatched.map((l) => '${l.name} (${l.variant})'));
        units += lines
            .where((l) => !r.unmatched.contains(l))
            .fold(0, (s, l) => s + l.quantity);
        tx.update(snap.reference, {
          'variants': r.variants,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      report(units, skipped);
    };
  }

  @override
  Future<(Purchase, StockChange)> create(NewPurchase p) async {
    final counterRef = _db.doc('counters/PUR');
    final by = _auth.currentUser?.email ?? '';
    // Kept outside the transaction: on the web its return value passes
    // through JavaScript, which can't carry Dart values. Reset on each try.
    var id = '';
    var change = const StockChange(0, []);
    await _db.runTransaction<void>((tx) async {
      final counter = await tx.get(counterRef);
      final seq = ((counter.data()?['last'] as num?) ?? 0).toInt() + 1;
      id = purchaseNumber(seq);
      final applyStock = await _stock(
        tx,
        p.items,
        1,
        id,
        (u, s) => change = StockChange(u, s),
      );
      tx.set(_db.doc('purchases/$id'), {
        'seq': seq,
        'supplier': p.supplier,
        'reference': p.reference,
        if (p.deliveryNote.isNotEmpty) 'deliveryNote': p.deliveryNote,
        'date': Timestamp.fromDate(p.date),
        'items': [for (final i in p.items) i.toMap()],
        'lines': [for (final l in p.lines) l.toMap()],
        'total': p.total,
        'notes': p.notes,
        'verified': true,
        'createdBy': by,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(counterRef, {'last': seq});
      applyStock();
    });
    return (
      Purchase.fromNew(id, p, createdBy: by, createdAt: DateTime.now()),
      change,
    );
  }

  @override
  Future<StockChange> delete(Purchase p) async {
    var change = const StockChange(0, []);
    await _db.runTransaction<void>((tx) async {
      final ref = _db.doc('purchases/${p.id}');
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      // The stored items decide, in case the list on screen is stale.
      final stored = Purchase.fromMap(snap.id, snap.data()!);
      final applyStock = await _stock(
        tx,
        stored.items,
        -1,
        stored.id,
        (u, s) => change = StockChange(u, s),
      );
      applyStock();
      tx.delete(ref);
    });
    return change;
  }
}

List<Purchase> sortPurchases(List<Purchase> list) => list
  ..sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.id.compareTo(a.id);
  });

/// In memory, for tests. [onStock] receives each stock change
/// (+1 on submit, -1 on delete).
class MemoryPurchaseRepository implements PurchaseRepository {
  MemoryPurchaseRepository({List<Purchase> initial = const [], this.onStock})
    : _items = [...initial];
  final List<Purchase> _items;
  final void Function(List<PurchaseItem> items, int sign)? onStock;
  final _changes = StreamController<void>.broadcast();
  var _last = 0;

  List<Purchase> get items => List.unmodifiable(_items);

  @override
  Stream<List<Purchase>> watchAll() async* {
    yield sortPurchases([..._items]);
    await for (final _ in _changes.stream) {
      yield sortPurchases([..._items]);
    }
  }

  StockChange _move(List<PurchaseItem> items, int sign) {
    onStock?.call(items, sign);
    return StockChange(items.fold(0, (s, i) => s + i.quantity), const []);
  }

  @override
  Future<(Purchase, StockChange)> create(NewPurchase p) async {
    final created = Purchase.fromNew(
      purchaseNumber(++_last),
      p,
      createdBy: 'admin@aflah.qa',
      createdAt: DateTime.now(),
    );
    _items.add(created);
    _changes.add(null);
    return (created, _move(p.items, 1));
  }

  @override
  Future<StockChange> delete(Purchase p) async {
    _items.removeWhere((x) => x.id == p.id);
    _changes.add(null);
    return _move(p.items, -1);
  }
}
