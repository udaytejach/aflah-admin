import 'package:flutter/foundation.dart';

import '../data/repositories.dart';
import '../data/seed_orders.dart';
import '../models/order.dart';
import '../models/product.dart';

class OrderStore extends ChangeNotifier {
  final OrderRepository repo;
  OrderStore(this.repo);

  List<Order> _orders = [];

  void loadSeed(List<Product> catalog) {
    _orders = seedOrders(catalog);
  }

  /// Newest first.
  List<Order> get orders => List.unmodifiable(_orders);

  Order? byId(String id) {
    for (final o in _orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  int get openCount => _orders.where((o) => o.status.isOpen).length;

  int countWhere(OrderStatus s) => _orders.where((o) => o.status == s).length;

  void updateStatus(Order o, OrderStatus status, {String note = ''}) {
    if (o.status == status) return;
    o.status = status;
    o.history.add(StatusEvent(status, _clock(o), note));
    if (status == OrderStatus.delivered &&
        o.paymentStatus == PaymentStatus.pending) {
      o.paymentStatus = PaymentStatus.paid; // cash / card collected
    }
    if (status == OrderStatus.cancelled &&
        o.paymentStatus == PaymentStatus.paid) {
      o.paymentStatus = PaymentStatus.refunded;
    }
    repo.saveOrder(o);
    notifyListeners();
  }

  void bulkUpdateStatus(Iterable<String> ids, OrderStatus status) {
    final set = ids.toSet();
    for (final o in _orders.where((o) => set.contains(o.id))) {
      updateStatus(o, status, note: 'Bulk update');
    }
  }

  void setPaymentStatus(Order o, PaymentStatus s) {
    o.paymentStatus = s;
    repo.saveOrder(o);
    notifyListeners();
  }

  void setNote(Order o, String note) {
    o.internalNote = note;
    repo.saveOrder(o);
    notifyListeners();
  }

  /// Events must never be earlier than the last one, even though seed data
  /// lives on the prototype's reference date.
  DateTime _clock(Order o) {
    final now = DateTime.now();
    final last = o.history.last.at;
    return now.isAfter(last) ? now : last.add(const Duration(minutes: 5));
  }

  DateTime get today => referenceNow;
}
