import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart';

import '../data/repositories.dart';
import '../models/new_order.dart';
import '../models/order.dart';
import 'auth_store.dart';

/// Live orders placed on the storefront. Listens only while an admin is
/// signed in, since the database refuses everyone else.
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
              'This account may not read orders. Check that its users/{uid} '
                  "profile has role 'admin' and the latest Firestore rules "
                  'are deployed.',
            _ => 'Could not load orders ($e).',
          };
          notifyListeners();
        },
      );
    } else if (!_auth.isSignedIn && _sub != null) {
      _sub!.cancel();
      _sub = null;
      _orders = [];
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_syncWithAuth);
    _sub?.cancel();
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

  /// Why the payment type can't change now, or null if it can.
  static String? creditLocked(Order o, {required bool toCredit}) {
    if (o.status == OrderStatus.cancelled) return 'The order is cancelled';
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
    if (o.status == OrderStatus.cancelled) return 'The order is cancelled';
    final a = roundQar(amount);
    if (a <= 0) return 'Enter an amount above 0';
    if (a > o.balance) return 'More than the ${qarText(o.balance)} left to pay';
    o.settlements = [
      ...o.settlements,
      Settlement(
        // Unique even if two are recorded in the same instant.
        id: '${_now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}',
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

  /// Takes back a settlement recorded by mistake.
  bool removeSettlement(Order o, String id) {
    if (o.status == OrderStatus.cancelled) return false;
    final before = o.settlements.length;
    o.settlements = [
      for (final x in o.settlements)
        if (x.id != id) x,
    ];
    if (o.settlements.length == before) return false;
    o.paymentStatus = o.balance == 0
        ? PaymentStatus.paid
        : PaymentStatus.pending;
    _savePayment(o);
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
