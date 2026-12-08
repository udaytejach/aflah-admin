import '../models/order.dart';

/// A product's `variants` after [lines] leave stock ([sign] -1, on delivery)
/// or come back ([sign] +1, when a delivered order is moved back or
/// cancelled), and the lines that matched no variant. A line finds its
/// variant by SKU, else by label. Stock never goes below zero.
({List<Map<String, dynamic>> variants, List<OrderLine> unmatched})
adjustVariants(List<Object?> variants, Iterable<OrderLine> lines, int sign) {
  final out = [for (final v in variants) Map<String, dynamic>.from(v as Map)];
  final unmatched = <OrderLine>[];
  for (final l in lines) {
    var i = l.sku.isEmpty ? -1 : out.indexWhere((v) => v['sku'] == l.sku);
    if (i < 0) i = out.indexWhere((v) => v['label'] == l.variant);
    if (i < 0) {
      unmatched.add(l);
      continue;
    }
    final stock = ((out[i]['stock'] as num?) ?? 0).toInt() + sign * l.quantity;
    out[i]['stock'] = stock < 0 ? 0 : stock;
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
