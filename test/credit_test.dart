import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/credit_report.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 12, 10, 9);

Order order(
  String id, {
  String uid = 'b1',
  double total = 500,
  String status = 'delivered',
  DateTime? placed,
  DateTime? delivered,
  Map<String, Object?>? credit = const {'days': 30},
}) => Order.fromMap(id, {
  'uid': uid,
  'customer': {
    'name': 'Khalid',
    'email': '$uid@x.qa',
    'phone': '+974 5000 0000',
    'type': 'business',
    'businessName': 'Pearl Bakery',
  },
  'status': status,
  'createdAt': Timestamp.fromDate(placed ?? DateTime(2026, 11, 1)),
  'history': [
    {
      'status': 'placed',
      'at': Timestamp.fromDate(placed ?? DateTime(2026, 11, 1)),
    },
    if (delivered != null)
      {'status': 'delivered', 'at': Timestamp.fromDate(delivered)},
  ],
  'lines': [
    {'name': 'Flour', 'variant': '25 kg', 'quantity': 1, 'unitPrice': total},
  ],
  'subtotal': total,
  'shipping': 0,
  'paymentMethod': credit == null ? 'Cash on Delivery' : 'Credit',
  'credit': credit,
});

Future<(OrderStore, MemoryOrderRepository)> storeWith(List<Order> o) async {
  final auth = AuthStore(MemoryAuthBackend());
  await auth.signIn(AuthStore.placeholderEmail, AuthStore.placeholderPassword);
  final repo = MemoryOrderRepository(o);
  final store = OrderStore(repo, auth, clock: () => today);
  await Future<void>.delayed(Duration.zero);
  return (store, repo);
}

void main() {
  test('credit date counts from delivery, or is a fixed date', () {
    final days = order('A', delivered: DateTime(2026, 11, 3, 16));
    expect(days.creditDue, DateTime(2026, 12, 3));
    expect(days.daysOverdue(today), 7);
    expect(days.isOverdue(today), isTrue);

    final fixed = order(
      'B',
      delivered: DateTime(2026, 11, 3),
      credit: {'dueDate': Timestamp.fromDate(DateTime(2027, 1, 15))},
    );
    expect(fixed.creditDue, DateTime(2027, 1, 15));
    expect(fixed.isOverdue(today), isFalse);

    final packed = order('C', status: 'packed');
    expect(packed.creditDue, isNull);
    expect(packed.outstanding, 0, reason: 'owed once delivered');
    expect(packed.balance, 500);
  });

  test('credit orders are delivered without payment first', () {
    final credit = order('A', status: 'outForDelivery');
    final payNow = order('B', status: 'outForDelivery', credit: null);
    expect(OrderStore.needsPayment(credit, OrderStatus.delivered), isFalse);
    expect(OrderStore.needsPayment(payNow, OrderStatus.delivered), isTrue);
  });

  test('partial and full settlements', () async {
    final o = order('A', delivered: DateTime(2026, 11, 3));
    final (store, repo) = await storeWith([o]);

    expect(
      store.recordSettlement(
        o,
        amount: 600,
        mode: SettlementMode.cash,
        at: today,
      ),
      contains('More than'),
    );
    expect(
      store.recordSettlement(
        o,
        amount: 0,
        mode: SettlementMode.cash,
        at: today,
      ),
      isNotNull,
    );

    expect(
      store.recordSettlement(
        o,
        amount: 150.255,
        mode: SettlementMode.bankTransfer,
        at: today,
        reference: ' TRX-1 ',
      ),
      isNull,
    );
    expect(o.paid, 150.26);
    expect(o.outstanding, 349.74);
    expect(o.paymentStatus, PaymentStatus.pending);
    expect(o.paymentLabel, 'Partly paid');
    expect(o.settlements.single.reference, 'TRX-1');
    expect(o.settlements.single.recordedBy, AuthStore.placeholderEmail);
    expect(o.discountEditable, isFalse, reason: 'locked once paid in part');

    expect(
      store.recordSettlement(
        o,
        amount: 349.74,
        mode: SettlementMode.cash,
        at: today,
      ),
      isNull,
    );
    expect(o.outstanding, 0);
    expect(o.paymentStatus, PaymentStatus.paid);
    expect(repo.paymentsSaved, ['A', 'A']);

    // A payment recorded by mistake can be removed
    expect(store.removeSettlement(o, o.settlements.last.id), isTrue);
    expect(o.outstanding, 349.74);
    expect(o.paymentStatus, PaymentStatus.pending);

    // Pay-now orders take no settlements
    final payNow = order('B', credit: null);
    expect(
      store.recordSettlement(
        payNow,
        amount: 10,
        mode: SettlementMode.cash,
        at: today,
      ),
      isNotNull,
    );
  });

  test('switching between pay now and credit', () async {
    final o = order('A', status: 'placed', credit: null);
    final (store, _) = await storeWith([o]);
    expect(store.setPaymentTerms(o, const CreditTerms.days(45)), isNull);
    expect(o.isCredit, isTrue);
    expect(o.paymentMethod, creditMethod);
    expect(o.paymentMap()['credit'], {'days': 45});

    expect(
      store.setPaymentTerms(o, null, payNowMethod: 'Card on Delivery'),
      isNull,
    );
    expect(o.isCredit, isFalse);
    expect(o.paymentMethod, 'Card on Delivery');
    expect(o.paymentMap()['credit'], isNull);

    // Delivered on credit: it stays credit, though the terms can change
    final d = order('B', delivered: DateTime(2026, 11, 3));
    expect(store.setPaymentTerms(d, null), isNotNull);
    expect(store.setPaymentTerms(d, const CreditTerms.days(45)), isNull);
    expect(d.creditDue, DateTime(2026, 12, 18));
  });

  test('outstanding by account and credit alerts', () {
    final orders = [
      order('A', delivered: DateTime(2026, 11, 3)), // overdue 500
      order('B', total: 200, delivered: DateTime(2026, 12, 1)), // due 31 Dec
      order('C', uid: 'c1', total: 90, delivered: DateTime(2026, 11, 20)),
      order('D', status: 'packed'), // not owed yet
      order('E', credit: null), // pay now
      order('F', status: 'cancelled', delivered: DateTime(2026, 11, 1)),
    ];
    final alerts = creditAlerts(orders);
    expect(alerts.map((o) => o.id), ['A', 'C', 'B']);

    final accounts = accountBalances(orders, today);
    expect(accounts.length, 2);
    expect(accounts.first.key, 'b1');
    expect(accounts.first.outstanding, 700);
    expect(accounts.first.overdue, 500);
    expect(accounts.first.displayName, 'Pearl Bakery');
    expect(accounts.first.nextDue, DateTime(2026, 12, 3));
    expect(accounts.last.outstanding, 90);
    expect(accounts.last.overdue, 0, reason: 'due 20 Dec');
  });

  test('statement of account over a period', () async {
    final a = order(
      'A',
      placed: DateTime(2026, 10, 5),
      delivered: DateTime(2026, 10, 6),
    );
    final b = order(
      'B',
      total: 200,
      placed: DateTime(2026, 11, 20),
      delivered: DateTime(2026, 11, 21),
    );
    final c = order(
      'C',
      total: 50,
      placed: DateTime(2026, 12, 9),
      credit: null,
    );
    final other = order('X', uid: 'c1', placed: DateTime(2026, 11, 25));
    final (store, _) = await storeWith([a, b, c, other]);
    store.recordSettlement(
      a,
      amount: 100,
      mode: SettlementMode.cash,
      at: DateTime(2026, 11, 28),
    );
    store.recordSettlement(
      b,
      amount: 50,
      mode: SettlementMode.bankTransfer,
      at: DateTime(2026, 12, 2),
    );

    final s = Statement.build(
      [a, b, c, other],
      'b1',
      from: DateTime(2026, 11, 10),
      to: DateTime(2026, 12, 10),
    );
    expect(s.orders.map((o) => o.id), ['B', 'C']);
    expect(s.billed, 250);
    expect(s.outstanding, 150); // B: 200 - 50; C is pay now
    expect(s.overallOutstanding, 550); // plus A: 500 - 100
    expect(s.overallOverdue(today), 400); // A, due 5 Nov
    expect(s.settlements.map((x) => x.$1.id), ['A', 'B']);
    expect(s.paidInPeriod, 150);
  });
}
