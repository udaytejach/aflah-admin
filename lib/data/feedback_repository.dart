import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/feedback.dart';

/// Product reviews to moderate and back-in-stock requests. Only admins may
/// read all of them.
abstract class FeedbackRepository {
  /// Every review of every product, newest first.
  Stream<List<AdminReview>> watchReviews();

  /// Publishes, hides or (with null) deletes a review. The product's rating
  /// and review count follow, so the store shows them without counting.
  Future<void> moderate(AdminReview review, ReviewStatus? status);

  /// Every request, newest first.
  Stream<List<StockAlert>> watchStockAlerts();

  Future<void> setAlertStatus(Iterable<String> ids, AlertStatus status);
}

/// New rating figures after one review of [rating] stars joins ([delta] 1)
/// or leaves ([delta] -1) the published ones.
({num sum, int count, double average}) ratingAfter({
  required num sum,
  required int count,
  required int rating,
  required int delta,
}) {
  final n = count + delta;
  final s = n <= 0 ? 0 : sum + delta * rating;
  final avg = n <= 0 ? 0.0 : (s / n * 100).round() / 100;
  return (sum: s, count: n < 0 ? 0 : n, average: avg);
}

class FirestoreFeedbackRepository implements FeedbackRepository {
  FirestoreFeedbackRepository([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  static DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

  static int _newestFirst(DateTime? a, DateTime? b) =>
      (b ?? DateTime(0)).compareTo(a ?? DateTime(0));

  @override
  Stream<List<AdminReview>> watchReviews() =>
      _db.collectionGroup('reviews').snapshots().map((s) {
        final list = [
          for (final d in s.docs)
            AdminReview(
              uid: d.id,
              // products/{productId}/reviews/{uid}
              productId: d.reference.parent.parent?.id ?? '',
              productName: '${d.data()['productName'] ?? ''}',
              name: '${d.data()['name'] ?? ''}',
              rating: ((d.data()['rating'] as num?) ?? 0).toInt(),
              text: '${d.data()['text'] ?? ''}',
              status: ReviewStatus.parse(d.data()['status']),
              createdAt: _date(d.data()['createdAt']),
            ),
        ];
        return list..sort((a, b) => _newestFirst(a.createdAt, b.createdAt));
      });

  @override
  Future<void> moderate(AdminReview r, ReviewStatus? status) async {
    final reviewRef = _db.doc('products/${r.productId}/reviews/${r.uid}');
    final productRef = _db.doc('products/${r.productId}');
    await _db.runTransaction<void>((tx) async {
      final review = await tx.get(reviewRef);
      if (!review.exists) return; // already deleted
      final product = await tx.get(productRef);
      final rating = ((review.data()!['rating'] as num?) ?? 0).toInt();
      final was = review.data()!['status'] == ReviewStatus.approved.name;
      final will = status == ReviewStatus.approved;
      if (was != will && product.exists) {
        final p = product.data()!;
        final count = ((p['reviewCount'] as num?) ?? 0).toInt();
        final sum =
            (p['ratingSum'] as num?) ?? ((p['rating'] as num?) ?? 0) * count;
        final next = ratingAfter(
          sum: sum,
          count: count,
          rating: rating,
          delta: will ? 1 : -1,
        );
        tx.update(productRef, {
          'ratingSum': next.sum,
          'reviewCount': next.count,
          'rating': next.average,
        });
      }
      if (status == null) {
        tx.delete(reviewRef);
      } else {
        tx.update(reviewRef, {
          'status': status.name,
          'moderatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  @override
  Stream<List<StockAlert>> watchStockAlerts() =>
      _db.collection('stockAlerts').snapshots().map((s) {
        final list = [
          for (final d in s.docs)
            StockAlert(
              id: d.id,
              productId: '${d.data()['productId'] ?? ''}',
              productName: '${d.data()['productName'] ?? ''}',
              email: '${d.data()['email'] ?? ''}',
              status: AlertStatus.parse(d.data()['status']),
              createdAt: _date(d.data()['createdAt']),
            ),
        ];
        return list..sort((a, b) => _newestFirst(a.createdAt, b.createdAt));
      });

  @override
  Future<void> setAlertStatus(Iterable<String> ids, AlertStatus status) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.update(_db.doc('stockAlerts/$id'), {
        'status': status.name,
        'notifiedAt': status == AlertStatus.notified
            ? FieldValue.serverTimestamp()
            : null,
      });
    }
    await batch.commit();
  }
}

/// In-memory feedback, for tests.
class MemoryFeedbackRepository implements FeedbackRepository {
  MemoryFeedbackRepository({
    List<AdminReview> reviews = const [],
    List<StockAlert> alerts = const [],
  }) : reviews = [...reviews],
       alerts = [...alerts];

  final List<AdminReview> reviews;
  final List<StockAlert> alerts;
  final _changes = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  @override
  Stream<List<AdminReview>> watchReviews() => _watch(() => [...reviews]);

  @override
  Future<void> moderate(AdminReview r, ReviewStatus? status) async {
    final i = reviews.indexWhere((x) => x.key == r.key);
    if (i < 0) return;
    if (status == null) {
      reviews.removeAt(i);
    } else {
      reviews[i] = reviews[i].withStatus(status);
    }
    _changes.add(null);
  }

  @override
  Stream<List<StockAlert>> watchStockAlerts() => _watch(() => [...alerts]);

  @override
  Future<void> setAlertStatus(Iterable<String> ids, AlertStatus status) async {
    final set = ids.toSet();
    for (var i = 0; i < alerts.length; i++) {
      final a = alerts[i];
      if (!set.contains(a.id)) continue;
      alerts[i] = StockAlert(
        id: a.id,
        productId: a.productId,
        productName: a.productName,
        email: a.email,
        status: status,
        createdAt: a.createdAt,
      );
    }
    _changes.add(null);
  }
}
