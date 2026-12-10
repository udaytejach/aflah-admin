import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/data/stock.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:flutter_test/flutter_test.dart';

OrderLine line(String variant, String sku, int qty) => OrderLine(
  productId: 'p1',
  name: 'Dates',
  variant: variant,
  sku: sku,
  quantity: qty,
  unitPrice: 10,
  imageUrl: '',
);

void main() {
  final variants = [
    {'label': '500g', 'sku': 'D-500', 'price': 10, 'stock': 20},
    {'label': '1kg', 'sku': 'D-1K', 'price': 18, 'stock': 3},
  ];

  test('delivery subtracts by SKU and never goes below zero', () {
    final out = adjustVariants(variants, [
      line('500g', 'D-500', 4),
      line('1kg', 'D-1K', 5),
    ], -1).variants;
    expect(out[0]['stock'], 16);
    expect(out[1]['stock'], 0);
    expect(variants[0]['stock'], 20, reason: 'input is not changed');
  });

  test('falls back to the label, skips unknown variants, restocks', () {
    final r = adjustVariants(variants, [
      line('500g', '', 2),
      line('2kg', 'D-2K', 9),
    ], 1);
    expect(r.variants[0]['stock'], 22);
    expect(r.variants[1]['stock'], 3);
    expect(r.unmatched.single.variant, '2kg');
    expect(
      stockSummary(
        orderId: 'POU_000001',
        deducted: true,
        units: 3,
        skipped: ['Dates (2kg)'],
      ),
      'POU_000001: 3 units subtracted from stock. '
      'Not found in products: Dates (2kg).',
    );
  });

  test('saving follows the status: deducted from packed on', () async {
    final o = Order.fromMap('POU_000001', {
      'status': 'qualityCheck',
      'lines': [
        {'productId': 'p1', 'sku': 'D-500', 'quantity': 2},
      ],
    });
    expect(o.stockDeducted, isFalse);
    final repo = MemoryOrderRepository([o]);
    await repo.saveOrder(o);
    expect(o.stockDeducted, isFalse); // not packed yet
    o.status = OrderStatus.packed;
    await repo.saveOrder(o);
    expect(o.stockDeducted, isTrue);
    o.status = OrderStatus.outForDelivery;
    await repo.saveOrder(o);
    expect(o.stockDeducted, isTrue);
    o.status = OrderStatus.delivered;
    await repo.saveOrder(o);
    expect(o.stockDeducted, isTrue);
    o.status = OrderStatus.cancelled;
    await repo.saveOrder(o);
    expect(o.stockDeducted, isFalse);
    expect(Order.fromMap('x', {'stockDeducted': true}).stockDeducted, isTrue);
  });

  test('an order is delivered only after its payment is received', () {
    final o = Order.fromMap('POU_000002', {
      'status': 'outForDelivery',
      'paymentStatus': 'pending',
    });
    final store = OrderStore(
      MemoryOrderRepository([o]),
      AuthStore(MemoryAuthBackend()),
    );
    expect(store.updateStatus(o, OrderStatus.delivered), isFalse);
    expect(o.status, OrderStatus.outForDelivery);
    expect(o.paymentStatus, PaymentStatus.pending);

    expect(
      store.updateStatus(o, OrderStatus.delivered, paymentReceived: true),
      isTrue,
    );
    expect(o.status, OrderStatus.delivered);
    expect(o.paymentStatus, PaymentStatus.paid);
  });
}
