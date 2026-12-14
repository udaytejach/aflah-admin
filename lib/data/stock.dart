import '../models/order.dart';
import '../models/product.dart' show BatchedStock, StockBatch;

/// A product's `variants` after [lines] leave stock ([sign] -1, on packing,
/// or a purchase deleted) or come in ([sign] +1: an order cancelled or
/// returned, or a purchase), and the lines that matched no variant. A line
/// finds its variant by SKU, else by label. Stock never goes below zero.
///
/// Batches follow: stock going out comes from units with no batch first,
/// then [preferSource]'s batches, then the earliest expiry. Stock coming in
/// joins [batches] (one per line, for a purchase), or the earliest batch
/// not yet expired.
({List<Map<String, dynamic>> variants, List<OrderLine> unmatched})
adjustVariants(
  List<Object?> variants,
  Iterable<OrderLine> lines,
  int sign, {
  List<StockBatch?>? batches,
  String preferSource = '',
  DateTime? now,
}) {
  final out = [for (final v in variants) Map<String, dynamic>.from(v as Map)];
  final unmatched = <OrderLine>[];
  for (final (n, l) in lines.indexed) {
    var i = l.sku.isEmpty ? -1 : out.indexWhere((v) => v['sku'] == l.sku);
    if (i < 0) i = out.indexWhere((v) => v['label'] == l.variant);
    if (i < 0) {
      unmatched.add(l);
      continue;
    }
    final v = out[i];
    final stock = BatchedStock(((v['stock'] as num?) ?? 0).toInt(), [
      for (final b in (v['batches'] as List?) ?? const [])
        StockBatch.fromMap(Map<String, dynamic>.from(b as Map)),
    ]);
    if (sign < 0) {
      stock.take(l.quantity, preferSource: preferSource);
    } else {
      stock.put(
        l.quantity,
        batch: batches == null || n >= batches.length ? null : batches[n],
        now: now,
      );
    }
    v['stock'] = stock.stock;
    v['batches'] = [for (final b in stock.batches) b.toMap()];
  }
  return (variants: out, unmatched: unmatched);
}

/// What a save did to stock, worded for the admin; null when it did nothing.
String? stockSummary({
  required String orderId,
  required bool deducted,
  required int units,
  required List<String> skipped,
}) {
  if (units == 0 && skipped.isEmpty) return null;
  final verb = deducted ? 'subtracted from' : 'added back to';
  final head = '$orderId: $units ${units == 1 ? 'unit' : 'units'} $verb stock.';
  if (skipped.isEmpty) return head;
  return '$head Not found in products: ${skipped.join(', ')}.';
}
