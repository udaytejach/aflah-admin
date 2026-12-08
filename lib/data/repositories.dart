import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/category.dart';
import '../models/order.dart';
import '../models/product.dart';
import 'stock.dart';

/// Data access contracts. No screen talks to data sources directly.
/// Everything lives in Firestore: `categories`, `products`, `orders` and
/// `settings/delivery`.
abstract class CatalogRepository {
  Stream<List<Category>> watchCategories();
  Stream<List<Product>> watchProducts();
  Future<void> saveCategory(Category category);
  Future<void> deleteCategory(String id);
  Future<void> saveProduct(Product product);
  Future<void> deleteProduct(String id);
}

class FirestoreCatalogRepository implements CatalogRepository {
  FirestoreCatalogRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _cats =>
      _db.collection('categories');
  CollectionReference<Map<String, dynamic>> get _products =>
      _db.collection('products');

  @override
  Stream<List<Category>> watchCategories() => _cats.snapshots().map(
    (s) => [for (final d in s.docs) Category.fromMap(d.id, d.data())],
  );

  @override
  Stream<List<Product>> watchProducts() => _products.snapshots().map(
    (s) => [for (final d in s.docs) Product.fromMap(d.id, d.data())],
  );

  @override
  Future<void> saveCategory(Category c) =>
      _cats.doc(c.id).set({...c.toMap()..remove('id')});

  @override
  Future<void> deleteCategory(String id) => _cats.doc(id).delete();

  @override
  // Merged, so fields kept elsewhere (review ratings) are not wiped.
  Future<void> saveProduct(Product p) => _products.doc(p.id).set({
    ...p.toMap()..remove('id'),
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  @override
  Future<void> deleteProduct(String id) => _products.doc(id).delete();
}

/// In-memory catalog, for tests.
class MemoryCatalogRepository implements CatalogRepository {
  MemoryCatalogRepository({
    List<Category> categories = const [],
    List<Product> products = const [],
  }) : _categories = [for (final c in categories) c.copy()],
       _products = [for (final p in products) p.copy()];

  final List<Category> _categories;
  final List<Product> _products;

  @override
  Stream<List<Category>> watchCategories() =>
      Stream.value([for (final c in _categories) c.copy()]);
  @override
  Stream<List<Product>> watchProducts() =>
      Stream.value([for (final p in _products) p.copy()]);
  @override
  Future<void> saveCategory(Category c) async {}
  @override
  Future<void> deleteCategory(String id) async {}
  @override
  Future<void> saveProduct(Product p) async {}
  @override
  Future<void> deleteProduct(String id) async {}
}

abstract class OrderRepository {
  /// Every order, newest first. Only an admin may read them all.
  Stream<List<Order>> watchOrders();

  /// Saves the admin's changes: status, payment status, history and note.
  /// Product stock follows the status: a delivered order's quantities are
  /// subtracted once, and added back if it leaves delivered. Returns what
  /// happened to stock, for the admin, or null when stock did not move.
  Future<String?> saveOrder(Order order);
}

class FirestoreOrderRepository implements OrderRepository {
  FirestoreOrderRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Stream<List<Order>> watchOrders() => _db
      .collection('orders')
      .snapshots()
      .map(
        (s) =>
            [for (final d in s.docs) Order.fromMap(d.id, d.data())]
              ..sort((a, b) => b.placedOn.compareTo(a.placedOn)),
      );

  @override
  Future<String?> saveOrder(Order order) async {
    final orderRef = _db.doc('orders/${order.id}');
    final want = order.shouldDeductStock;
    // Kept outside the transaction: on the web its return value passes
    // through JavaScript, which can't carry Dart values. Reset on each try,
    // since Firestore may run the handler more than once.
    var units = 0;
    var skipped = <String>[];
    await _db.runTransaction<void>((tx) async {
      units = 0;
      skipped = [];
      // Reads first, as transactions require. The flag stored on the order
      // decides, so stock moves once even if two admins save together.
      final snap = await tx.get(orderRef);
      final has = snap.data()?['stockDeducted'] == true;
      final byProduct = <String, List<OrderLine>>{};
      if (has != want) {
        for (final l in order.lines) {
          if (l.productId.isEmpty) {
            skipped.add(l.name);
          } else {
            (byProduct[l.productId] ??= []).add(l);
          }
        }
      }
      final products = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final id in byProduct.keys) {
        products[id] = await tx.get(_db.doc('products/$id'));
      }

      for (final MapEntry(key: id, value: p) in products.entries) {
        final lines = byProduct[id]!;
        if (!p.exists) {
          skipped.addAll(lines.map((l) => l.name)); // product deleted since
          continue;
        }
        final r = adjustVariants(
          (p.data()!['variants'] as List?) ?? const [],
          lines,
          want ? -1 : 1,
        );
        skipped.addAll(r.unmatched.map((l) => '${l.name} (${l.variant})'));
        units += lines
            .where((l) => !r.unmatched.contains(l))
            .fold(0, (s, l) => s + l.quantity);
        tx.update(p.reference, {
          'variants': r.variants,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.update(orderRef, {
        ...order.fulfilmentMap(),
        'stockDeducted': want,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    order.stockDeducted = want;
    final summary = stockSummary(
      orderId: order.id,
      deducted: want,
      units: units,
      skipped: skipped,
    );
    debugPrint(
      'OrderRepository: saved ${order.id} '
      '(${order.status.name}) ${summary ?? 'stock unchanged'}',
    );
    return summary;
  }
}

/// Fixed orders, for tests.
class MemoryOrderRepository implements OrderRepository {
  MemoryOrderRepository(this.orders);
  final List<Order> orders;
  final saved = <String>[];

  @override
  Stream<List<Order>> watchOrders() => Stream.value(orders);
  @override
  Future<String?> saveOrder(Order order) async {
    saved.add(order.id);
    order.stockDeducted = order.shouldDeductStock;
    return null;
  }
}

/// Delivery charges for new orders (`settings/delivery`). No taxes.
class DeliverySettings {
  const DeliverySettings({required this.fee, required this.freeAbove});

  /// Charged when the order subtotal is below [freeAbove].
  final double fee;

  /// Orders of this subtotal or more deliver free.
  final double freeAbove;

  static const fallback = DeliverySettings(fee: 20, freeAbove: 100);

  factory DeliverySettings.fromMap(Map<String, dynamic>? m) => m == null
      ? fallback
      : DeliverySettings(
          fee: ((m['fee'] as num?) ?? fallback.fee).toDouble(),
          freeAbove: ((m['freeAbove'] as num?) ?? fallback.freeAbove)
              .toDouble(),
        );
}

abstract class SettingsRepository {
  /// Null until the settings have been saved once.
  Stream<DeliverySettings?> watchDelivery();
  Future<void> saveDelivery(DeliverySettings d);
}

class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Stream<DeliverySettings?> watchDelivery() => _db
      .doc('settings/delivery')
      .snapshots()
      .map((s) => s.exists ? DeliverySettings.fromMap(s.data()) : null);

  @override
  Future<void> saveDelivery(DeliverySettings d) =>
      _db.doc('settings/delivery').set({
        'fee': d.fee,
        'freeAbove': d.freeAbove,
        'updatedAt': FieldValue.serverTimestamp(),
      });
}

class MemorySettingsRepository implements SettingsRepository {
  MemorySettingsRepository([this.value = DeliverySettings.fallback]);
  DeliverySettings? value;
  final _changes = StreamController<DeliverySettings?>.broadcast();

  @override
  Stream<DeliverySettings?> watchDelivery() async* {
    yield value;
    yield* _changes.stream;
  }

  @override
  Future<void> saveDelivery(DeliverySettings d) async {
    value = d;
    _changes.add(d);
  }
}
