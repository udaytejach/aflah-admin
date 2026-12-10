import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/models/app_user.dart';
import 'package:aflah_admin/models/new_order.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/services/pdf_service.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two lines: 2 × 45.50 = 91.00 and 3 × 12.35 = 37.05; subtotal 128.05,
/// delivered free.
Order order({
  String status = 'placed',
  String payment = 'pending',
  double shipping = 0,
}) => Order.fromMap('POU_000001', {
  'lines': [
    {'name': 'Ghee', 'variant': '500g', 'quantity': 2, 'unitPrice': 45.5},
    {'name': 'Rice', 'variant': '1kg', 'quantity': 3, 'unitPrice': 12.35},
  ],
  'subtotal': 2 * 45.5 + 3 * 12.35,
  'shipping': shipping,
  'status': status,
  'paymentStatus': payment,
});

void main() {
  test('no discount: total is subtotal plus delivery', () {
    final o = order(shipping: 20);
    expect(o.subtotal, closeTo(128.05, 1e-9));
    expect(o.discountTotal, 0);
    expect(o.hasDiscount, isFalse);
    expect(o.total, closeTo(148.05, 1e-9));
  });

  test('line discounts by percent and amount, then an order discount', () {
    final o = order(shipping: 20)
      ..lineDiscounts = {
        0: const Discount(DiscountType.percent, 10), // 10% of 91.00 = 9.10
        1: const Discount(DiscountType.amount, 5), //   5.00 off 37.05
      }
      ..orderDiscount = const Discount(DiscountType.percent, 5);

    expect(o.lineDiscountAmount(0), 9.10);
    expect(o.lineNet(0), 81.90);
    expect(o.lineDiscountAmount(1), 5.00);
    expect(o.lineNet(1), 32.05);
    expect(o.lineDiscountTotal, 14.10);
    // The order discount applies after the line discounts: 5% of 113.95
    expect(o.itemsAfterLineDiscounts, 113.95);
    expect(o.orderDiscountAmount, 5.70); // 5.6975 rounds to 5.70
    expect(o.discountTotal, 19.80);
    // Delivery is not discounted
    expect(o.total, closeTo(128.05 - 19.80 + 20, 1e-9));
  });

  test('discounts never exceed what they apply to', () {
    final o = order()
      ..lineDiscounts = {1: const Discount(DiscountType.amount, 500)}
      ..orderDiscount = const Discount(DiscountType.percent, 100);
    expect(o.lineDiscountAmount(1), 37.05);
    expect(o.lineNet(1), 0);
    expect(o.orderDiscountAmount, 91.00);
    expect(o.total, closeTo(0, 1e-9));
  });

  test('stored map carries amounts and a total the rules can check', () {
    final o = order(shipping: 20)
      ..lineDiscounts = {0: const Discount(DiscountType.percent, 10)}
      ..orderDiscount = const Discount(DiscountType.amount, 3);
    final m = o.discountMap();
    expect(m['lineDiscounts'], {
      '0': {'type': 'percent', 'value': 10.0, 'amount': 9.10},
    });
    expect(m['orderDiscount'], {'type': 'amount', 'value': 3.0, 'amount': 3.0});
    expect(m['discountTotal'], 12.10);
    // Exactly subtotal - discountTotal + shipping, as the rules compute it.
    final subtotal = 2 * 45.5 + 3 * 12.35;
    expect(m['total'], subtotal - 12.10 + 20);

    // And it reads back the same
    final back = Order.fromMap(o.id, {
      'lines': [for (final l in o.lines) l.toMap()],
      'subtotal': subtotal,
      'shipping': 20,
      ...m,
    });
    expect(back.lineDiscounts, o.lineDiscounts);
    expect(back.orderDiscount, o.orderDiscount);
    expect(back.total, o.total);
  });

  test('labels', () {
    expect(const Discount(DiscountType.percent, 10).label, '10%');
    expect(const Discount(DiscountType.percent, 12.5).label, '12.5%');
    expect(const Discount(DiscountType.amount, 5).label, 'QAR 5.00');
  });

  test('discounts lock once paid, delivered or cancelled', () async {
    final auth = AuthStore(MemoryAuthBackend());
    await auth.signIn(
      AuthStore.placeholderEmail,
      AuthStore.placeholderPassword,
    );
    final open = order();
    final paid = order(payment: 'paid');
    final delivered = order(status: 'delivered');
    final cancelled = order(status: 'cancelled');
    final repo = MemoryOrderRepository([open, paid, delivered, cancelled]);
    final store = OrderStore(repo, auth);
    const ten = Discount(DiscountType.percent, 10);

    expect(store.setDiscounts(open, lines: {0: ten}, order: null), isTrue);
    expect(open.discountTotal, 9.10);
    for (final o in [paid, delivered, cancelled]) {
      expect(o.discountEditable, isFalse);
      expect(store.setDiscounts(o, lines: {0: ten}, order: ten), isFalse);
      expect(o.hasDiscount, isFalse);
    }
    // Removing works the same way
    expect(store.setDiscounts(open, lines: {}, order: null), isTrue);
    expect(open.hasDiscount, isFalse);
  });

  test('invoice PDF and packing slip build with discounts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final o = order(shipping: 20)
      ..lineDiscounts = {0: const Discount(DiscountType.percent, 10)}
      ..orderDiscount = const Discount(DiscountType.amount, 5);
    for (final slip in [false, true]) {
      final bytes = await PdfService.invoices([o], packingSlip: slip);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });

  test('admin orders: business accounts never pay delivery', () async {
    const line = OrderLine(
      productId: 'p1',
      name: 'Rice',
      variant: '1kg',
      sku: 'R1',
      quantity: 1,
      unitPrice: 30,
      imageUrl: '',
    );
    const address = DeliveryAddress(
      name: 'A',
      phone: '1',
      line1: 'Villa 1',
      area: 'Al Sadd',
      zone: '38',
    );
    NewAdminOrder forRole(UserRole role) => NewAdminOrder(
      user: AppUser(uid: role.name, role: role, name: 'A', email: 'a@x.qa'),
      address: address,
      lines: const [line],
      paymentMethod: 'Cash on Delivery',
    );
    final customer = forRole(UserRole.customer);
    final business = forRole(UserRole.business);
    expect(customer.shippingUnder(20, 100), 20);
    expect(business.shippingUnder(20, 100), 0);
    expect(business.series, 'POB');

    final repo = MemoryOrderRepository([]);
    final c = await repo.createOrder(customer);
    final b = await repo.createOrder(business);
    expect(c, 'POU_000001');
    expect(b, 'POB_000001');
    final cust = repo.orders.firstWhere((o) => o.id == c);
    final biz = repo.orders.firstWhere((o) => o.id == b);
    expect(cust.shipping, 20);
    expect(cust.total, 50);
    expect(biz.shipping, 0);
    expect(biz.total, 30);
    expect(biz.deliveryMethod, 'Free Delivery');
  });
}
