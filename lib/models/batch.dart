import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// How a product is counted and sold: by the piece or by the box.
enum SaleUnit {
  piece('Pieces', 'piece', 'pieces'),
  box('Boxes', 'box', 'boxes');

  const SaleUnit(this.label, this.one, this.many);

  /// "Pieces" or "Boxes", for choosing.
  final String label;
  final String one;
  final String many;

  /// e.g. "1 box", "3 pieces".
  String count(int n) => '$n ${n == 1 ? one : many}';

  static SaleUnit parse(Object? v) => v == 'box' ? box : piece;
}

/// Stock received under one batch number, with its expiry date. [qty] is
/// what is left of it; it goes down as orders are packed, earliest expiry
/// first.
class StockBatch {
  StockBatch({
    required this.number,
    required this.expiry,
    required this.qty,
    this.receivedAt,
    this.source = '',
    this.warehouseId = '',
  });

  /// The warehouse it is kept in; empty when not recorded.
  final String warehouseId;

  final String number;
  final DateTime expiry;
  int qty;

  /// When it came in.
  final DateTime? receivedAt;

  /// Where it came from: a purchase number (PUR_000001), or empty when the
  /// admin added it on the product page.
  final String source;

  /// Past its expiry date (usable on the day itself).
  bool isExpired(DateTime now) => _day(expiry).isBefore(_day(now));

  /// Days until it expires (negative once expired, 0 on the day).
  int daysLeft(DateTime now) => _day(expiry).difference(_day(now)).inDays;

  bool sameBatch(StockBatch o) =>
      o.number.trim().toLowerCase() == number.trim().toLowerCase() &&
      _day(o.expiry) == _day(expiry) &&
      o.warehouseId == warehouseId;

  StockBatch copy() => StockBatch(
    number: number,
    expiry: expiry,
    qty: qty,
    receivedAt: receivedAt,
    source: source,
    warehouseId: warehouseId,
  );

  factory StockBatch.fromMap(Map<String, dynamic> m) => StockBatch(
    number: '${m['number'] ?? ''}',
    expiry: (m['expiry'] as Timestamp?)?.toDate() ?? DateTime(2100),
    qty: ((m['qty'] as num?) ?? 0).toInt(),
    receivedAt: (m['receivedAt'] as Timestamp?)?.toDate(),
    source: '${m['source'] ?? ''}',
    warehouseId: '${m['warehouseId'] ?? ''}',
  );

  Map<String, Object?> toMap() => {
    'number': number,
    'expiry': Timestamp.fromDate(_day(expiry)),
    'qty': qty,
    if (receivedAt != null) 'receivedAt': Timestamp.fromDate(receivedAt!),
    if (source.isNotEmpty) 'source': source,
    if (warehouseId.isNotEmpty) 'warehouseId': warehouseId,
  };
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Stock of one size, split into batches. Units with no batch (stock from
/// before batches were recorded) are [unbatched]; they are sold first.
class BatchedStock {
  BatchedStock(this.stock, List<StockBatch> batches)
    : batches = [for (final b in batches) b.copy()];

  int stock;
  final List<StockBatch> batches;

  int get batched => batches.fold(0, (s, b) => s + b.qty);
  int get unbatched => stock - batched < 0 ? 0 : stock - batched;

  /// Earliest expiry first.
  List<StockBatch> get byExpiry =>
      [...batches]..sort((a, b) => a.expiry.compareTo(b.expiry));

  /// Takes [qty] out: units with no batch first, then [preferSource]'s
  /// batches (a purchase being deleted), then the earliest expiry.
  void take(int qty, {String preferSource = ''}) {
    var left = qty;
    void from(StockBatch b) {
      final n = left < b.qty ? left : b.qty;
      b.qty -= n;
      left -= n;
    }

    if (preferSource.isNotEmpty) {
      for (final b in batches.where((b) => b.source == preferSource)) {
        if (left == 0) break;
        from(b);
      }
    }
    final loose = left < unbatched ? left : unbatched;
    left -= loose;
    for (final b in byExpiry) {
      if (left == 0) break;
      from(b);
    }
    batches.removeWhere((b) => b.qty <= 0);
    stock = stock - qty < 0 ? 0 : stock - qty;
  }

  /// Puts [qty] in under [batch] (merged with a batch of the same number and
  /// expiry). Without a batch (stock coming back from an order), it joins
  /// the earliest batch not yet expired, or stays unbatched.
  void put(int qty, {StockBatch? batch, DateTime? now}) {
    stock += qty;
    if (batch != null) {
      final same = batches.where((b) => b.sameBatch(batch)).firstOrNull;
      if (same != null) {
        same.qty += qty;
      } else {
        batches.add(batch.copy()..qty = qty);
      }
      return;
    }
    final today = now ?? DateTime.now();
    final open = byExpiry.where((b) => !b.isExpired(today)).firstOrNull;
    if (open != null) open.qty += qty;
  }
}
