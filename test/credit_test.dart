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
  test('admin changes quantities before packing; discounts follow', () async {
    final o = Order.fromMap('POU_000011', {
      'uid': 'c1',
      'status': 'placed',
      'paymentStatus': 'pending',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 9)),
      'lines': [
        {'name': 'Rice', 'variant': '5 kg', 'quantity': 4, 'unitPrice': 40},
        {'name': 'Oil', 'variant': '1 L', 'quantity': 2, 'unitPrice': 25},
        {'name': 'Ghee', 'variant': '500 ml', 'quantity': 1, 'unitPrice': 30},
      ],
      'subtotal': 240,
      'shipping': 0,
      'paymentMethod': 'Cash on Delivery',
      'lineDiscounts': {
        '2': {'type': 'percent', 'value': 10},
      },
    });
    final (store, repo) = await storeWith([o]);

    // Rice 4 → 2, oil removed; the ghee discount moves with the ghee.
    expect(store.setQuantities(o, {0: 2, 1: 0}), isNull);
    expect(o.lines.map((l) => '${l.name} ${l.quantity}'), ['Rice 2', 'Ghee 1']);
    expect(o.subtotal, 110);
    expect(o.lineDiscounts.keys, [1]);
    expect(o.total, 110 - o.discountTotal);
    expect(
      o.quantityChanges.single.text,
      'Rice (5 kg): 4 → 2; Oil (1 L): 2 → removed',
    );
    expect(repo.linesSaved, ['POU_000011']);
    final saved = o.linesMap();
    expect(saved['subtotal'], 110);
    expect((saved['lines'] as List).length, 2);

    // Not everything can go, and nothing changed is refused.
    expect(store.setQuantities(o, {0: 0, 1: 0}), isNotNull);
    expect(store.setQuantities(o, {0: 2}), 'Nothing changed');

    // Once packed (stock taken), quantities are locked.
    o.status = OrderStatus.packed;
    expect(o.quantitiesEditable, isFalse);
    expect(store.setQuantities(o, {0: 1}), isNotNull);
    expect(o.lines.first.quantity, 2);
  });

  test('a customer\'s proposed credit date stays when the admin changes '
      'the terms', () async {
    final asked = {'dueDate': Timestamp.fromDate(DateTime(2027, 1, 15))};
    final o = Order.fromMap('POU_000009', {
      'uid': 'c1',
      'status': 'placed',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 9)),
      'paymentMethod': 'Credit',
      'credit': asked,
      'creditRequested': asked,
      'lines': [
        {'name': 'Rice', 'variant': '5 kg', 'quantity': 1, 'unitPrice': 80},
      ],
      'subtotal': 80,
      'shipping': 0,
    });
    expect(o.creditRequested, DateTime(2027, 1, 15));
    expect(o.creditDue, DateTime(2027, 1, 15));

    final (store, _) = await storeWith([o]);
    expect(
      store.setPaymentTerms(o, CreditTerms.until(DateTime(2027, 2, 1))),
      isNull,
    );
    expect(o.creditDue, DateTime(2027, 2, 1));
    expect(o.creditRequested, DateTime(2027, 1, 15));
    // Payment changes never write the proposal.
    expect(o.paymentMap().containsKey('creditRequested'), isFalse);

    // Pay-now orders have none.
    expect(order('POU_000010', credit: null).creditRequested, isNull);
  });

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

  test('a lump sum pays the earliest credit date first', () async {
    // Due 5 Nov, 3 Dec and 15 Jan
    final a = order('A', total: 300, delivered: DateTime(2026, 10, 6));
    final b = order('B', total: 200, delivered: DateTime(2026, 11, 3));
    final c = order(
      'C',
      total: 400,
      delivered: DateTime(2026, 12, 1),
      credit: {'dueDate': Timestamp.fromDate(DateTime(2027, 1, 15))},
    );
    final notYet = order('D', status: 'packed');
    final other = order('X', uid: 'c1', delivered: DateTime(2026, 10, 1));
    final (store, repo) = await storeWith([c, notYet, b, other, a]);
    store.recordSettlement(
      a,
      amount: 100,
      mode: SettlementMode.cash,
      at: DateTime(2026, 11, 20),
    );

    expect(allocatePayment([c, b, a], 350).map((p) => (p.$1.id, p.$2)), [
      ('A', 200.0),
      ('B', 150.0),
    ]);

    final (err, parts) = store.recordAccountPayment(
      'b1',
      amount: 450,
      mode: SettlementMode.bankTransfer,
      at: DateTime(2026, 12, 9),
      reference: ' QNB-1 ',
    );
    expect(err, isNull);
    expect(parts.map((p) => (p.$1.id, p.$2)), [
      ('A', 200.0),
      ('B', 200.0),
      ('C', 50.0),
    ]);
    expect(a.paymentStatus, PaymentStatus.paid);
    expect(b.paymentStatus, PaymentStatus.paid);
    expect(c.outstanding, 350);
    expect(c.paymentStatus, PaymentStatus.pending);
    expect(notYet.settlements, isEmpty, reason: 'not delivered, not owed');
    expect(other.settlements, isEmpty, reason: 'another account');
    final x = c.settlements.single;
    expect(x.isLumpSumPart, isTrue);
    expect(x.batchTotal, 450);
    expect(x.reference, 'QNB-1');
    expect(x.mode, SettlementMode.bankTransfer);
    expect(b.settlements.single.batchId, x.batchId);
    expect(repo.paymentsSaved, containsAll(['A', 'B', 'C']));
    expect(store.lumpSumParts(x.batchId), hasLength(3));

    // On the statement, each part shows against its order
    final s = Statement.build(
      store.orders,
      'b1',
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    expect(s.paidInPeriod, 450);
    expect(s.overallOutstanding, 350); // C; D is not delivered yet
  });

  test('lump sum limits, and removing one takes back every part', () async {
    final a = order('A', total: 300, delivered: DateTime(2026, 10, 6));
    final b = order('B', total: 200, delivered: DateTime(2026, 11, 3));
    final (store, _) = await storeWith([a, b]);
    Future<String?> pay(double v) async => store
        .recordAccountPayment(
          'b1',
          amount: v,
          mode: SettlementMode.cash,
          at: today,
        )
        .$1;

    expect(await pay(0), 'Enter an amount above 0');
    expect(await pay(500.01), 'More than the QAR 500.00 outstanding');
    expect(
      store
          .recordAccountPayment(
            'nobody',
            amount: 10,
            mode: SettlementMode.cash,
            at: today,
          )
          .$1,
      'Nothing is outstanding on this account',
    );
    expect(await pay(400), isNull);
    store.recordSettlement(b, amount: 20, mode: SettlementMode.cash, at: today);
    expect(b.paid, 120);

    final part = b.settlements.first;
    expect(store.removeSettlement(b, part.id), isTrue);
    expect(a.settlements, isEmpty);
    expect(a.outstanding, 300);
    expect(a.paymentStatus, PaymentStatus.pending);
    expect(b.settlements.single.amount, 20, reason: 'separate payment kept');
    expect(b.outstanding, 180);
  });
}
