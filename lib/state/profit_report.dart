import '../models/order.dart';
import '../models/purchase.dart';

class MonthRow {
  MonthRow(this.month);
  final DateTime month;
  double revenue = 0;
  double cost = 0;
  double get profit => revenue - cost;
}

class HeaderRow {
  const HeaderRow(this.label, this.amount, this.share);
  final String label;
  final double amount;

  /// Part of all purchase costs, 0–1.
  final double share;
}

/// Revenue from sales against money spent on purchases, for days in
/// [from, to].
///
/// Revenue counts delivered orders (goods handed over, payment collected),
/// dated by the day they were delivered; it includes delivery charges.
/// Costs count purchases by their purchase date.
class ProfitReport {
  ProfitReport({
    required List<Order> orders,
    required List<Purchase> purchases,
    required DateTime from,
    required DateTime to,
  }) : from = DateTime(from.year, from.month, from.day),
       to = DateTime(to.year, to.month, to.day) {
    bool inRange(DateTime d) {
      final day = DateTime(d.year, d.month, d.day);
      return !day.isBefore(this.from) && !day.isAfter(this.to);
    }

    for (final o in orders) {
      if (o.status == OrderStatus.delivered) {
        if (inRange(deliveredOn(o))) sales.add(o);
      } else if (o.status != OrderStatus.cancelled && inRange(o.placedOn)) {
        open.add(o);
      }
    }
    this.purchases.addAll(purchases.where((p) => inRange(p.date)));
  }

  final DateTime from;
  final DateTime to;

  /// Delivered in the period.
  final List<Order> sales = [];

  /// Placed in the period and not yet delivered (nor cancelled).
  final List<Order> open = [];
  final List<Purchase> purchases = [];

  /// When the order was marked delivered; its order date if unknown.
  static DateTime deliveredOn(Order o) {
    for (final e in o.history.reversed) {
      if (e.status == OrderStatus.delivered) return e.at;
    }
    return o.placedOn;
  }

  static double _sum(Iterable<num> xs) =>
      xs.fold<int>(0, (s, x) => s + cents(x)) / 100;

  double get revenue => _sum(sales.map((o) => o.total));
  double get deliveryCharges => _sum(sales.map((o) => o.shipping));
  double get openValue => _sum(open.map((o) => o.total));
  double get cost => _sum(purchases.map((p) => p.total));
  double get profit => (cents(revenue) - cents(cost)) / 100;
  bool get isLoss => profit < 0;

  /// Profit as a part of revenue; null without revenue.
  double? get margin => revenue == 0 ? null : profit / revenue;

  /// Purchase costs by header, largest first. Products bought count as
  /// "Goods". Headers that differ only in case or spacing count together.
  List<HeaderRow> get byHeader {
    final amount = <String, int>{};
    final label = <String, String>{};
    for (final p in purchases) {
      if (p.items.isNotEmpty) {
        final k = goodsHeader.toLowerCase();
        amount[k] = (amount[k] ?? 0) + cents(itemsTotal(p.items));
        label.putIfAbsent(k, () => goodsHeader);
      }
      for (final l in p.lines) {
        final k = l.label.trim().toLowerCase();
        amount[k] = (amount[k] ?? 0) + cents(l.amount);
        label.putIfAbsent(k, () => l.label.trim());
      }
    }
    final all = amount.values.fold<int>(0, (s, a) => s + a);
    return [
      for (final k in amount.keys)
        HeaderRow(label[k]!, amount[k]! / 100, all == 0 ? 0 : amount[k]! / all),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
  }

  /// One row per calendar month in the period, oldest first.
  List<MonthRow> get byMonth {
    final rows = <DateTime, MonthRow>{};
    for (
      var m = DateTime(from.year, from.month);
      !m.isAfter(to);
      m = DateTime(m.year, m.month + 1)
    ) {
      rows[m] = MonthRow(m);
    }
    DateTime key(DateTime d) => DateTime(d.year, d.month);
    for (final o in sales) {
      rows[key(deliveredOn(o))]?.revenue += o.total;
    }
    for (final p in purchases) {
      rows[key(p.date)]?.cost += p.total;
    }
    return rows.values.toList();
  }
}
