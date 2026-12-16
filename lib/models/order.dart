import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';

import 'batch.dart' show SaleUnit;
import 'credit.dart';
import 'discount.dart';

export 'credit.dart';
export 'discount.dart';

/// Fulfilment pipeline. Matches the storefront's order tracker, plus
/// [cancelled] for admin use.
enum OrderStatus {
  placed('Order Placed', Color(0xFF2563EB)),
  packed('Packed at Facility', Color(0xFFB8862F)),
  outForDelivery('Out for Delivery', Color(0xFFEA580C)),
  delivered('Delivered', Color(0xFF15803D)),
  cancelled('Cancelled', Color(0xFFB91C1C)),
  returned('Returned', Color(0xFF6B7280));

  final String label;
  final Color color;
  const OrderStatus(this.label, this.color);

  bool get isOpen => this != delivered && !isVoid;

  /// Counts for nothing: cancelled before delivery, or returned after it.
  /// No revenue, nothing owed, stock back on the shelf.
  bool get isVoid => this == cancelled || this == returned;

  /// Pipeline steps in order (excludes [cancelled] and [returned]).
  static const pipeline = [placed, packed, outForDelivery, delivered];

  /// Unknown names read as [placed], including the old 'qualityCheck'
  /// step, which is no longer used.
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
    this.unit = SaleUnit.piece,
  });

  /// Pieces or boxes, as the product was sold when ordered.
  final SaleUnit unit;

  double get total => unitPrice * quantity;

  /// e.g. "2 boxes".
  String get quantityText => unit.count(quantity);

  OrderLine withQuantity(int quantity) => OrderLine(
    productId: productId,
    name: name,
    variant: variant,
    sku: sku,
    quantity: quantity,
    unitPrice: unitPrice,
    imageUrl: imageUrl,
    unit: unit,
  );

  Map<String, Object?> toMap() => {
    'productId': productId,
    'name': name,
    'variant': variant,
    'sku': sku,
    'quantity': quantity,
    'unitPrice': unitPrice,
    'imageUrl': imageUrl,
    'unit': unit.name,
  };

  factory OrderLine.fromMap(Map<String, dynamic> m) => OrderLine(
    productId: '${m['productId'] ?? ''}',
    name: '${m['name'] ?? ''}',
    variant: '${m['variant'] ?? ''}',
    sku: '${m['sku'] ?? ''}',
    quantity: ((m['quantity'] as num?) ?? 0).toInt(),
    unitPrice: ((m['unitPrice'] as num?) ?? 0).toDouble(),
    imageUrl: '${m['imageUrl'] ?? ''}',
    unit: SaleUnit.parse(m['unit']),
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

/// Why and when an order was returned or deleted, and by whom.
class VoidRecord {
  const VoidRecord({
    required this.reason,
    required this.at,
    required this.by,
    this.refund = 0,
  });

  final String reason;
  final DateTime at;

  /// The admin's email.
  final String by;

  /// Unused for deletions.
  final double refund;

  static VoidRecord? fromMap(Object? m) {
    if (m is! Map) return null;
    return VoidRecord(
      reason: '${m['reason'] ?? ''}',
      at: _date(m['at']) ?? DateTime.now(),
      by: '${m['by'] ?? ''}',
      refund: ((m['refund'] as num?) ?? 0).toDouble(),
    );
  }

  Map<String, Object?> toMap() => {
    'reason': reason,
    'at': Timestamp.fromDate(at),
    'by': by,
    'refund': refund,
  };
}

class Order {
  final String id;
  String invoiceNo;
  final DateTime placedOn;
  final Customer customer;
  final Address address;

  /// Changed only by [OrderStore.setQuantities], before packing.
  List<OrderLine> lines;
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

  /// The pay-by date the customer proposed when ordering on credit from the
  /// store. Kept as placed, even when [credit] is changed.
  final DateTime? creditRequested;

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
    this.creditRequested,
    List<Settlement>? settlements,
    List<ReturnRecord>? returns,
    List<QuantityChange>? quantityChanges,
  }) : returns = returns ?? [],
       quantityChanges = quantityChanges ?? [],
       lineDiscounts = lineDiscounts ?? {},
       settlements = settlements ?? [];

  bool get isCredit => credit != null;

  /// Quantities the admin changed after the order was placed, oldest first.
  List<QuantityChange> quantityChanges;

  /// Quantities can change while the order is placed (not packed, so no
  /// stock has been taken for it) and nothing is paid.
  bool get quantitiesEditable =>
      status == OrderStatus.placed &&
      paymentStatus == PaymentStatus.pending &&
      settlements.isEmpty;

  /// Items taken back after delivery, oldest first.
  List<ReturnRecord> returns;

  bool get hasReturns => returns.isNotEmpty;

  /// Some items returned, the rest kept.
  bool get partlyReturned => hasReturns && status != OrderStatus.returned;

  ReturnRecord? get lastReturn => returns.isEmpty ? null : returns.last;

  /// Units of line [i] returned so far, and still with the customer.
  int returnedQty(int i) => returns.fold(
    0,
    (s, r) =>
        s + r.items.where((x) => x.line == i).fold(0, (t, x) => t + x.qty),
  );
  int keptQty(int i) => lines[i].quantity - returnedQty(i);

  int get returnedUnits => returns.fold(0, (s, r) => s + r.units);

  /// The lines as the customer still has them, for stock: returned units
  /// are back on the shelf already.
  List<OrderLine> get keptLines => [
    for (final (i, l) in lines.indexed)
      if (keptQty(i) > 0)
        OrderLine(
          productId: l.productId,
          name: l.name,
          variant: l.variant,
          sku: l.sku,
          quantity: keptQty(i),
          unitPrice: l.unitPrice,
          imageUrl: l.imageUrl,
          unit: l.unit,
        ),
  ];

  /// What [qty] units of line [i] were sold for: the line's price after
  /// its own discount and its share of the order discount.
  double returnValueOf(int i, int qty) {
    if (qty <= 0) return 0;
    final items = itemsAfterLineDiscounts;
    final share = items <= 0 ? 0.0 : orderDiscountAmount * lineNet(i) / items;
    return roundQar((lineNet(i) - share) / lines[i].quantity * qty);
  }

  double get returnedValue =>
      roundQar(returns.fold<double>(0, (s, r) => s + r.value));
  double get refunded =>
      roundQar(returns.fold<double>(0, (s, r) => s + r.refund));

  /// The total less everything returned: what the sale is now worth.
  double get netTotal {
    final n = roundQar(total - returnedValue);
    return n < 0 ? 0 : n;
  }

  /// What the customer has paid, before any refund: a paid pay-now
  /// order's total, or a credit order's settlements.
  double get amountPaid => isCredit
      ? paid
      : paymentStatus == PaymentStatus.paid ||
            (paymentStatus == PaymentStatus.refunded && hasReturns)
      ? total
      : 0;

  /// A receipt for each payment, oldest first: each settlement of a credit
  /// order, or the whole amount of a paid pay-now order.
  List<PaymentReceipt> get receipts {
    if (isCredit) {
      var sum = 0.0;
      return [
        for (final (i, s) in settlements.indexed)
          () {
            sum = roundQar(sum + s.amount);
            final left = roundQar(netTotal - sum);
            return PaymentReceipt(
              number: '$invoiceNo-R${i + 1}',
              at: s.at,
              amount: s.amount,
              mode: s.mode.label,
              reference: s.reference,
              atDelivery: s.atDelivery,
              lumpSum: s.isLumpSumPart ? s.batchTotal : 0,
              paidToDate: sum,
              balanceAfter: left < 0 ? 0 : left,
              dueBy: left > 0 ? creditDue : null,
            );
          }(),
      ];
    }
    if (amountPaid <= 0) return const [];
    return [
      PaymentReceipt(
        number: '$invoiceNo-R1',
        at: deliveredAt ?? placedOn,
        amount: amountPaid,
        mode: paymentMethod,
        atDelivery: deliveredAt != null,
        paidToDate: amountPaid,
        balanceAfter: 0,
      ),
    ];
  }

  /// Of [amountPaid], what has not been refunded.
  double get netPaid => roundQar(amountPaid - refunded);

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

  /// Left to pay on what the customer kept; nothing on a cancelled or
  /// returned order.
  double get balance {
    if (status.isVoid) return 0;
    final b = roundQar(netTotal - (paid - refunded));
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
  double? storedSubtotal;

  /// Items at full price.
  double get subtotal =>
      storedSubtotal ?? lines.fold<double>(0, (s, l) => s + l.total);

  /// What the discount on line [i] takes off.
  double lineDiscountAmount(int i) =>
      lineDiscounts[i]?.amountOn(lines[i].total, units: lines[i].quantity) ?? 0;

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

  /// Revenue counted in reports: returned items and cancelled or returned
  /// orders excluded.
  double get revenue => status.isVoid ? 0 : netTotal;

  /// Units the customer kept.
  int get keptItemCount => itemCount - returnedUnits;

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
      creditRequested: switch (m['creditRequested']) {
        {'dueDate': final Timestamp t} => t.toDate(),
        _ => null,
      },
      settlements: [
        for (final x in (m['settlements'] as List?) ?? const [])
          Settlement.fromMap(Map<String, dynamic>.from(x as Map)),
      ],
      returns: [
        for (final r in (m['returns'] as List?) ?? const [])
          ReturnRecord.fromMap(Map<String, dynamic>.from(r as Map)),
      ],
      quantityChanges: [
        for (final x in (m['quantityChanges'] as List?) ?? const [])
          if (x is Map) QuantityChange.fromMap(Map<String, dynamic>.from(x)),
      ],
    );
  }

  /// The items, their subtotal, the discounts and total that follow from
  /// them, and the record of quantity changes.
  Map<String, Object?> linesMap() => {
    'lines': [for (final l in lines) l.toMap()],
    'subtotal': subtotal,
    ...discountMap(),
    'quantityChanges': [for (final c in quantityChanges) c.toMap()],
  };

  /// The discount fields, with the amounts they take off and the new total.
  Map<String, Object?> discountMap() => {
    'lineDiscounts': {
      for (final e in lineDiscounts.entries)
        if (e.key < lines.length)
          '${e.key}': e.value.toMap(
            lines[e.key].total,
            units: lines[e.key].quantity,
          ),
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
    if (returns.isNotEmpty) 'returns': [for (final r in returns) r.toMap()],
  };

  /// What taking back [qty] (units per line index) would do: what those
  /// items are worth, what goes back to the customer as money, and whether
  /// nothing would be left with them. A full return also refunds delivery.
  ({double value, double refund, bool full}) returnQuote(Map<int, int> qty) {
    var full = true;
    var value = 0.0;
    for (final (i, _) in lines.indexed) {
      final q = (qty[i] ?? 0).clamp(0, keptQty(i));
      value += returnValueOf(i, q);
      if (keptQty(i) - q > 0) full = false;
    }
    // A full return takes whatever is left, delivery included, so rounding
    // never leaves a few dirhams on the order.
    value = full ? netTotal : roundQar(value);
    final newNet = roundQar(netTotal - value);
    final refund = roundQar(netPaid - newNet);
    return (value: value, refund: refund < 0 ? 0 : refund, full: full);
  }
}

/// A receipt for money received on an order: a payment at delivery, a
/// later credit payment, or a pay-now order paid in full.
class PaymentReceipt {
  const PaymentReceipt({
    required this.number,
    required this.at,
    required this.amount,
    required this.mode,
    required this.paidToDate,
    required this.balanceAfter,
    this.reference = '',
    this.atDelivery = false,
    this.lumpSum = 0,
    this.dueBy,
  });

  /// e.g. POB_000003-R1.
  final String number;
  final DateTime at;
  final double amount;

  /// e.g. Cash, Bank Transfer, Card on Delivery.
  final String mode;
  final String reference;
  final bool atDelivery;

  /// The whole payment, when this is one part of a lump sum; 0 otherwise.
  final double lumpSum;

  /// Received on the order so far, this payment included.
  final double paidToDate;

  /// Still owed after this payment, and by when.
  final double balanceAfter;
  final DateTime? dueBy;
}

/// The line under a credit order's invoice, e.g. "QAR 100.00 paid at
/// delivery. QAR 155.00 on credit, payable by 13 Jan 2027."
String creditNote(Order o, String Function(DateTime) date) {
  final atDelivery = o.settlements
      .where((s) => s.atDelivery)
      .fold<double>(0, (t, s) => t + s.amount);
  final due = o.creditDue;
  return [
    if (atDelivery > 0)
      'QAR ${atDelivery.toStringAsFixed(2)} paid at delivery.',
    'QAR ${o.balance.toStringAsFixed(2)} on credit, payable '
        '${due == null ? '${o.credit?.days ?? 0} days after delivery' : 'by ${date(due)}'}.',
  ].join(' ');
}

/// Some units of one order line, taken back.
class ReturnedItem {
  const ReturnedItem(this.line, this.qty);

  /// Index into the order's lines.
  final int line;
  final int qty;

  Map<String, Object?> toMap() => {'line': line, 'qty': qty};

  static ReturnedItem fromMap(Map<String, dynamic> m) => ReturnedItem(
    ((m['line'] as num?) ?? 0).toInt(),
    ((m['qty'] as num?) ?? 0).toInt(),
  );
}

/// One return on a delivered order: some or all of its items, taken back.
class ReturnRecord {
  const ReturnRecord({
    required this.id,
    required this.at,
    required this.by,
    required this.reason,
    required this.items,
    required this.value,
    required this.refund,
    this.full = false,
  });

  final String id;
  final DateTime at;

  /// The admin's email.
  final String by;
  final String reason;
  final List<ReturnedItem> items;

  /// What the returned items were sold for (after discounts): taken off the
  /// order's total. Includes delivery when it completed a full return.
  final double value;

  /// Of [value], what goes back to the customer as money; the rest just
  /// lowers what they owe.
  final double refund;

  /// Whether this return took back everything left on the order.
  final bool full;

  int get units => items.fold(0, (s, i) => s + i.qty);

  static ReturnRecord fromMap(Map<String, dynamic> m) => ReturnRecord(
    id: '${m['id'] ?? ''}',
    at: _date(m['at']) ?? DateTime.now(),
    by: '${m['by'] ?? ''}',
    reason: '${m['reason'] ?? ''}',
    items: [
      for (final i in (m['items'] as List?) ?? const [])
        ReturnedItem.fromMap(Map<String, dynamic>.from(i as Map)),
    ],
    value: ((m['value'] as num?) ?? 0).toDouble(),
    refund: ((m['refund'] as num?) ?? 0).toDouble(),
    full: m['full'] == true,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'at': Timestamp.fromDate(at),
    'by': by,
    'reason': reason,
    'items': [for (final i in items) i.toMap()],
    'value': value,
    'refund': refund,
    'full': full,
  };
}

/// An order an admin deleted, kept with the reason (`deletedOrders/{id}`).
class DeletedOrder {
  const DeletedOrder(this.order, this.record);
  final Order order;
  final VoidRecord record;

  static DeletedOrder fromMap(String id, Map<String, dynamic> m) =>
      DeletedOrder(
        Order.fromMap(id, m),
        VoidRecord.fromMap(m['deletion']) ??
            VoidRecord(reason: '', at: DateTime(2000), by: ''),
      );
}

/// One change of quantities on an order, e.g. "Basmati Rice (1 kg): 4 → 2".
class QuantityChange {
  const QuantityChange({
    required this.at,
    required this.by,
    required this.text,
  });

  final DateTime at;
  final String by;
  final String text;

  factory QuantityChange.fromMap(Map<String, dynamic> m) => QuantityChange(
    at: _date(m['at']) ?? DateTime.now(),
    by: '${m['by'] ?? ''}',
    text: '${m['text'] ?? ''}',
  );

  Map<String, Object?> toMap() => {
    'at': Timestamp.fromDate(at),
    'by': by,
    'text': text,
  };
}
