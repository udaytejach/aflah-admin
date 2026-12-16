import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/category.dart';
import '../models/new_order.dart';
import '../models/order.dart';
import '../models/product.dart';
import 'stock.dart';

/// Data access contracts. No screen talks to data sources directly.
/// Everything lives in Firestore: `categories`, `products`, `orders`,
/// `settings/delivery` and `settings/notifications`.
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
  /// With [withPayment] the payment type, settlements and payment status
  /// are saved in the same write.
  Future<String?> saveOrder(Order order, {bool withPayment = false});

  /// Places [o] for its customer, numbered in their series, with delivery
  /// charged from the current settings. Returns the order number.
  Future<String> createOrder(NewAdminOrder o);

  /// Saves the order's discounts and its new total.
  Future<void> saveDiscounts(Order order);

  /// Saves changed quantities: the items, subtotal, discounts, total and
  /// the record of changes ([Order.linesMap]).
  Future<void> saveLines(Order order);

  /// Saves the payment type (pay now or credit), settlements and payment
  /// status.
  Future<void> savePayment(Order order);

  /// [savePayment] for several orders at once: all are saved, or none.
  Future<void> savePayments(List<Order> orders);

  /// The customer's saved delivery addresses; empty if none or unreadable.
  Future<List<DeliveryAddress>> addresses(String uid);

  /// Saves a return just added to [order] as [record]: its items go back
  /// into stock if the order's stock had been taken out. Returns what
  /// happened to stock.
  Future<String?> saveReturn(Order order, ReturnRecord record);

  /// Moves the order into the deleted-orders log with [record], putting its
  /// stock back if it had been taken out. Returns what happened to stock.
  Future<String?> deleteOrder(Order order, VoidRecord record);

  /// Orders deleted by an admin, most recently deleted first.
  Stream<List<DeletedOrder>> watchDeleted();
}

/// Why an order could not be created, in words for the admin.
class OrderCreateFailure implements Exception {
  const OrderCreateFailure(this.message);
  final String message;
  @override
  String toString() => message;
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
  Future<String?> saveOrder(Order order, {bool withPayment = false}) async {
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
        // Returned items are back in stock already.
        for (final l in order.keptLines) {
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
        if (withPayment) ...order.paymentMap(),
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

  @override
  Future<String> createOrder(NewAdminOrder o) async {
    final counterRef = _db.doc('counters/${o.series}');
    final settingsRef = _db.doc('settings/delivery');
    late String id;
    try {
      await _db.runTransaction<void>((tx) async {
        // Delivery charges as the store would charge them now; the database
        // rules check them again.
        final settings = await tx.get(settingsRef);
        if (!settings.exists) {
          throw const OrderCreateFailure(
            'Delivery charges are not set up yet. Set them in Settings first.',
          );
        }
        final fee = settings.data()!['fee'] as num;
        final freeAbove = settings.data()!['freeAbove'] as num;
        final counter = await tx.get(counterRef);
        final seq = ((counter.data()?['last'] as num?) ?? 0).toInt() + 1;
        id = orderNumber(o.series, seq);
        final subtotal = o.subtotal;
        final shipping = o.shippingUnder(fee, freeAbove);
        tx.set(_db.doc('orders/$id'), {
          'uid': o.user.uid,
          'series': o.series,
          'seq': seq,
          'customer': o.customerMap(),
          'address': o.address.toMap(),
          'lines': [for (final l in o.lines) l.toMap()],
          'subtotal': subtotal,
          'deliveryFee': fee,
          'freeDeliveryAbove': freeAbove,
          'shipping': shipping,
          'total': subtotal + shipping,
          'deliveryMethod': shipping == 0 ? 'Free Delivery' : 'Delivery',
          'paymentMethod': o.paymentMethod,
          if (o.credit != null) 'credit': o.credit!.toMap(),
          'paymentStatus': 'pending',
          'status': OrderStatus.placed.name,
          'history': [
            {
              'status': OrderStatus.placed.name,
              'at': Timestamp.now(),
              'note': 'Created in the admin panel',
            },
          ],
          'createdBy': 'admin',
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.set(counterRef, {'last': seq});
      });
    } on OrderCreateFailure {
      rethrow;
    } on FirebaseException catch (e) {
      throw OrderCreateFailure(
        e.code == 'permission-denied'
            ? 'The database refused the order. The latest Firestore rules may '
                  'not be deployed yet, or delivery charges just changed: '
                  'try again.'
            : 'Could not create the order (${e.message ?? e.code}).',
      );
    }
    return id;
  }

  @override
  Future<void> saveDiscounts(Order order) =>
      _db.doc('orders/${order.id}').update({
        ...order.discountMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> saveLines(Order order) => _db.doc('orders/${order.id}').update({
    ...order.linesMap(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> savePayment(Order order) => _db.doc('orders/${order.id}').update(
    {...order.paymentMap(), 'updatedAt': FieldValue.serverTimestamp()},
  );

  @override
  Future<void> savePayments(List<Order> orders) {
    final batch = _db.batch();
    for (final o in orders) {
      batch.update(_db.doc('orders/${o.id}'), {
        ...o.paymentMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return batch.commit();
  }

  @override
  Future<String?> saveReturn(Order order, ReturnRecord record) async {
    final orderRef = _db.doc('orders/${order.id}');
    var units = 0;
    var skipped = <String>[];
    var restock = false;
    await _db.runTransaction<void>((tx) async {
      units = 0;
      skipped = [];
      final snap = await tx.get(orderRef);
      if (!snap.exists) throw StateError('${order.id} no longer exists');
      final data = snap.data()!;
      final before = ((data['returns'] as List?) ?? const []).length;
      if (before != order.returns.length - 1) {
        throw StateError('${order.id} changed meanwhile: open it again');
      }
      restock = data['stockDeducted'] == true;
      final byProduct = <String, List<OrderLine>>{};
      if (restock) {
        for (final item in record.items) {
          final l = order.lines[item.line];
          final back = OrderLine(
            productId: l.productId,
            name: l.name,
            variant: l.variant,
            sku: l.sku,
            quantity: item.qty,
            unitPrice: l.unitPrice,
            imageUrl: l.imageUrl,
            unit: l.unit,
          );
          if (l.productId.isEmpty) {
            skipped.add(l.name);
          } else {
            (byProduct[l.productId] ??= []).add(back);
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
          skipped.addAll(lines.map((l) => l.name));
          continue;
        }
        final r = adjustVariants(
          (p.data()!['variants'] as List?) ?? const [],
          lines,
          1,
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
        'stockDeducted': restock && order.shouldDeductStock,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    order.stockDeducted = restock && order.shouldDeductStock;
    if (!restock) return null;
    return stockSummary(
      orderId: order.id,
      deducted: false,
      units: units,
      skipped: skipped,
    );
  }

  @override
  Future<String?> deleteOrder(Order order, VoidRecord record) async {
    final orderRef = _db.doc('orders/${order.id}');
    var units = 0;
    var skipped = <String>[];
    await _db.runTransaction<void>((tx) async {
      units = 0;
      skipped = [];
      final snap = await tx.get(orderRef);
      if (!snap.exists) throw StateError('${order.id} is already gone');
      final data = snap.data()!;
      final stored = Order.fromMap(snap.id, data);
      final byProduct = <String, List<OrderLine>>{};
      if (data['stockDeducted'] == true) {
        for (final l in stored.keptLines) {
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
          skipped.addAll(lines.map((l) => l.name));
          continue;
        }
        final r = adjustVariants(
          (p.data()!['variants'] as List?) ?? const [],
          lines,
          1,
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
      tx.set(_db.doc('deletedOrders/${order.id}'), {
        ...data,
        'stockDeducted': false,
        'deletion': {
          'reason': record.reason,
          'by': record.by,
          'at': FieldValue.serverTimestamp(),
        },
      });
      tx.delete(orderRef);
    });
    return stockSummary(
      orderId: order.id,
      deducted: false,
      units: units,
      skipped: skipped,
    );
  }

  @override
  Stream<List<DeletedOrder>> watchDeleted() => _db
      .collection('deletedOrders')
      .snapshots()
      .map(
        (s) =>
            [for (final d in s.docs) DeletedOrder.fromMap(d.id, d.data())]
              ..sort((a, b) => b.record.at.compareTo(a.record.at)),
      );

  @override
  Future<List<DeliveryAddress>> addresses(String uid) async {
    try {
      final s = await _db.collection('users/$uid/addresses').get();
      return [for (final d in s.docs) DeliveryAddress.fromMap(d.data())];
    } on FirebaseException catch (e) {
      debugPrint('OrderRepository: addresses of $uid unreadable: $e');
      return const [];
    }
  }
}

/// Orders in memory, for tests.
class MemoryOrderRepository implements OrderRepository {
  MemoryOrderRepository(
    this.orders, {
    this.savedAddresses = const {},
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  final List<Order> orders;
  final Map<String, List<DeliveryAddress>> savedAddresses;
  final saved = <String>[];
  final discountsSaved = <String>[];
  DeliverySettings delivery = DeliverySettings.fallback;
  final _changes = StreamController<List<Order>>.broadcast();

  @override
  Stream<List<Order>> watchOrders() async* {
    yield List.of(orders);
    yield* _changes.stream;
  }

  @override
  Future<String> createOrder(NewAdminOrder o) async {
    final seq = orders.where((x) => x.id.startsWith('${o.series}_')).length + 1;
    final id = orderNumber(o.series, seq);
    final subtotal = o.subtotal;
    final shipping = o.shippingUnder(delivery.fee, delivery.freeAbove);
    orders.insert(
      0,
      Order.fromMap(id, {
        'uid': o.user.uid,
        'customer': o.customerMap(),
        'address': o.address.toMap(),
        'lines': [for (final l in o.lines) l.toMap()],
        'subtotal': subtotal,
        'shipping': shipping,
        'deliveryMethod': shipping == 0 ? 'Free Delivery' : 'Delivery',
        'paymentMethod': o.paymentMethod,
        if (o.credit != null) 'credit': o.credit!.toMap(),
        'createdBy': 'admin',
        'createdAt': Timestamp.fromDate(_clock()),
      }),
    );
    _changes.add(List.of(orders));
    return id;
  }

  @override
  Future<void> saveDiscounts(Order order) async => discountsSaved.add(order.id);

  final linesSaved = <String>[];

  @override
  Future<void> saveLines(Order order) async => linesSaved.add(order.id);

  final paymentsSaved = <String>[];

  @override
  Future<void> savePayment(Order order) async => paymentsSaved.add(order.id);

  @override
  Future<void> savePayments(List<Order> orders) async =>
      paymentsSaved.addAll(orders.map((o) => o.id));

  @override
  Future<List<DeliveryAddress>> addresses(String uid) async =>
      savedAddresses[uid] ?? const [];

  final returnsSaved = <ReturnRecord>[];

  @override
  Future<String?> saveReturn(Order order, ReturnRecord record) async {
    returnsSaved.add(record);
    final restock = order.stockDeducted;
    order.stockDeducted = restock && order.shouldDeductStock;
    return restock
        ? stockSummary(
            orderId: order.id,
            deducted: false,
            units: record.units,
            skipped: const [],
          )
        : null;
  }

  final deleted = <DeletedOrder>[];
  final _deletedChanges = StreamController<List<DeletedOrder>>.broadcast();

  @override
  Future<String?> deleteOrder(Order order, VoidRecord record) async {
    orders.removeWhere((o) => o.id == order.id);
    final restocked = order.stockDeducted;
    order.stockDeducted = false;
    deleted.insert(0, DeletedOrder(order, record));
    _changes.add(List.of(orders));
    _deletedChanges.add(List.of(deleted));
    return restocked
        ? stockSummary(
            orderId: order.id,
            deducted: false,
            units: order.itemCount,
            skipped: const [],
          )
        : null;
  }

  @override
  Stream<List<DeletedOrder>> watchDeleted() async* {
    yield List.of(deleted);
    yield* _deletedChanges.stream;
  }

  @override
  Future<String?> saveOrder(Order order, {bool withPayment = false}) async {
    saved.add(order.id);
    if (withPayment) paymentsSaved.add(order.id);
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

/// Who gets an email for each new storefront order
/// (`settings/notifications`). The `onOrderCreated` Cloud Function reads it.
class NotificationSettings {
  /// Used until the admin saves a list of their own.
  static const defaultEmail = 'aflahadmin@gmail.com';
  static const maxEmails = 10;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Null when [email] looks like an address.
  static String? checkEmail(String email) =>
      _email.hasMatch(email.trim()) ? null : 'Enter a valid email address';
}

abstract class SettingsRepository {
  /// Null until the settings have been saved once.
  Stream<DeliverySettings?> watchDelivery();
  Future<void> saveDelivery(DeliverySettings d);

  /// The addresses that get new order emails; null until saved once.
  Stream<List<String>?> watchOrderEmails();
  Future<void> saveOrderEmails(List<String> emails);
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

  @override
  Stream<List<String>?> watchOrderEmails() =>
      _db.doc('settings/notifications').snapshots().map((s) {
        final list = s.data()?['orderEmails'];
        return list is List ? [for (final e in list) '$e'] : null;
      });

  @override
  Future<void> saveOrderEmails(List<String> emails) => _db
      .doc('settings/notifications')
      .set({'orderEmails': emails, 'updatedAt': FieldValue.serverTimestamp()});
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

  List<String>? orderEmails;
  final _emailChanges = StreamController<List<String>?>.broadcast();

  @override
  Stream<List<String>?> watchOrderEmails() async* {
    yield orderEmails;
    yield* _emailChanges.stream;
  }

  @override
  Future<void> saveOrderEmails(List<String> emails) async {
    orderEmails = List.of(emails);
    _emailChanges.add(orderEmails);
  }
}
