import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart';

import '../data/repositories.dart';
import '../models/new_order.dart';
import '../models/order.dart';
import 'credit_report.dart';
import 'auth_store.dart';

/// Live orders placed on the storefront. Listens only while an admin is
/// signed in, since the database refuses everyone else.
/// How the customer pays when an order is delivered.
enum DeliveryPay {
  full('Paid in full'),
  part('Part paid'),
  credit('All on credit');

  const DeliveryPay(this.label);
  final String label;
}

class OrderStore extends ChangeNotifier {
  OrderStore(this.repo, this._auth, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now {
    _auth.addListener(_syncWithAuth);
    _syncWithAuth();
  }

  final OrderRepository repo;
  final AuthStore _auth;
  final DateTime Function() _now;
  final _random = Random();
  StreamSubscription<List<Order>>? _sub;
  StreamSubscription<List<DeletedOrder>>? _deletedSub;
  List<DeletedOrder> _deleted = [];

  /// Orders an admin deleted, with the reason; most recent first.
  List<DeletedOrder> get deleted => List.unmodifiable(_deleted);

  List<Order> _orders = [];
  bool _loading = false;
  String? _error;
  String? _writeError;

  bool get loading => _loading;
  String? get error => _error;

  /// The last failed save, once; shown as a toast.
  String? takeWriteError() {
    final e = _writeError;
    _writeError = null;
    return e;
  }

  String? _notice;

  /// What the last save did to stock, once; shown as a toast.
  String? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  void _syncWithAuth() {
    if (_auth.isSignedIn && _sub == null) {
      _deletedSub = repo.watchDeleted().listen(
        (list) {
          _deleted = list;
          notifyListeners();
        },
        onError: (Object e) =>
            debugPrint('OrderStore: deleted orders unreadable: $e'),
      );
      _loading = true;
      _error = null;
      _sub = repo.watchOrders().listen(
        (list) {
          _orders = list;
          _loading = false;
          _error = null;
          notifyListeners();
        },
        onError: (Object e) {
          debugPrint('OrderStore: could not load orders: $e');
          _loading = false;
          _error = switch (e) {
            FirebaseException(code: 'permission-denied') =>
              'This account may not read orders. Check that it has the '
                  'admin claim (tool/admin_claims) and the latest Firestore '
                  'rules are deployed.',
            _ => 'Could not load orders ($e).',
          };
          notifyListeners();
        },
      );
    } else if (!_auth.isSignedIn && _sub != null) {
      _sub!.cancel();
      _sub = null;
      _deletedSub?.cancel();
      _deletedSub = null;
      _deleted = [];
      _orders = [];
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    _sub?.cancel();
    _deletedSub?.cancel();
    super.dispose();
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

  /// Every return, most recent first, with its order.
  List<(Order, ReturnRecord)> get returns => [
    for (final o in _orders)
      for (final r in o.returns) (o, r),
  ]..sort((a, b) => b.$2.at.compareTo(a.$2.at));

  /// Why nothing more can be returned on [o] now, or null if it can.
  static String? returnBlocked(Order o) => switch (o.status) {
    OrderStatus.delivered =>
      o.keptItemCount <= 0 ? 'Every item is already returned' : null,
    OrderStatus.returned => 'It is already returned',
    OrderStatus.cancelled => 'It is cancelled',
    _ => 'Only delivered orders are returned; cancel it instead',
  };

  /// Takes back [quantities] (units per line index) of a delivered order:
  /// they go back into stock, the order is worth that much less in sales,
  /// profit and what the customer owes, and anything they paid beyond what
  /// they kept is refunded. Once nothing is left with the customer the
  /// order is Returned. Returns an error message, or null when done.
  Future<String?> returnOrder(
    Order o, {
    required Map<int, int> quantities,
    required String reason,
  }) async {
    final blocked = returnBlocked(o);
    if (blocked != null) return blocked;
    final why = reason.trim();
    if (why.length < 3) return 'Give the reason for the return';
    final items = <ReturnedItem>[];
    for (final MapEntry(key: i, value: q) in quantities.entries) {
      if (q <= 0) continue;
      if (i < 0 || i >= o.lines.length) return 'That item is not on the order';
      if (q > o.keptQty(i)) {
        return 'Only ${o.keptQty(i)} of ${o.lines[i].name} can be returned';
      }
      items.add(ReturnedItem(i, q));
    }
    if (items.isEmpty) return 'Choose what is being returned';
    items.sort((a, b) => a.line.compareTo(b.line));
    final quote = o.returnQuote(quantities);
    final at = _clock(o);
    final record = ReturnRecord(
      id: 'R${o.returns.length + 1}',
      at: at,
      by: _auth.email,
      reason: why,
      items: items,
      value: quote.value,
      refund: quote.refund,
      full: quote.full,
    );
    final undo = (o.status, o.paymentStatus, o.history.length);
    o.returns = [...o.returns, record];
    // A partial return is kept in the order's returns, not its status
    // history: the order is still delivered, on the day it was.
    if (quote.full) {
      o.status = OrderStatus.returned;
      o.history.add(StatusEvent(OrderStatus.returned, at, why));
      if (o.refunded > 0) o.paymentStatus = PaymentStatus.refunded;
    }
    notifyListeners();
    try {
      final summary = await repo.saveReturn(o, record);
      if (summary != null) _notice = summary;
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint('OrderStore.returnOrder: $e');
      o.returns = [...o.returns]..removeLast();
      o.status = undo.$1;
      o.paymentStatus = undo.$2;
      o.history.removeRange(undo.$3, o.history.length);
      notifyListeners();
      return 'Could not save the return: $e';
    }
  }

  /// Why [o] can't be deleted, or null if it can.
  static String? deleteBlocked(Order o) => switch (o.status) {
    OrderStatus.delivered => 'It is delivered: return it instead',
    OrderStatus.returned => 'Returned orders stay on record',
    _ => null,
  };

  /// Deletes [o], keeping it in the deleted-orders log with [reason]. Its
  /// stock goes back if it had been taken out. Returns a message for the
  /// admin, and whether it worked.
  Future<(String, bool)> deleteOrder(Order o, {required String reason}) async {
    final blocked = deleteBlocked(o);
    if (blocked != null) return (blocked, false);
    final why = reason.trim();
    if (why.length < 3) return ('Give the reason for deleting it', false);
    try {
      final stock = await repo.deleteOrder(
        o,
        VoidRecord(reason: why, at: _now(), by: _auth.email),
      );
      _orders = [
        for (final x in _orders)
          if (x.id != o.id) x,
      ];
      notifyListeners();
      return ('${o.id} deleted${stock == null ? '' : '. $stock'}', true);
    } catch (e) {
      debugPrint('OrderStore.deleteOrder: $e');
      return ('Could not delete ${o.id}: $e', false);
    }
  }

  int countWhere(OrderStatus s) => _orders.where((o) => o.status == s).length;

  /// A pay-now order is delivered only once its payment has been received;
  /// a credit order is paid later, by its credit date.
  static bool needsPayment(Order o, OrderStatus status) =>
      status == OrderStatus.delivered &&
      !o.isCredit &&
      o.paymentStatus != PaymentStatus.paid;

  /// Moves [o] to [status]. Delivering needs the payment already marked paid,
  /// or [paymentReceived] to confirm it now; returns false when refused.
  bool updateStatus(
    Order o,
    OrderStatus status, {
    String note = '',
    bool paymentReceived = false,
  }) {
    if (o.status == status) return true;
    if (needsPayment(o, status)) {
      if (!paymentReceived) return false;
      o.paymentStatus = PaymentStatus.paid;
    }
    o.status = status;
    o.history.add(StatusEvent(status, _clock(o), note));
    if (status == OrderStatus.cancelled &&
        o.paymentStatus == PaymentStatus.paid) {
      o.paymentStatus = PaymentStatus.refunded;
    }
    _save(o);
    return true;
  }

  /// Hands [o] over to the customer, settling how it is paid in the same
  /// save:
  /// - [DeliveryPay.full]: everything is paid now;
  /// - [DeliveryPay.part]: [paidNow] is paid now and the rest goes on
  ///   credit on [terms];
  /// - [DeliveryPay.credit]: all of it goes on credit on [terms].
  /// Money paid now on a credit order is kept as a settlement marked as paid
  /// at delivery. Returns an error message, or null when delivered.
  String? deliver(
    Order o, {
    required DeliveryPay pay,
    double paidNow = 0,
    SettlementMode mode = SettlementMode.cash,
    CreditTerms? terms,
    String reference = '',
    String note = '',
  }) {
    if (o.status == OrderStatus.delivered) return 'It is already delivered';
    if (o.status.isVoid) return 'The order is ${o.status.label.toLowerCase()}';
    if (o.paymentStatus != PaymentStatus.pending || o.settlements.isNotEmpty) {
      // Already settled one way or another: a plain delivery.
      return updateStatus(o, OrderStatus.delivered, note: note)
          ? null
          : 'Record the payment before delivering';
    }
    final due = o.netTotal;
    final now = _now();
    Settlement paid(double amount) => Settlement(
      id: _newId(),
      amount: amount,
      mode: mode,
      at: now,
      reference: reference.trim(),
      recordedBy: _auth.email,
      atDelivery: true,
    );
    switch (pay) {
      case DeliveryPay.full:
        if (o.isCredit) {
          o.settlements = [paid(due)];
        }
        o.paymentStatus = PaymentStatus.paid;
      case DeliveryPay.part:
        if (terms == null) return 'Choose when the rest is due';
        final a = roundQar(paidNow);
        if (a <= 0) return 'Enter the amount paid now';
        if (a >= due) {
          return 'That covers the whole ${qarText(due)}: choose Paid in full';
        }
        o.credit = terms;
        o.paymentMethod = creditMethod;
        o.settlements = [paid(a)];
      case DeliveryPay.credit:
        if (terms == null) return 'Choose when it is due';
        o.credit = terms;
        o.paymentMethod = creditMethod;
    }
    o.status = OrderStatus.delivered;
    o.history.add(StatusEvent(OrderStatus.delivered, _clock(o), note.trim()));
    notifyListeners();
    repo
        .saveOrder(o, withPayment: true)
        .then((summary) {
          if (summary == null) return;
          _notice = summary;
          notifyListeners();
        })
        .catchError((Object e) {
          debugPrint('OrderStore: could not deliver ${o.id}: $e');
          _writeError = 'Could not save order ${o.id}: $e';
          notifyListeners();
        });
    return null;
  }

  /// Returns how many orders changed; unpaid orders are not delivered.
  int bulkUpdateStatus(Iterable<String> ids, OrderStatus status) {
    final set = ids.toSet();
    var n = 0;
    for (final o in _orders.where((o) => set.contains(o.id))) {
      if (o.status != status && updateStatus(o, status, note: 'Bulk update')) {
        n++;
      }
    }
    return n;
  }

  void setPaymentStatus(Order o, PaymentStatus s) {
    o.paymentStatus = s;
    _save(o);
  }

  void setNote(Order o, String note) {
    o.internalNote = note;
    _save(o);
  }

  /// Places an order on a customer's behalf; returns its number. Throws
  /// [OrderCreateFailure] with a message for the admin.
  Future<String> createOrder(NewAdminOrder o) => repo.createOrder(o);

  /// The customer's saved addresses, to deliver an admin order to.
  Future<List<DeliveryAddress>> addresses(String uid) => repo.addresses(uid);

  /// Sets the order's discounts: per line (by index) and on the whole
  /// order. Refused (false) once it is paid, delivered or cancelled.
  bool setDiscounts(
    Order o, {
    required Map<int, Discount> lines,
    required Discount? order,
  }) {
    if (!o.discountEditable) return false;
    o.lineDiscounts = {
      for (final e in lines.entries)
        if (e.key >= 0 && e.key < o.lines.length && e.value.value > 0)
          e.key: e.value,
    };
    o.orderDiscount = (order?.value ?? 0) > 0 ? order : null;
    notifyListeners();
    repo.saveDiscounts(o).catchError((Object e) {
      debugPrint('OrderStore: could not save discounts on ${o.id}: $e');
      _writeError = 'Could not save the discount on ${o.id}: $e';
      notifyListeners();
    });
    return true;
  }

  /// Changes item quantities: [quantities] maps a line index to its new
  /// quantity, and 0 removes the line. Only while [Order.quantitiesEditable];
  /// at least one item must stay. Discounts follow their items, delivery
  /// stays as placed. Returns an error message, or null when saved.
  String? setQuantities(Order o, Map<int, int> quantities) {
    if (!o.quantitiesEditable) {
      return 'Quantities can change only while the order is placed and '
          'unpaid. Move it back to Placed first.';
    }
    final kept = <OrderLine>[];
    final discounts = <int, Discount>{};
    final changes = <String>[];
    for (final (i, l) in o.lines.indexed) {
      final q = quantities[i] ?? l.quantity;
      if (q < 0) return 'Quantities can\'t be negative';
      if (q != l.quantity) {
        changes.add(
          '${l.name} (${l.variant}): ${l.quantity} → '
          '${q == 0 ? 'removed' : q}',
        );
      }
      if (q == 0) continue;
      if (o.lineDiscounts[i] case final d?) discounts[kept.length] = d;
      kept.add(l.withQuantity(q));
    }
    if (kept.isEmpty) {
      return 'Keep at least one item, or cancel the order instead';
    }
    if (changes.isEmpty) return 'Nothing changed';
    o.lines = kept;
    o.lineDiscounts = discounts;
    o.storedSubtotal = roundQar(kept.fold(0.0, (s, l) => s + l.total));
    o.quantityChanges = [
      ...o.quantityChanges,
      QuantityChange(at: _now(), by: _auth.email, text: changes.join('; ')),
    ];
    notifyListeners();
    repo.saveLines(o).catchError((Object e) {
      debugPrint('OrderStore: could not save quantities on ${o.id}: $e');
      _writeError = 'Could not save the quantities on ${o.id}: $e';
      notifyListeners();
    });
    return null;
  }

  /// Why the payment type can't change now, or null if it can.
  static String? creditLocked(Order o, {required bool toCredit}) {
    if (o.status.isVoid) {
      return 'The order is ${o.status.label.toLowerCase()}';
    }
    if (o.paymentStatus != PaymentStatus.pending) {
      return 'The order is already ${o.paymentStatus.label.toLowerCase()}';
    }
    if (!toCredit && o.settlements.isNotEmpty) {
      return 'Payments are recorded against it';
    }
    if (!toCredit && o.status == OrderStatus.delivered) {
      return 'It was delivered on credit';
    }
    return null;
  }

  /// Makes [o] a credit order on [terms], or pay now ([payNowMethod]) when
  /// [terms] is null. Returns an error message, or null when done.
  String? setPaymentTerms(
    Order o,
    CreditTerms? terms, {
    String payNowMethod = 'Cash on Delivery',
  }) {
    final locked = creditLocked(o, toCredit: terms != null);
    if (locked != null) return locked;
    o.credit = terms;
    o.paymentMethod = terms == null ? payNowMethod : creditMethod;
    _savePayment(o);
    return null;
  }

  /// Records money received against a credit order. Partial amounts are
  /// fine; once nothing is left the order is paid. Returns an error message,
  /// or null when recorded.
  String? recordSettlement(
    Order o, {
    required double amount,
    required SettlementMode mode,
    required DateTime at,
    String reference = '',
  }) {
    if (!o.isCredit) return 'Only credit orders take settlements';
    if (o.status.isVoid) {
      return 'The order is ${o.status.label.toLowerCase()}';
    }
    final a = roundQar(amount);
    if (a <= 0) return 'Enter an amount above 0';
    if (a > o.balance) return 'More than the ${qarText(o.balance)} left to pay';
    o.settlements = [
      ...o.settlements,
      Settlement(
        // Unique even if two are recorded in the same instant.
        id: _newId(),
        amount: a,
        mode: mode,
        at: at,
        reference: reference.trim(),
        recordedBy: _auth.email,
      ),
    ];
    o.paymentStatus = o.balance == 0
        ? PaymentStatus.paid
        : PaymentStatus.pending;
    _savePayment(o);
    return null;
  }

  // On the web 1 << 32 wraps to 0, so stay within 31 bits.
  String _newId() =>
      '${_now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff)}';

  /// Records one payment from an account (a customer or business) that
  /// covers several of its delivered credit orders: the earliest credit
  /// date is paid first. Each order gets its part as a settlement, sharing
  /// the payment's id. Returns an error message, or what each order
  /// received.
  (String?, List<(Order, double)>) recordAccountPayment(
    String account, {
    required double amount,
    required SettlementMode mode,
    required DateTime at,
    String reference = '',
  }) {
    final a = roundQar(amount);
    if (a <= 0) return ('Enter an amount above 0', const []);
    final mine = [
      for (final o in _orders)
        if (accountKey(o) == account) o,
    ];
    final owed = roundQar(mine.fold<double>(0, (s, o) => s + o.outstanding));
    if (owed == 0) return ('Nothing is outstanding on this account', const []);
    if (a > owed) {
      return ('More than the ${qarText(owed)} outstanding', const []);
    }
    final parts = allocatePayment(mine, a);
    final batch = _newId();
    for (final (o, part) in parts) {
      o.settlements = [
        ...o.settlements,
        Settlement(
          id: '$batch-${o.id}',
          amount: part,
          mode: mode,
          at: at,
          reference: reference.trim(),
          recordedBy: _auth.email,
          batchId: batch,
          batchTotal: a,
        ),
      ];
      o.paymentStatus = o.balance == 0
          ? PaymentStatus.paid
          : PaymentStatus.pending;
    }
    final changed = [for (final (o, _) in parts) o];
    notifyListeners();
    repo.savePayments(changed).catchError((Object e) {
      debugPrint('OrderStore: could not save account payment: $e');
      _writeError = 'Could not save the payment: $e';
      notifyListeners();
    });
    return (null, parts);
  }

  /// Every part of the lump sum [batchId], with its order.
  List<(Order, Settlement)> lumpSumParts(String batchId) => [
    for (final o in _orders)
      for (final x in o.settlements)
        if (x.batchId == batchId) (o, x),
  ];

  /// Takes back a settlement recorded by mistake. A part of a lump sum
  /// takes the whole lump sum back, from every order it paid.
  bool removeSettlement(Order o, String id) {
    if (o.status.isVoid) return false;
    final x = o.settlements.where((x) => x.id == id).firstOrNull;
    if (x == null) return false;
    final affected = x.isLumpSumPart
        ? {
            for (final (other, _) in lumpSumParts(x.batchId))
              if (!other.status.isVoid) other,
            o,
          }
        : {o};
    for (final other in affected) {
      other.settlements = [
        for (final y in other.settlements)
          if (y.id != id && (!x.isLumpSumPart || y.batchId != x.batchId)) y,
      ];
      other.paymentStatus = other.balance == 0
          ? PaymentStatus.paid
          : PaymentStatus.pending;
    }
    if (affected.length == 1) {
      _savePayment(o);
    } else {
      notifyListeners();
      repo.savePayments(affected.toList()).catchError((Object e) {
        debugPrint('OrderStore: could not remove the payment: $e');
        _writeError = 'Could not remove the payment: $e';
        notifyListeners();
      });
    }
    return true;
  }

  void _savePayment(Order o) {
    notifyListeners();
    repo.savePayment(o).catchError((Object e) {
      debugPrint('OrderStore: could not save payment on ${o.id}: $e');
      _writeError = 'Could not save the payment on ${o.id}: $e';
      notifyListeners();
    });
  }

  /// For an order packed before stock tracking: subtracts its quantities
  /// now. Saving reconciles stock with the status, so a plain save does it.
  void deductStock(Order o) {
    if (o.shouldDeductStock && !o.stockDeducted) _save(o);
  }

  /// Shows the change straight away; a failed save is reported as a toast.
  void _save(Order o) {
    notifyListeners();
    repo
        .saveOrder(o)
        .then((summary) {
          if (summary == null) return;
          _notice = summary;
          notifyListeners();
        })
        .catchError((Object e) {
          debugPrint('OrderStore: could not save order ${o.id}: $e');
          _writeError = 'Could not save order ${o.id}: $e';
          notifyListeners();
        });
  }

  /// Events are never earlier than the last one.
  DateTime _clock(Order o) {
    final now = _now();
    final last = o.history.last.at;
    return now.isAfter(last) ? now : last.add(const Duration(minutes: 5));
  }

  DateTime get today => _now();
}

/// e.g. "QAR 12.50", without the theme import.
String qarText(double v) => 'QAR ${v.toStringAsFixed(2)}';
