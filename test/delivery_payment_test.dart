import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/screens/statement_screen.dart';
import 'package:aflah_admin/services/pdf_service.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/credit_report.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:aflah_admin/theme/app_theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 12, 14, 18);

/// Out for delivery, QAR 200, pay now and not yet paid.
Order order({Map<String, Object?>? credit}) => Order.fromMap('POB_000003', {
  'uid': 'b1',
  'customer': {
    'name': 'Demo Business Owner',
    'email': 'b1@x.qa',
    'phone': '5000',
    'businessName': 'Demo Trading Co.',
    'type': 'business',
  },
  'status': 'outForDelivery',
  'paymentStatus': 'pending',
  'paymentMethod': credit == null ? 'Cash on Delivery' : 'Credit',
  'credit': credit,
  'stockDeducted': true,
  'createdAt': Timestamp.fromDate(DateTime(2026, 12, 14, 9)),
  'history': [
    {'status': 'placed', 'at': Timestamp.fromDate(DateTime(2026, 12, 14, 9))},
  ],
  'lines': [
    {
      'productId': 'p1',
      'name': 'Ragi Flour',
      'variant': '500 g',
      'sku': 'R-500',
      'quantity': 20,
      'unitPrice': 10,
    },
  ],
  'subtotal': 200,
  'shipping': 0,
  'total': 200,
});

Future<(OrderStore, MemoryOrderRepository)> storeWith(Order o) async {
  final auth = AuthStore(MemoryAuthBackend());
  await auth.signIn(AuthStore.placeholderEmail, AuthStore.placeholderPassword);
  final repo = MemoryOrderRepository([o]);
  final store = OrderStore(repo, auth, clock: () => today);
  await Future<void>.delayed(Duration.zero);
  return (store, repo);
}

void main() {
  test('paid in full at delivery', () async {
    final o = order();
    final (store, repo) = await storeWith(o);
    expect(store.deliver(o, pay: DeliveryPay.full), isNull);
    expect(o.status, OrderStatus.delivered);
    expect(o.paymentStatus, PaymentStatus.paid);
    expect(o.isCredit, isFalse);
    expect(o.settlements, isEmpty);
    expect(o.amountPaid, 200);
    expect(o.outstanding, 0);
    expect(repo.paymentsSaved, ['POB_000003']);
  });

  test('200 order: 100 paid now, 100 on credit until a date', () async {
    final o = order();
    final (store, repo) = await storeWith(o);
    final until = CreditTerms.until(DateTime(2027, 1, 13));

    // Refused until it makes sense
    expect(
      store.deliver(o, pay: DeliveryPay.part, paidNow: 0, terms: until),
      'Enter the amount paid now',
    );
    expect(
      store.deliver(o, pay: DeliveryPay.part, paidNow: 200, terms: until),
      contains('choose Paid in full'),
    );
    expect(o.status, OrderStatus.outForDelivery);

    expect(
      store.deliver(
        o,
        pay: DeliveryPay.part,
        paidNow: 100,
        mode: SettlementMode.cash,
        terms: until,
        note: 'Driver Ahmed',
      ),
      isNull,
    );
    expect(o.status, OrderStatus.delivered);
    expect(o.history.last.note, 'Driver Ahmed');
    expect(o.isCredit, isTrue);
    expect(o.paymentMethod, creditMethod);
    expect(o.paymentStatus, PaymentStatus.pending);
    final s = o.settlements.single;
    expect((s.amount, s.mode, s.atDelivery), (100, SettlementMode.cash, true));
    expect(s.at, today);
    expect(o.paid, 100);
    expect(o.balance, 100);
    expect(o.outstanding, 100);
    expect(o.creditDue, DateTime(2027, 1, 13));
    expect(repo.saved, ['POB_000003']);
    expect(repo.paymentsSaved, ['POB_000003'], reason: 'one save, both parts');

    // The saved settlement keeps its flag
    final back = Settlement.fromMap(s.toMap());
    expect(back.atDelivery, isTrue);
    expect(paymentLabel(back, formatShortDate), 'Paid at delivery (Cash)');
    expect(
      creditNote(o, formatShortDate),
      'QAR 100.00 paid at delivery. QAR 100.00 on credit, payable by '
      '${formatShortDate(DateTime(2027, 1, 13))}.',
    );

    // It is owed on the account and paid off like any credit
    final st = Statement.build(
      [o],
      'b1',
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(st.overallOutstanding, 100);
    expect(
      store.recordSettlement(
        o,
        amount: 100,
        mode: SettlementMode.bankTransfer,
        at: DateTime(2026, 12, 20),
      ),
      isNull,
    );
    expect(o.paymentStatus, PaymentStatus.paid);
    expect(
      paymentLabel(o.settlements.last, formatShortDate),
      startsWith('Paid '),
    );
  });

  test('all on credit, 30 days from delivery', () async {
    final o = order();
    final (store, _) = await storeWith(o);
    expect(
      store.deliver(
        o,
        pay: DeliveryPay.credit,
        terms: const CreditTerms.days(30),
      ),
      isNull,
    );
    expect(o.settlements, isEmpty);
    expect(o.outstanding, 200);
    expect(o.creditDue, DateTime(2027, 1, 13));
    expect(
      creditNote(o, formatShortDate),
      'QAR 200.00 on credit, payable by '
      '${formatShortDate(DateTime(2027, 1, 13))}.',
    );
  });

  test('a credit order paid in full at delivery', () async {
    final o = order(credit: {'days': 30});
    final (store, _) = await storeWith(o);
    store.deliver(o, pay: DeliveryPay.full, mode: SettlementMode.bankTransfer);
    expect(o.paymentStatus, PaymentStatus.paid);
    expect(o.settlements.single.amount, 200);
    expect(o.settlements.single.atDelivery, isTrue);
    expect(o.balance, 0);
  });

  test('the invoice PDF builds for a part-paid credit order', () async {
    final o = order();
    final (store, _) = await storeWith(o);
    store.deliver(
      o,
      pay: DeliveryPay.part,
      paidNow: 100,
      terms: const CreditTerms.days(30),
    );
    final bytes = await PdfService.invoices([o]);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('receipts follow the payments and what is left on credit', () async {
    final o = order();
    final (store, _) = await storeWith(o);
    store.deliver(
      o,
      pay: DeliveryPay.part,
      paidNow: 120,
      terms: CreditTerms.until(DateTime(2027, 1, 13)),
      reference: 'RC-77',
    );
    var r = o.receipts.single;
    expect(r.number, 'POB_000003-R1');
    expect((r.amount, r.mode, r.atDelivery), (120, 'Cash', true));
    expect(r.reference, 'RC-77');
    expect((r.paidToDate, r.balanceAfter), (120, 80));
    expect(r.dueBy, DateTime(2027, 1, 13));

    store.recordSettlement(
      o,
      amount: 80,
      mode: SettlementMode.bankTransfer,
      at: DateTime(2026, 12, 30),
    );
    expect(o.receipts.length, 2);
    r = o.receipts.last;
    expect(r.number, 'POB_000003-R2');
    expect((r.mode, r.atDelivery), ('Bank Transfer', false));
    expect((r.paidToDate, r.balanceAfter, r.dueBy), (200, 0, null));

    for (final r in o.receipts) {
      final bytes = await PdfService.receipt(o, r);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });

  test('a pay-now order paid in full has one receipt', () async {
    final o = order();
    final (store, _) = await storeWith(o);
    expect(o.receipts, isEmpty, reason: 'nothing paid yet');
    store.deliver(o, pay: DeliveryPay.full);
    final r = o.receipts.single;
    expect((r.amount, r.mode, r.balanceAfter), (200, 'Cash on Delivery', 0));
    expect(r.at, today);
  });

  test(
    'the statement PDF carries the period and overall outstanding',
    () async {
      final o = order();
      final (store, _) = await storeWith(o);
      store.deliver(
        o,
        pay: DeliveryPay.part,
        paidNow: 50,
        terms: CreditTerms.until(DateTime(2027, 1, 13)),
      );
      final st = Statement.build(
        [o],
        'b1',
        from: DateTime(2026, 12, 1),
        to: DateTime(2026, 12, 31),
      );
      final tiles = statementSummary(st, today);
      expect(
        {for (final t in tiles) t.label: t.value},
        {
          'Billed in period': qar(200),
          'Received in period': qar(50),
          'Outstanding (period)': qar(150),
          'Overall outstanding': qar(150),
        },
      );
      expect(tiles.last.note, 'Nothing overdue');
      final closing = statementClosing(st, today, '1 Dec - 31 Dec');
      expect(closing.last, ('Overall outstanding', qar(150)));
      expect(closing, contains(('Outstanding for 1 Dec - 31 Dec', qar(150))));

      // Overdue once the credit date has passed
      final later = DateTime(2027, 2, 1);
      expect(statementSummary(st, later).last.note, '${qar(150)} overdue');
      expect(
        statementClosing(st, later, 'p'),
        contains(('Overdue (overall)', qar(150))),
      );

      final bytes = await PdfService.tables(
        const [],
        title: 'Statement of account',
        summary: tiles,
        closing: closing,
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    },
  );
}
