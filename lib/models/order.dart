import 'package:flutter/material.dart';

/// Fulfilment pipeline. Matches the storefront's order tracker, plus
/// [cancelled] for admin use.
enum OrderStatus {
  placed('Order Placed', Color(0xFF2563EB)),
  qualityCheck('Quality & Lab Check', Color(0xFF7C3AED)),
  packed('Packed at Facility', Color(0xFFB8862F)),
  outForDelivery('Out for Delivery', Color(0xFFEA580C)),
  delivered('Delivered', Color(0xFF15803D)),
  cancelled('Cancelled', Color(0xFFB91C1C));

  final String label;
  final Color color;
  const OrderStatus(this.label, this.color);

  bool get isOpen => this != delivered && this != cancelled;

  /// Pipeline steps in order (excludes [cancelled]).
  static const pipeline = [
    placed,
    qualityCheck,
    packed,
    outForDelivery,
    delivered,
  ];
}

enum PaymentStatus {
  paid('Paid', Color(0xFF15803D)),
  pending('Pending', Color(0xFFB8862F)),
  refunded('Refunded', Color(0xFF6B7280));

  final String label;
  final Color color;
  const PaymentStatus(this.label, this.color);
}

class Customer {
  final String name;
  final String email;
  final String phone;
  const Customer({
    required this.name,
    required this.email,
    required this.phone,
  });
}

class Address {
  final String line1;
  final String line2;
  final String area;
  final String zone;
  final String city;

  const Address({
    required this.line1,
    this.line2 = '',
    required this.area,
    required this.zone,
    this.city = 'Doha',
  });

  List<String> get lines => [
    line1,
    if (line2.isNotEmpty) line2,
    'Zone $zone, $area',
    '$city, Qatar',
  ];

  String get oneLine => lines.join(', ');
}

class OrderLine {
  final String productId;
  final String name;
  final String variant;
  final String sku;
  final int quantity;
  final double unitPrice;
  final String imageUrl;

  const OrderLine({
    required this.productId,
    required this.name,
    required this.variant,
    required this.sku,
    required this.quantity,
    required this.unitPrice,
    required this.imageUrl,
  });

  double get total => unitPrice * quantity;
}

class StatusEvent {
  final OrderStatus status;
  final DateTime at;
  final String note;
  const StatusEvent(this.status, this.at, [this.note = '']);
}

class Order {
  final String id;
  String invoiceNo;
  final DateTime placedOn;
  final Customer customer;
  final Address address;
  final List<OrderLine> lines;
  final double shipping;
  final String deliveryMethod;
  final String paymentMethod;
  PaymentStatus paymentStatus;
  OrderStatus status;
  final List<StatusEvent> history;
  String internalNote;

  Order({
    required this.id,
    required this.invoiceNo,
    required this.placedOn,
    required this.customer,
    required this.address,
    required this.lines,
    required this.shipping,
    required this.deliveryMethod,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.status,
    required this.history,
    this.internalNote = '',
  });

  double get subtotal => lines.fold(0, (s, l) => s + l.total);
  double get total => subtotal + shipping;
  int get itemCount => lines.fold(0, (s, l) => s + l.quantity);

  /// Revenue counted in reports (cancelled orders excluded).
  double get revenue => status == OrderStatus.cancelled ? 0 : total;
}
