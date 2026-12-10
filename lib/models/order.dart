import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';

import 'credit.dart';
import 'discount.dart';

export 'credit.dart';
export 'discount.dart';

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

  Map<String, Object?> toMap() => {
    'productId': productId,
    'name': name,
    'variant': variant,
    'sku': sku,
    'quantity': quantity,
    'unitPrice': unitPrice,
    'imageUrl': imageUrl,
  };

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
  String paymentMethod;
  PaymentStatus paymentStatus;
  OrderStatus status;
  final List<StatusEvent> history;
  String internalNote;

  /// Discounts on single lines, by line index.
  Map<int, Discount> lineDiscounts;

  /// Discount on the whole order, taken after the line discounts.
  Discount? orderDiscount;

  /// Who created it: empty for the storefront, 'admin' for the admin panel.
  final String createdBy;

  /// The account that placed it (or it was placed for).
  final String uid;

  /// Set for a credit order; null for pay now.
  CreditTerms? credit;

  /// Payments received against a credit order.
  List<Settlement> settlements;

  /// Whether this order's quantities have been taken out of product stock.
  /// Set together with the stock change, so it is never applied twice.
  bool stockDeducted;

  /// Stock comes off once the order is packed, and stays off while it is
  /// out for delivery and after delivery. Moving it back before packing,
  /// or cancelling it, returns the stock.
  bool get shouldDeductStock => const {
    OrderStatus.packed,
    OrderStatus.outForDelivery,
    OrderStatus.delivered,
  }.contains(status);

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
    Map<int, Discount>? lineDiscounts,
    this.orderDiscount,
    this.createdBy = '',
    this.storedSubtotal,
    this.uid = '',
    this.credit,
    List<Settlement>? settlements,
  }) : lineDiscounts = lineDiscounts ?? {},
       settlements = settlements ?? [];

  bool get isCredit => credit != null;

  /// When it was delivered, from the status history.
  DateTime? get deliveredAt {
    for (final e in history.reversed) {
      if (e.status == OrderStatus.delivered) return e.at;
    }
    return null;
  }

  /// Received so far.
  double get paid =>
      roundQar(settlements.fold<double>(0, (s, x) => s + x.amount));

  /// Left to pay; nothing on a cancelled order.
  double get balance {
    if (status == OrderStatus.cancelled) return 0;
    final b = roundQar(total - paid);
    return b < 0 ? 0 : b;
  }

  /// What the customer owes now: a delivered credit order's balance.
  double get outstanding =>
      isCredit && status == OrderStatus.delivered ? balance : 0;

  /// When a credit order must be paid by.
  DateTime? get creditDue => credit?.dueFrom(deliveredAt);

  /// Days past the credit date (0 or less when not yet due).
  int daysOverdue(DateTime now) {
    final due = creditDue;
    if (due == null) return 0;
    final today = DateTime(now.year, now.month, now.day);
    return today.difference(DateTime(due.year, due.month, due.day)).inDays;
  }

  bool isOverdue(DateTime now) => outstanding > 0 && daysOverdue(now) > 0;

  /// "Partly paid" once some, but not all, has been received.
  String get paymentLabel => paymentStatus == PaymentStatus.pending && paid > 0
      ? 'Partly paid'
      : paymentStatus.label;

  /// Payment type and settlements, as the admin changes them.
  Map<String, Object?> paymentMap() => {
    'paymentMethod': paymentMethod,
    'credit': credit?.toMap(),
    'settlements': [for (final s in settlements) s.toMap()],
    'paymentStatus': paymentStatus.name,
  };

  /// The subtotal stored on the order, exactly as written there; the
  /// database checks totals against it.
  final double? storedSubtotal;

  /// Items at full price.
  double get subtotal =>
      storedSubtotal ?? lines.fold<double>(0, (s, l) => s + l.total);

  /// What the discount on line [i] takes off.
  double lineDiscountAmount(int i) =>
      lineDiscounts[i]?.amountOn(lines[i].total) ?? 0;

  /// Line [i] after its own discount.
  double lineNet(int i) => roundQar(lines[i].total - lineDiscountAmount(i));

  double get lineDiscountTotal => roundQar(
    [for (var i = 0; i < lines.length; i++) lineDiscountAmount(i)]
        .fold<double>(0, (s, v) => s + v),
  );

  /// Items after line discounts: what the order discount applies to.
  double get itemsAfterLineDiscounts => roundQar(subtotal - lineDiscountTotal);

  double get orderDiscountAmount =>
      orderDiscount?.amountOn(itemsAfterLineDiscounts) ?? 0;

  /// Everything taken off: line discounts plus the order discount.
  double get discountTotal => roundQar(lineDiscountTotal + orderDiscountAmount);

  bool get hasDiscount => discountTotal > 0;

  /// Discounts can change until the order is paid (even in part),
  /// delivered or cancelled.
  bool get discountEditable =>
      status.isOpen &&
      paymentStatus == PaymentStatus.pending &&
      settlements.isEmpty;

  /// Delivery is charged as when the order was placed; discounts don't
  /// change it.
  double get total => subtotal - discountTotal + shipping;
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
      createdBy: '${m['createdBy'] ?? ''}',
      storedSubtotal: (m['subtotal'] as num?)?.toDouble(),
      lineDiscounts: {
        for (final e in ((m['lineDiscounts'] as Map?) ?? const {}).entries)
          ?int.tryParse('${e.key}'): ?Discount.fromMap(e.value),
      },
      orderDiscount: Discount.fromMap(m['orderDiscount']),
      uid: '${m['uid'] ?? ''}',
      credit: CreditTerms.fromMap(m['credit']),
      settlements: [
        for (final x in (m['settlements'] as List?) ?? const [])
          Settlement.fromMap(Map<String, dynamic>.from(x as Map)),
      ],
    );
  }

  /// The discount fields, with the amounts they take off and the new total.
  Map<String, Object?> discountMap() => {
    'lineDiscounts': {
      for (final e in lineDiscounts.entries)
        if (e.key < lines.length) '${e.key}': e.value.toMap(lines[e.key].total),
    },
    'orderDiscount': orderDiscount?.toMap(itemsAfterLineDiscounts),
    'discountTotal': discountTotal,
    'total': total,
  };

  /// The fields the admin panel may change.
  Map<String, Object?> fulfilmentMap() => {
    'status': status.name,
    'paymentStatus': paymentStatus.name,
    'history': [for (final e in history) e.toMap()],
    'internalNote': internalNote,
  };
}
