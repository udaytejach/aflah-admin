import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/data/stock.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/models/product.dart';
import 'package:aflah_admin/models/purchase.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/credit_report.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:aflah_admin/state/profit_report.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 12, 11, 10);

StockBatch batch(
  String n,
  DateTime expiry,
  int qty, {
  String source = '',
  String warehouse = '',
}) => StockBatch(
  number: n,
  expiry: expiry,
  qty: qty,
  source: source,
  warehouseId: warehouse,
);

OrderLine line(int qty, {String sku = 'D-500'}) => OrderLine(
  productId: 'p1',
  name: 'Dates',
  variant: '500g',
  sku: sku,
  quantity: qty,
  unitPrice: 9,
  imageUrl: '',
);

Order order(
  String id, {
  String status = 'delivered',
  String payment = 'paid',
  Map<String, Object?>? credit,
  List<Map<String, Object?>> settlements = const [],
  bool stockDeducted = true,
  List<OrderLine>? lines,
  double shipping = 0,
}) => Order.fromMap(id, {
  'uid': 'b1',
  'customer': {'name': 'Khalid', 'email': 'b1@x.qa', 'phone': '5000'},
  'status': status,
  'paymentStatus': payment,
  'paymentMethod': credit == null ? 'Cash on Delivery' : 'Credit',
  'credit': credit,
  'settlements': settlements,
  'stockDeducted': stockDeducted,
  'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
  'history': [
    {'status': 'placed', 'at': Timestamp.fromDate(DateTime(2026, 12, 1))},
    if (status == 'delivered')
      {'status': 'delivered', 'at': Timestamp.fromDate(DateTime(2026, 12, 3))},
  ],
  'lines': [
    for (final l in lines ?? [line(2)]) l.toMap(),
  ],
  'subtotal': (lines ?? [line(2)]).fold<double>(0, (s, l) => s + l.total),
  'shipping': shipping,
});

/// Three products: 2 × 9, 3 × 4 and 1 × 20 = 50.
List<OrderLine> threeLines() => [
  line(2),
  OrderLine(
    productId: 'p2',
    name: 'Honey',
    variant: '250g',
    sku: 'H-250',
    quantity: 3,
    unitPrice: 4,
    imageUrl: '',
  ),
  OrderLine(
    productId: 'p3',
    name: 'Olive oil',
    variant: '1L',
    sku: 'O-1',
    quantity: 1,
    unitPrice: 20,
    imageUrl: '',
  ),
];

Future<(OrderStore, MemoryOrderRepository)> storeWith(List<Order> o) async {
  final auth = AuthStore(MemoryAuthBackend());
  await auth.signIn(AuthStore.placeholderEmail, AuthStore.placeholderPassword);
  final repo = MemoryOrderRepository(o);
  final store = OrderStore(repo, auth, clock: () => today);
  await Future<void>.delayed(Duration.zero);
  return (store, repo);
}

void main() {
  group('batches', () {
    test('stock goes out oldest first: no batch, then earliest expiry', () {
      final s = BatchedStock(30, [
        batch('B2', DateTime(2027, 6, 1), 10),
        batch('B1', DateTime(2027, 1, 1), 15),
      ]);
      expect(s.unbatched, 5);
      s.take(12);
      expect(s.stock, 18);
      expect(s.unbatched, 0);
      expect({for (final b in s.batches) b.number: b.qty}, {'B2': 10, 'B1': 8});
      s.take(9);
      expect({for (final b in s.batches) b.number: b.qty}, {'B2': 9});
    });

    test('stock coming in joins its batch, or the earliest unexpired', () {
      final s = BatchedStock(10, [
        batch('OLD', DateTime(2026, 12, 1), 4), // expired
        batch('B1', DateTime(2027, 3, 1), 6, warehouse: 'w1'),
      ]);
      s.put(2, now: today);
      expect(s.batches.firstWhere((b) => b.number == 'B1').qty, 8);
      s.put(5, batch: batch('B1', DateTime(2027, 3, 1), 0, warehouse: 'w1'));
      expect(s.batches.firstWhere((b) => b.number == 'B1').qty, 13);
      // Same number in another warehouse is kept apart
      s.put(3, batch: batch('B1', DateTime(2027, 3, 1), 0, warehouse: 'w2'));
      expect(s.batches.where((b) => b.number == 'B1'), hasLength(2));
      expect(s.stock, 20);
    });

    test('a deleted purchase takes its own batch out first', () {
      final r = adjustVariants(
        [
          {
            'label': '500g',
            'sku': 'D-500',
            'stock': 20,
            'batches': [
              batch('A', DateTime(2027, 1, 1), 10).toMap(),
              batch(
                'P',
                DateTime(2027, 9, 1),
                10,
                source: 'PUR_000002',
              ).toMap(),
            ],
          },
        ],
        [line(10)],
        -1,
        preferSource: 'PUR_000002',
      );
      final v = ProductVariant.fromMap(r.variants.single);
      expect(v.stock, 10);
      expect(v.batches.single.number, 'A');
    });

    test('a purchase adds stock under each item\'s batch', () {
      final item = PurchaseItem(
        productId: 'p1',
        name: 'Dates',
        variant: '500g',
        sku: 'D-500',
        quantity: 24,
        unitCost: 5,
        batchNumber: 'LOT-9',
        expiry: DateTime(2027, 5, 1),
        warehouseId: 'w1',
      );
      expect(PurchaseItem.fromMap(item.toMap()).batchNumber, 'LOT-9');
      final r = adjustVariants(
        [
          {'label': '500g', 'sku': 'D-500', 'stock': 0},
        ],
        [item.toStockLine()],
        1,
        batches: [item.batch('PUR_000003', today)],
      );
      final v = ProductVariant.fromMap(r.variants.single);
      expect(v.stock, 24);
      final b = v.batches.single;
      expect(
        (b.number, b.qty, b.source, b.warehouseId),
        ('LOT-9', 24, 'PUR_000003', 'w1'),
      );
    });

    test('expiry', () {
      final b = batch('X', DateTime(2026, 12, 11), 1);
      expect(b.isExpired(today), isFalse, reason: 'usable on the day');
      expect(b.daysLeft(today), 0);
      expect(batch('Y', DateTime(2026, 12, 10), 1).isExpired(today), isTrue);
    });
  });

  test('a line amount discount comes off each item', () {
    const d = Discount(DiscountType.amount, 4, perUnit: true);
    expect(d.amountOn(18, units: 2), 8);
    expect(d.label, 'QAR 4.00 each');
    expect(Discount.fromMap(d.toMap(18, units: 2)), d);
    // An order discount stays one amount
    expect(const Discount(DiscountType.amount, 4).amountOn(18), 4);
    final o = order('A', status: 'placed', payment: 'pending')
      ..lineDiscounts = {0: d};
    expect(o.lineDiscountAmount(0), 8);
    expect(o.total, 10);
  });

  group('returns', () {
    test(
      'returning a whole paid order restocks, refunds and drops revenue',
      () async {
        final o = order('A');
        final (store, repo) = await storeWith([o]);
        expect(
          await store.returnOrder(o, quantities: {0: 2}, reason: ''),
          'Give the reason for the return',
        );
        expect(
          await store.returnOrder(o, quantities: {}, reason: 'Damaged box'),
          'Choose what is being returned',
        );
        expect(
          await store.returnOrder(o, quantities: {0: 3}, reason: 'Damaged'),
          'Only 2 of Dates can be returned',
        );
        expect(
          await store.returnOrder(o, quantities: {0: 2}, reason: 'Damaged box'),
          isNull,
        );
        expect(o.status, OrderStatus.returned);
        expect(o.paymentStatus, PaymentStatus.refunded);
        final r = o.lastReturn!;
        expect(
          (r.reason, r.value, r.refund, r.full),
          ('Damaged box', 18, 18, true),
        );
        expect(o.shouldDeductStock, isFalse);
        expect(o.stockDeducted, isFalse, reason: 'everything is back');
        expect(repo.returnsSaved.single.units, 2);
        expect(o.revenue, 0);
        expect(o.balance, 0);
        expect(store.returns.single, (o, r));
        expect(OrderStore.returnBlocked(o), 'It is already returned');
        final m = o.fulfilmentMap();
        expect(((m['returns'] as List).single as Map)['refund'], 18);
        expect(o.keptLines, isEmpty);

        final profit = ProfitReport(
          orders: [o],
          purchases: const [],
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 31),
        );
        expect(profit.revenue, 0);
        expect(profit.open, isEmpty);
      },
    );

    test('one item of three comes back: settled by its quantity', () async {
      final o = order('P3', lines: threeLines(), shipping: 10);
      expect(o.total, 60);
      final (store, repo) = await storeWith([o]);

      // 1 of the 3 honey jars
      final quote = o.returnQuote({1: 1});
      expect((quote.value, quote.refund, quote.full), (4, 4, false));
      expect(
        await store.returnOrder(o, quantities: {1: 1}, reason: 'Jar cracked'),
        isNull,
      );
      expect(o.status, OrderStatus.delivered, reason: 'the rest is kept');
      expect(o.paymentStatus, PaymentStatus.paid);
      expect(o.partlyReturned, isTrue);
      expect((o.returnedQty(1), o.keptQty(1)), (1, 2));
      expect(o.netTotal, 56);
      expect(o.revenue, 56);
      expect(o.refunded, 4);
      expect(o.keptItemCount, 5);
      expect(o.stockDeducted, isTrue, reason: 'kept items are still out');
      expect(repo.returnsSaved.single.items.single.qty, 1);
      expect(
        [for (final l in o.keptLines) (l.sku, l.quantity)],
        [('D-500', 2), ('H-250', 2), ('O-1', 1)],
      );
      expect(OrderStore.returnBlocked(o), isNull, reason: 'more can follow');

      // The rest later: delivery comes back with the last items
      final rest = o.returnQuote({0: 2, 1: 2, 2: 1});
      expect((rest.value, rest.refund, rest.full), (56, 56, true));
      await store.returnOrder(
        o,
        quantities: {0: 2, 1: 2, 2: 1},
        reason: 'Customer moved away',
      );
      expect(o.status, OrderStatus.returned);
      expect(o.paymentStatus, PaymentStatus.refunded);
      expect(o.refunded, 60);
      expect(o.netTotal, 0);
      expect(store.returns.length, 2);
      expect(o.returns.map((r) => r.id), ['R1', 'R2']);
    });

    test('a returned share of an order discount is taken off too', () {
      final o = order('D3', lines: threeLines())
        ..orderDiscount = const Discount(DiscountType.percent, 10);
      expect(o.total, 45); // 50 - 5
      // Olive oil: 20, less its 10% share of the order discount
      expect(o.returnValueOf(2, 1), 18);
      expect(o.returnValueOf(0, 1), 8.1);
    });

    test(
      'a credit return lowers what is owed before refunding anything',
      () async {
        final o = order(
          'C',
          payment: 'pending',
          credit: {'days': 30},
          lines: threeLines(),
          settlements: [
            {
              'id': 's1',
              'amount': 35,
              'mode': 'cash',
              'at': Timestamp.fromDate(DateTime(2026, 12, 5)),
            },
          ],
        );
        final (store, _) = await storeWith([o]);
        expect(o.outstanding, 15);
        // Olive oil back: owes 30, paid 35 → 5 refund
        await store.returnOrder(o, quantities: {2: 1}, reason: 'Leaking');
        expect(o.lastReturn!.value, 20);
        expect(o.lastReturn!.refund, 5);
        expect(o.outstanding, 0);
        expect(o.status, OrderStatus.delivered);
        final s = Statement.build(
          [o],
          'b1',
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 31),
        );
        expect(s.billed, 30);
        expect(s.refundedInPeriod, 5);
        expect(s.overallOutstanding, 0);
      },
    );

    test('returns survive a save and reload', () async {
      final o = order('S', lines: threeLines());
      final (store, _) = await storeWith([o]);
      await store.returnOrder(o, quantities: {1: 2}, reason: 'Wrong flavour');
      final back = Order.fromMap('S', {
        ...{
          'uid': 'b1',
          'status': 'delivered',
          'paymentStatus': 'paid',
          'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
          'lines': [for (final l in threeLines()) l.toMap()],
          'subtotal': 50,
          'shipping': 0,
        },
        ...o.fulfilmentMap(),
      });
      expect(back.returnedQty(1), 2);
      expect(back.netTotal, 42);
      expect(back.lastReturn!.by, isNotEmpty);
    });

    test('only delivered orders are returned', () async {
      final o = order('P', status: 'packed', payment: 'pending');
      final (store, _) = await storeWith([o]);
      expect(
        await store.returnOrder(o, quantities: {0: 1}, reason: 'Changed mind'),
        isNotNull,
      );
      expect(o.status, OrderStatus.packed);
      expect(o.returns, isEmpty);
    });
  });

  group('deleting', () {
    test('keeps the order in the log with the reason', () async {
      final o = order('D', status: 'packed', payment: 'pending');
      final (store, repo) = await storeWith([o]);
      final (msg0, ok0) = await store.deleteOrder(o, reason: ' ');
      expect(ok0, isFalse);
      expect(msg0, 'Give the reason for deleting it');
      final (msg, ok) = await store.deleteOrder(o, reason: 'Duplicate order');
      expect(ok, isTrue);
      expect(msg, contains('D deleted'));
      expect(msg, contains('added back to stock'));
      expect(store.byId('D'), isNull);
      expect(repo.deleted.single.record.reason, 'Duplicate order');
      expect(repo.deleted.single.record.by, isNotEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(store.deleted.single.order.id, 'D');
    });

    test('delivered and returned orders are kept', () async {
      expect(OrderStore.deleteBlocked(order('X')), contains('return it'));
      expect(
        OrderStore.deleteBlocked(order('Y', status: 'returned')),
        isNotNull,
      );
      final (store, _) = await storeWith([order('Z')]);
      final (_, ok) = await store.deleteOrder(
        store.byId('Z')!,
        reason: 'Mistake',
      );
      expect(ok, isFalse);
    });
  });
}
