import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/content.dart';

/// Store promotions (`promotions`) and warehouses (`warehouses`).
abstract class ContentRepository {
  Stream<List<Promotion>> watchPromotions();
  Future<void> savePromotion(Promotion p);
  Future<void> deletePromotion(String id);

  Stream<List<Warehouse>> watchWarehouses();
  Future<void> saveWarehouse(Warehouse w);
  Future<void> deleteWarehouse(String id);

  /// A new document id in [collection].
  String newId(String collection);
}

class FirestoreContentRepository implements ContentRepository {
  FirestoreContentRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Stream<List<Promotion>> watchPromotions() => _db
      .collection('promotions')
      .snapshots()
      .map((s) => [for (final d in s.docs) Promotion.fromMap(d.id, d.data())]);

  @override
  Future<void> savePromotion(Promotion p) => _db.doc('promotions/${p.id}').set({
    ...p.toMap(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> deletePromotion(String id) => _db.doc('promotions/$id').delete();

  @override
  Stream<List<Warehouse>> watchWarehouses() => _db
      .collection('warehouses')
      .snapshots()
      .map((s) => [for (final d in s.docs) Warehouse.fromMap(d.id, d.data())]);

  @override
  Future<void> saveWarehouse(Warehouse w) => _db.doc('warehouses/${w.id}').set({
    ...w.toMap(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> deleteWarehouse(String id) => _db.doc('warehouses/$id').delete();

  @override
  String newId(String collection) => _db.collection(collection).doc().id;
}

/// In memory, for tests.
class MemoryContentRepository implements ContentRepository {
  MemoryContentRepository({
    List<Promotion> promotions = const [],
    List<Warehouse> warehouses = const [],
  }) : promotions = [...promotions],
       warehouses = [...warehouses];

  final List<Promotion> promotions;
  final List<Warehouse> warehouses;
  final _p = StreamController<List<Promotion>>.broadcast();
  final _w = StreamController<List<Warehouse>>.broadcast();
  var _n = 0;

  @override
  Stream<List<Promotion>> watchPromotions() async* {
    yield List.of(promotions);
    yield* _p.stream;
  }

  @override
  Future<void> savePromotion(Promotion p) async {
    promotions
      ..removeWhere((x) => x.id == p.id)
      ..add(p);
    _p.add(List.of(promotions));
  }

  @override
  Future<void> deletePromotion(String id) async {
    promotions.removeWhere((x) => x.id == id);
    _p.add(List.of(promotions));
  }

  @override
  Stream<List<Warehouse>> watchWarehouses() async* {
    yield List.of(warehouses);
    yield* _w.stream;
  }

  @override
  Future<void> saveWarehouse(Warehouse w) async {
    warehouses
      ..removeWhere((x) => x.id == w.id)
      ..add(w);
    _w.add(List.of(warehouses));
  }

  @override
  Future<void> deleteWarehouse(String id) async {
    warehouses.removeWhere((x) => x.id == id);
    _w.add(List.of(warehouses));
  }

  @override
  String newId(String collection) => '$collection-${++_n}';
}
