import '../models/order.dart';
import 'catalog_store.dart';

class ReportRow {
  final String label;
  final int orders;
  final int units;
  final double revenue;
  const ReportRow(this.label, this.orders, this.units, this.revenue);
}

class DayPoint {
  final DateTime day;
  final int orders;
  final double revenue;
  const DayPoint(this.day, this.orders, this.revenue);
}

/// Sales figures for orders placed in [from, to] (inclusive, by day).
class SalesReport {
  final DateTime from;
  final DateTime to;
  final List<Order> orders; // all orders in range, incl. cancelled
  final CatalogStore catalog;

  SalesReport({
    required List<Order> allOrders,
    required DateTime from,
    required DateTime to,
    required this.catalog,
  }) : from = DateTime(from.year, from.month, from.day),
       to = DateTime(to.year, to.month, to.day),
       orders = allOrders.where((o) {
         final d = DateTime(o.placedOn.year, o.placedOn.month, o.placedOn.day);
         return !d.isBefore(DateTime(from.year, from.month, from.day)) &&
             !d.isAfter(DateTime(to.year, to.month, to.day));
       }).toList();

  List<Order> get valid => orders.where((o) => !o.status.isVoid).toList();

  int get orderCount => valid.length;
  int get cancelledCount => orders.length - valid.length;
  double get grossSales => valid.fold(0, (s, o) => s + o.netTotal);
  double get deliveryFees => valid.fold(0, (s, o) => s + o.shipping);
  double get netSales => grossSales - deliveryFees;
  int get unitsSold => valid.fold(0, (s, o) => s + o.keptItemCount);
  double get averageOrderValue => orderCount == 0 ? 0 : grossSales / orderCount;
  int get uniqueCustomers => valid.map((o) => o.customer.email).toSet().length;
  double get pendingCollection => valid
      .where((o) => o.paymentStatus == PaymentStatus.pending)
      .fold(0, (s, o) => s + o.balance);

  List<DayPoint> get daily {
    final map = <DateTime, (int, double)>{};
    for (
      var d = from;
      !d.isAfter(to);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      map[d] = (0, 0);
    }
    for (final o in valid) {
      final d = DateTime(o.placedOn.year, o.placedOn.month, o.placedOn.day);
      final cur = map[d] ?? (0, 0);
      map[d] = (cur.$1 + 1, cur.$2 + o.netTotal);
    }
    return [
      for (final e in map.entries) DayPoint(e.key, e.value.$1, e.value.$2),
    ];
  }

  List<ReportRow> _group(String Function(OrderLine) key) {
    final orders = <String, Set<String>>{};
    final units = <String, int>{};
    final revenue = <String, double>{};
    for (final o in valid) {
      for (final (i, l) in o.lines.indexed) {
        final kept = o.keptQty(i);
        if (kept <= 0) continue; // all returned
        final k = key(l);
        (orders[k] ??= {}).add(o.id);
        units[k] = (units[k] ?? 0) + kept;
        // After the line's own discount; an order discount isn't split
        // between products. Returned units are left out.
        revenue[k] = (revenue[k] ?? 0) + o.lineNet(i) * kept / l.quantity;
      }
    }
    final rows = [
      for (final k in revenue.keys)
        ReportRow(k, orders[k]!.length, units[k]!, revenue[k]!),
    ];
    rows.sort((a, b) => b.revenue.compareTo(a.revenue));
    return rows;
  }

  /// Product revenue (excl. delivery) by category.
  List<ReportRow> get byCategory => _group((l) {
    final p = catalog.productById(l.productId);
    return p == null ? 'Discontinued' : catalog.categoryName(p.categoryId);
  });

  List<ReportRow> get byProduct => _group((l) => l.name);

  List<ReportRow> _groupOrders(String Function(Order) key) {
    final count = <String, int>{};
    final units = <String, int>{};
    final revenue = <String, double>{};
    for (final o in valid) {
      final k = key(o);
      count[k] = (count[k] ?? 0) + 1;
      units[k] = (units[k] ?? 0) + o.keptItemCount;
      revenue[k] = (revenue[k] ?? 0) + o.netTotal;
    }
    final rows = [
      for (final k in count.keys)
        ReportRow(k, count[k]!, units[k]!, revenue[k]!),
    ];
    rows.sort((a, b) => b.revenue.compareTo(a.revenue));
    return rows;
  }

  List<ReportRow> get byPayment => _groupOrders((o) => o.paymentMethod);
  List<ReportRow> get byArea => _groupOrders((o) => o.address.area);
  List<ReportRow> get byCustomer => _groupOrders((o) => o.customer.name);
  List<ReportRow> get byDelivery => _groupOrders((o) => o.deliveryMethod);

  Map<OrderStatus, int> get statusCounts => {
    for (final s in OrderStatus.values)
      s: orders.where((o) => o.status == s).length,
  };
}
