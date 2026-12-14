import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'order.dart' show OrderLine;
import 'product.dart' show StockBatch;

/// Money in whole dirhams (1/100 QAR), so totals add up exactly.
int cents(num qar) => (qar * 100).round();

/// One cost on a purchase, under a header the admin names: "Goods",
/// "Logistics", "Customs", anything.
class CostLine {
  const CostLine(this.label, this.amount);
  final String label;
  final double amount;

  Map<String, Object?> toMap() => {'label': label, 'amount': amount};

  factory CostLine.fromMap(Map<String, dynamic> m) =>
      CostLine('${m['label'] ?? ''}', ((m['amount'] as num?) ?? 0).toDouble());
}

/// Sum of [lines], rounded to the dirham.
double sumOf(List<CostLine> lines) =>
    lines.fold<int>(0, (s, l) => s + cents(l.amount)) / 100;

/// A catalog product bought on a purchase. Its quantity is added to the
/// product's stock when the purchase is submitted.
class PurchaseItem {
  const PurchaseItem({
    required this.productId,
    required this.name,
    required this.variant,
    required this.sku,
    required this.quantity,
    required this.unitCost,
    this.batchNumber = '',
    this.expiry,
    this.warehouseId = '',
  });

  /// Where it was put away.
  final String warehouseId;

  /// The supplier's batch (lot) number and its expiry date. Purchases
  /// before batches were recorded have neither.
  final String batchNumber;
  final DateTime? expiry;

  /// The batch these units go into stock as.
  StockBatch? batch(String source, DateTime receivedAt) =>
      batchNumber.isEmpty || expiry == null
      ? null
      : StockBatch(
          number: batchNumber,
          expiry: expiry!,
          qty: quantity,
          receivedAt: receivedAt,
          source: source,
          warehouseId: warehouseId,
        );

  final String productId;
  final String name;

  /// The size bought, e.g. "500 g".
  final String variant;
  final String sku;
  final int quantity;

  /// What one unit cost from the supplier.
  final double unitCost;

  double get amount => cents(unitCost) * quantity / 100;

  Map<String, Object?> toMap() => {
    'productId': productId,
    'name': name,
    'variant': variant,
    'sku': sku,
    'quantity': quantity,
    'unitCost': unitCost,
    if (batchNumber.isNotEmpty) 'batchNumber': batchNumber,
    if (expiry != null) 'expiry': Timestamp.fromDate(expiry!),
    if (warehouseId.isNotEmpty) 'warehouseId': warehouseId,
  };

  factory PurchaseItem.fromMap(Map<String, dynamic> m) => PurchaseItem(
    productId: '${m['productId'] ?? ''}',
    name: '${m['name'] ?? ''}',
    variant: '${m['variant'] ?? ''}',
    sku: '${m['sku'] ?? ''}',
    quantity: ((m['quantity'] as num?) ?? 0).toInt(),
    unitCost: ((m['unitCost'] as num?) ?? 0).toDouble(),
    batchNumber: '${m['batchNumber'] ?? ''}',
    expiry: (m['expiry'] as Timestamp?)?.toDate(),
    warehouseId: '${m['warehouseId'] ?? ''}',
  );

  /// In the shape the stock helper takes (see adjustVariants).
  OrderLine toStockLine() => OrderLine(
    productId: productId,
    name: name,
    variant: variant,
    sku: sku,
    quantity: quantity,
    unitPrice: unitCost,
    imageUrl: '',
  );
}

/// Sum of [items], rounded to the dirham.
double itemsTotal(List<PurchaseItem> items) =>
    items.fold<int>(0, (s, i) => s + cents(i.amount)) / 100;

/// The header products bought count under in profit & loss.
const goodsHeader = 'Goods';

/// What the admin submits. The total must match the cost lines.
class NewPurchase {
  const NewPurchase({
    required this.supplier,
    required this.date,
    required this.lines,
    required this.total,
    this.items = const [],
    this.reference = '',
    this.deliveryNote = '',
    this.notes = '',
  });

  final String supplier;

  /// The supplier's invoice or bill number, if any.
  final String reference;

  /// The supplier's delivery note number, if any.
  final String deliveryNote;

  /// When the goods were bought; decides the profit & loss period.
  final DateTime date;

  /// Catalog products bought; their quantities go into stock.
  final List<PurchaseItem> items;

  /// Other costs, under headers the admin names (logistics, customs, ...).
  final List<CostLine> lines;

  /// The total the admin checked against the supplier's invoice.
  final double total;
  final String notes;

  double get computedTotal =>
      (cents(itemsTotal(items)) + cents(sumOf(lines))) / 100;

  bool get totalMatches => cents(total) == cents(computedTotal);
}

/// A submitted purchase (`purchases/PUR_000001`). Submitted purchases are
/// not edited; a wrong one is deleted and entered again.
class Purchase {
  const Purchase({
    required this.id,
    required this.supplier,
    required this.reference,
    required this.date,
    required this.lines,
    required this.total,
    required this.notes,
    required this.createdBy,
    this.items = const [],
    this.createdAt,
    this.deliveryNote = '',
  });

  final String id;
  final String supplier;
  final String reference;
  final String deliveryNote;
  final DateTime date;
  final List<PurchaseItem> items;
  final List<CostLine> lines;
  final double total;
  final String notes;
  final String createdBy;
  final DateTime? createdAt;

  int get units => items.fold(0, (s, i) => s + i.quantity);

  /// Short description for lists: "3 products · Logistics · Customs".
  String get summary => [
    if (items.isNotEmpty)
      '${items.length} ${items.length == 1 ? 'product' : 'products'}',
    ...lines.map((l) => l.label),
  ].join(' · ');

  factory Purchase.fromMap(String id, Map<String, dynamic> m) => Purchase(
    id: id,
    supplier: '${m['supplier'] ?? ''}',
    reference: '${m['reference'] ?? ''}',
    deliveryNote: '${m['deliveryNote'] ?? ''}',
    date: (m['date'] as Timestamp?)?.toDate() ?? DateTime(2000),
    items: [
      for (final i in (m['items'] as List?) ?? const [])
        PurchaseItem.fromMap(Map<String, dynamic>.from(i as Map)),
    ],
    lines: [
      for (final l in (m['lines'] as List?) ?? const [])
        CostLine.fromMap(Map<String, dynamic>.from(l as Map)),
    ],
    total: ((m['total'] as num?) ?? 0).toDouble(),
    notes: '${m['notes'] ?? ''}',
    createdBy: '${m['createdBy'] ?? ''}',
    createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
  );

  factory Purchase.fromNew(
    String id,
    NewPurchase p, {
    String createdBy = '',
    DateTime? createdAt,
  }) => Purchase(
    id: id,
    supplier: p.supplier,
    reference: p.reference,
    deliveryNote: p.deliveryNote,
    date: p.date,
    items: p.items,
    lines: p.lines,
    total: p.total,
    notes: p.notes,
    createdBy: createdBy,
    createdAt: createdAt,
  );
}

/// PUR + 7 -> PUR_000007.
String purchaseNumber(int seq) => 'PUR_${seq.toString().padLeft(6, '0')}';
