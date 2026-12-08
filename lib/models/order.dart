import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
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

  static OrderStatus parse(Object? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => placed);
}

enum PaymentStatus {
  paid('Paid', Color(0xFF15803D)),
  pending('Pending', Color(0xFFB8862F)),
  refunded('Refunded', Color(0xFF6B7280));

  final String label;
  final Color color;
  const PaymentStatus(this.label, this.color);

  static PaymentStatus parse(Object? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => pending);
}

class Customer {
  final String name;
  final String email;
  final String phone;

  /// Business owners order under their business name.
  final bool isBusiness;
  final String businessName;

  const Customer({
    required this.name,
    required this.email,
    required this.phone,
    this.isBusiness = false,
    this.businessName = '',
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

  factory OrderLine.fromMap(Map<String, dynamic> m) => OrderLine(
    productId: '${m['productId'] ?? ''}',
    name: '${m['name'] ?? ''}',
    variant: '${m['variant'] ?? ''}',
    sku: '${m['sku'] ?? ''}',
    quantity: ((m['quantity'] as num?) ?? 0).toInt(),
    unitPrice: ((m['unitPrice'] as num?) ?? 0).toDouble(),
    imageUrl: '${m['imageUrl'] ?? ''}',
  );
}

class StatusEvent {
  final OrderStatus status;
  final DateTime at;
  final String note;
  const StatusEvent(this.status, this.at, [this.note = '']);

  factory StatusEvent.fromMap(Map<String, dynamic> m) => StatusEvent(
    OrderStatus.parse(m['status']),
    _date(m['at']) ?? DateTime.now(),
    '${m['note'] ?? ''}',
  );

  Map<String, Object?> toMap() => {
    'status': status.name,
    'at': Timestamp.fromDate(at),
    if (note.isNotEmpty) 'note': note,
  };
}

DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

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

  /// Whether this order's quantities have been taken out of product stock.
  /// Set together with the stock change, so it is never applied twice.
  bool stockDeducted;

  /// Delivered goods have left the warehouse; nothing else holds stock.
  bool get shouldDeductStock => status == OrderStatus.delivered;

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
    this.stockDeducted = false,
  });

  double get subtotal => lines.fold(0, (s, l) => s + l.total);
  double get total => subtotal + shipping;
  int get itemCount => lines.fold(0, (s, l) => s + l.quantity);

  /// Revenue counted in reports (cancelled orders excluded).
  double get revenue => status == OrderStatus.cancelled ? 0 : total;

  /// An order placed on the storefront (`orders/{POU_000001}`). The order
  /// number doubles as the invoice number.
  factory Order.fromMap(String id, Map<String, dynamic> m) {
    final c = Map<String, dynamic>.from((m['customer'] as Map?) ?? const {});
    final a = Map<String, dynamic>.from((m['address'] as Map?) ?? const {});
    final placedOn = _date(m['createdAt']) ?? DateTime.now();
    final history = [
      for (final e in (m['history'] as List?) ?? const [])
        StatusEvent.fromMap(Map<String, dynamic>.from(e as Map)),
    ];
    final phone = '${c['phone'] ?? ''}'.trim();
    return Order(
      id: id,
      invoiceNo: id,
      placedOn: placedOn,
      customer: Customer(
        name: '${c['name'] ?? a['name'] ?? ''}',
        email: '${c['email'] ?? ''}',
        // The delivery contact's number when the account has none.
        phone: phone.isNotEmpty ? phone : '${a['phone'] ?? ''}',
        isBusiness: c['type'] == 'business',
        businessName: '${c['businessName'] ?? ''}',
      ),
      address: Address(
        line1: '${a['line1'] ?? ''}',
        line2: '${a['line2'] ?? ''}',
        area: '${a['area'] ?? ''}',
        zone: '${a['zone'] ?? ''}',
        city: '${a['city'] ?? 'Doha'}',
      ),
      lines: [
        for (final l in (m['lines'] as List?) ?? const [])
          OrderLine.fromMap(Map<String, dynamic>.from(l as Map)),
      ],
      shipping: ((m['shipping'] as num?) ?? 0).toDouble(),
      deliveryMethod: '${m['deliveryMethod'] ?? 'Delivery'}',
      paymentMethod: '${m['paymentMethod'] ?? ''}',
      paymentStatus: PaymentStatus.parse(m['paymentStatus']),
      status: OrderStatus.parse(m['status']),
      history: history.isEmpty
          ? [StatusEvent(OrderStatus.placed, placedOn)]
          : history,
      internalNote: '${m['internalNote'] ?? ''}',
      stockDeducted: m['stockDeducted'] == true,
    );
  }

  /// The fields the admin panel may change.
  Map<String, Object?> fulfilmentMap() => {
    'status': status.name,
    'paymentStatus': paymentStatus.name,
    'history': [for (final e in history) e.toMap()],
    'internalNote': internalNote,
  };
}
