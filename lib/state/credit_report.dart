import '../models/order.dart';

/// Key for the account an order belongs to: its uid, or the email for
/// orders without one.
String accountKey(Order o) =>
    o.uid.isNotEmpty ? o.uid : 'email:${o.customer.email.toLowerCase()}';

/// What one customer or business owes.
class AccountBalance {
  AccountBalance(this.key, this.customer);

  final String key;
  final Customer customer;

  /// Delivered credit orders with something left to pay, earliest due
  /// first.
  final orders = <Order>[];

  double outstanding = 0;
  double overdue = 0;

  DateTime? get nextDue => orders.isEmpty ? null : orders.first.creditDue;

  String get displayName =>
      customer.isBusiness && customer.businessName.isNotEmpty
      ? customer.businessName
      : customer.name;
}

int _byDue(Order a, Order b) {
  final da = a.creditDue, db = b.creditDue;
  if (da == null || db == null) return da == null ? 1 : -1;
  final c = da.compareTo(db);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Delivered credit orders that still owe money: the credit alerts.
/// Earliest credit date first, so the most overdue are at the top.
List<Order> creditAlerts(Iterable<Order> orders) => [
  for (final o in orders)
    if (o.outstanding > 0) o,
]..sort(_byDue);

/// Every account that owes money, largest overdue amount first, then
/// largest outstanding.
List<AccountBalance> accountBalances(Iterable<Order> orders, DateTime now) {
  final byKey = <String, AccountBalance>{};
  for (final o in creditAlerts(orders)) {
    final a = byKey[accountKey(o)] ??= AccountBalance(
      accountKey(o),
      o.customer,
    );
    a.orders.add(o);
    a.outstanding += o.outstanding;
    if (o.isOverdue(now)) a.overdue += o.outstanding;
  }
  for (final a in byKey.values) {
    a.outstanding = roundQar(a.outstanding);
    a.overdue = roundQar(a.overdue);
  }
  return byKey.values.toList()..sort((a, b) {
    final c = b.overdue.compareTo(a.overdue);
    return c != 0 ? c : b.outstanding.compareTo(a.outstanding);
  });
}

/// One account's orders and payments over a period.
class Statement {
  Statement({
    required this.from,
    required this.to,
    required this.orders,
    required this.allOrders,
  });

  final DateTime from;
  final DateTime to;

  /// Orders placed in the period, oldest first.
  final List<Order> orders;

  /// Every order of the account, for the overall balance.
  final List<Order> allOrders;

  /// Orders billed in the period (cancelled ones excluded).
  double get billed => roundQar(
    orders
        .where((o) => !o.status.isVoid)
        .fold<double>(0, (s, o) => s + o.netTotal),
  );

  double get paidInPeriod =>
      roundQar(settlements.fold<double>(0, (s, x) => s + x.$2.amount));

  /// Outstanding on the period's orders.
  double get outstanding =>
      roundQar(orders.fold<double>(0, (s, o) => s + o.outstanding));

  /// Outstanding on all the account's orders, whenever placed.
  double get overallOutstanding =>
      roundQar(allOrders.fold<double>(0, (s, o) => s + o.outstanding));

  double overallOverdue(DateTime now) => roundQar(
    allOrders
        .where((o) => o.isOverdue(now))
        .fold<double>(0, (s, o) => s + o.outstanding),
  );

  /// Payments received in the period, on any of the account's orders,
  /// oldest first.
  List<(Order, Settlement)> get settlements {
    final end = to.add(const Duration(days: 1));
    return [
      for (final o in allOrders)
        for (final x in o.settlements)
          if (!x.at.isBefore(from) && x.at.isBefore(end)) (o, x),
    ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
  }

  /// Refunds owed on returns made in the period, oldest first.
  List<(Order, ReturnRecord)> get refunds {
    final end = to.add(const Duration(days: 1));
    return [
      for (final o in allOrders)
        for (final r in o.returns)
          if (r.refund > 0 && !r.at.isBefore(from) && r.at.isBefore(end))
            (o, r),
    ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
  }

  double get refundedInPeriod =>
      roundQar(refunds.fold<double>(0, (s, x) => s + x.$2.refund));

  /// [from] and [to] are whole days; [to] is included.
  static Statement build(
    Iterable<Order> orders,
    String key, {
    required DateTime from,
    required DateTime to,
  }) {
    final mine = [
      for (final o in orders)
        if (accountKey(o) == key) o,
    ]..sort((a, b) => a.placedOn.compareTo(b.placedOn));
    final end = to.add(const Duration(days: 1));
    return Statement(
      from: from,
      to: to,
      allOrders: mine,
      orders: [
        for (final o in mine)
          if (!o.placedOn.isBefore(from) && o.placedOn.isBefore(end)) o,
      ],
    );
  }
}

/// How a lump sum of [amount] pays off an account's [orders]: the earliest
/// credit date first, each paid in full before the next. The last order
/// reached may be paid in part. Orders with nothing outstanding are
/// skipped; any amount above the total outstanding is left unallocated.
List<(Order, double)> allocatePayment(Iterable<Order> orders, double amount) {
  var left = roundQar(amount);
  final out = <(Order, double)>[];
  for (final o in creditAlerts(orders)) {
    if (left <= 0) break;
    final part = roundQar(left < o.outstanding ? left : o.outstanding);
    out.add((o, part));
    left = roundQar(left - part);
  }
  return out;
}
