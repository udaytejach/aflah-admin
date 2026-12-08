import 'package:flutter/material.dart';

enum ReviewStatus {
  pending('Pending', Color(0xFFB8862F)),
  approved('Approved', Color(0xFF15803D)),
  rejected('Rejected', Color(0xFF6B7280));

  final String label;
  final Color color;
  const ReviewStatus(this.label, this.color);

  static ReviewStatus parse(Object? v) =>
      values.firstWhere((s) => s.name == v, orElse: () => pending);
}

/// A customer's review of a product, from
/// `products/{productId}/reviews/{uid}`.
class AdminReview {
  /// The reviewer's uid, which is also the review's id.
  final String uid;
  final String productId;
  final String productName;
  final String name;
  final int rating;
  final String text;
  final ReviewStatus status;
  final DateTime? createdAt;

  const AdminReview({
    required this.uid,
    required this.productId,
    required this.productName,
    required this.name,
    required this.rating,
    required this.text,
    required this.status,
    this.createdAt,
  });

  /// Unique across products.
  String get key => '$productId/$uid';

  AdminReview withStatus(ReviewStatus s) => AdminReview(
    uid: uid,
    productId: productId,
    productName: productName,
    name: name,
    rating: rating,
    text: text,
    status: s,
    createdAt: createdAt,
  );
}

enum AlertStatus {
  waiting('Waiting', Color(0xFFB8862F)),
  notified('Notified', Color(0xFF15803D));

  final String label;
  final Color color;
  const AlertStatus(this.label, this.color);

  static AlertStatus parse(Object? v) =>
      values.firstWhere((s) => s.name == v, orElse: () => waiting);
}

/// A "notify me when back in stock" request, from `stockAlerts`.
class StockAlert {
  final String id;
  final String productId;
  final String productName;
  final String email;
  final AlertStatus status;
  final DateTime? createdAt;

  const StockAlert({
    required this.id,
    required this.productId,
    required this.productName,
    required this.email,
    required this.status,
    this.createdAt,
  });
}

/// A `mailto:` link telling one customer, [to], that [productName] is
/// back in stock. Plain text only: `mailto:` links can't carry images or
/// formatting, so the signature stands in for the logo.
String backInStockMail({
  required String productName,
  required String to,
  String company = 'AFLAH',
  String email = '',
  String phone = '',
}) {
  final subject = 'Good news: $productName is back in stock ✨';
  final body = [
    'Hello,',
    '',
    'The wait is over! 🎉',
    '',
    'You asked us to let you know when $productName returned to our '
        'shelves, and we kept our promise: a fresh batch has just arrived, '
        'lab-tested and ready for your kitchen.',
    '',
    'Batches like this tend to go quickly, so if it\'s on your list, now '
        'is the time to order before it\'s gone again.',
    '',
    'Thank you for waiting with us and for choosing clean, honest food. 🌿',
    '',
    'Warm regards,',
    'The AFLAH Team',
    '',
    '— — —',
    'AFLAH · Pure, traceable, everyday pantry',
    company,
    if (email.isNotEmpty) email,
    if (phone.isNotEmpty) 'Tel: $phone',
  ].join('\n');
  String enc(String s) => Uri.encodeComponent(s);
  return 'mailto:${enc(to)}?subject=${enc(subject)}&body=${enc(body)}';
}
