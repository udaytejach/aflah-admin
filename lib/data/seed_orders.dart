import 'dart:math';

import '../models/order.dart';
import '../models/product.dart';

/// The prototype's "today". Seed data is generated relative to this date so
/// the dashboard always has realistic recent activity.
final DateTime referenceNow = DateTime(2026, 12, 5, 18, 0);

const double freeDeliveryThreshold = 150;
const double standardDeliveryFee = 15;
const double expressDeliveryFee = 25;

const _customers = [
  Customer(name: 'Demo User', email: 'demo@aflah.qa', phone: '+974 3312 4567'),
  Customer(
    name: 'Fatima Al-Kuwari',
    email: 'fatima.k@example.qa',
    phone: '+974 5512 3344',
  ),
  Customer(
    name: 'Arjun Menon',
    email: 'arjun.menon@example.com',
    phone: '+974 3345 1290',
  ),
  Customer(
    name: 'Meera Nair',
    email: 'meera.nair@example.com',
    phone: '+974 6678 2201',
  ),
  Customer(
    name: 'Omar Haddad',
    email: 'omar.h@example.com',
    phone: '+974 5590 7712',
  ),
  Customer(
    name: 'Sana Qureshi',
    email: 'sana.q@example.com',
    phone: '+974 3021 8845',
  ),
  Customer(
    name: 'Khalid Al-Mannai',
    email: 'khalid.m@example.qa',
    phone: '+974 5501 6630',
  ),
  Customer(
    name: 'Lakshmi Iyer',
    email: 'lakshmi.iyer@example.com',
    phone: '+974 7732 1048',
  ),
  Customer(
    name: 'Rohan Desai',
    email: 'rohan.d@example.com',
    phone: '+974 3398 2276',
  ),
  Customer(
    name: 'Aisha Rahman',
    email: 'aisha.r@example.com',
    phone: '+974 6604 5519',
  ),
  Customer(
    name: 'Hassan Al-Thani',
    email: 'hassan.t@example.qa',
    phone: '+974 5566 0091',
  ),
  Customer(
    name: 'Priya Sharma',
    email: 'priya.s@example.com',
    phone: '+974 3087 6623',
  ),
  Customer(
    name: 'Yousef Saleh',
    email: 'yousef.s@example.com',
    phone: '+974 7712 9034',
  ),
  Customer(
    name: 'Ananya Pillai',
    email: 'ananya.p@example.com',
    phone: '+974 3354 7781',
  ),
  Customer(
    name: 'Mariam Al-Sulaiti',
    email: 'mariam.s@example.qa',
    phone: '+974 5543 2218',
  ),
  Customer(
    name: 'Vikram Rao',
    email: 'vikram.rao@example.com',
    phone: '+974 6619 4402',
  ),
  Customer(
    name: 'Noor Ahmed',
    email: 'noor.a@example.com',
    phone: '+974 3076 5530',
  ),
  Customer(
    name: 'Daniel Fernandes',
    email: 'daniel.f@example.com',
    phone: '+974 7745 0187',
  ),
  Customer(
    name: 'Reem Al-Marri',
    email: 'reem.m@example.qa',
    phone: '+974 5528 8813',
  ),
  Customer(
    name: 'Karan Malhotra',
    email: 'karan.m@example.com',
    phone: '+974 3361 2290',
  ),
];

const _addresses = [
  Address(
    line1: 'Building 24, Street 850, Flat 402',
    line2: 'Near Al Bidda Park',
    area: 'Al Bidda',
    zone: '3',
  ),
  Address(line1: 'Villa 12, Street 340', area: 'Al Waab', zone: '55'),
  Address(
    line1: 'Tower 18, Porto Arabia, Apt 1203',
    area: 'The Pearl',
    zone: '66',
  ),
  Address(
    line1: 'Building 7, Street 230, Flat 15',
    area: 'Al Sadd',
    zone: '38',
  ),
  Address(
    line1: 'Marina Residence 3, Apt 908',
    area: 'Lusail',
    zone: '69',
    city: 'Lusail',
  ),
  Address(
    line1: 'Villa 41, Street 918',
    area: 'Al Wakrah',
    zone: '90',
    city: 'Al Wakrah',
  ),
  Address(
    line1: 'Building 55, Street 820, Flat 6',
    area: 'Old Airport',
    zone: '45',
  ),
  Address(
    line1: 'Tornado Tower, Majlis Al Taawon St',
    area: 'West Bay',
    zone: '61',
  ),
  Address(
    line1: 'Villa 9, Street 662',
    area: 'Al Rayyan',
    zone: '51',
    city: 'Al Rayyan',
  ),
  Address(
    line1: 'Building 31, Street 870, Flat 21',
    area: 'Bin Mahmoud',
    zone: '22',
  ),
  Address(line1: 'Villa 3, Street 1108', area: 'Al Duhail', zone: '31'),
  Address(
    line1: 'Building 14, Msheireb Downtown, Apt 304',
    area: 'Msheireb',
    zone: '3',
  ),
  Address(
    line1: 'Villa 27, Street 210',
    area: 'Umm Salal',
    zone: '71',
    city: 'Umm Salal',
  ),
  Address(line1: 'Building 2, Street 940, Flat 11', area: 'Najma', zone: '26'),
];

const _payments = [
  'Credit / Debit Card',
  'Apple Pay / Google Pay',
  'Card on Delivery',
  'Cash on Delivery',
];

OrderLine _line(Product p, int variant, int qty) {
  final v = p.variants[variant];
  return OrderLine(
    productId: p.id,
    name: p.name,
    variant: v.label,
    sku: v.sku,
    quantity: qty,
    unitPrice: v.price,
    imageUrl: p.imageUrl,
  );
}

/// Moves a timestamp into delivery hours (08:00–21:00).
DateTime _businessHours(DateTime t, Random r) {
  if (t.hour < 8) {
    return DateTime(t.year, t.month, t.day, 8 + r.nextInt(3), r.nextInt(60));
  }
  if (t.hour >= 21) {
    return DateTime(
      t.year,
      t.month,
      t.day + 1,
      8 + r.nextInt(3),
      r.nextInt(60),
    );
  }
  return t;
}

/// Status history for an order that has reached [status].
List<StatusEvent> _history(DateTime placed, OrderStatus status, Random r) {
  final events = <StatusEvent>[StatusEvent(OrderStatus.placed, placed)];
  if (status == OrderStatus.cancelled) {
    events.add(
      StatusEvent(
        OrderStatus.cancelled,
        _businessHours(placed.add(Duration(hours: 1 + r.nextInt(6))), r),
        [
          'Customer requested cancellation',
          'Address not reachable',
          'Duplicate order',
        ][r.nextInt(3)],
      ),
    );
    return events;
  }
  var t = placed;
  for (final s in OrderStatus.pipeline.skip(1)) {
    if (s.index > status.index) break;
    t = _businessHours(t.add(Duration(hours: 2 + r.nextInt(14))), r);
    if (t.isAfter(referenceNow)) break; // not reached yet
    events.add(StatusEvent(s, t));
  }
  return events;
}

Order _order({
  required String id,
  required int seq,
  required DateTime placed,
  required Customer customer,
  required Address address,
  required List<OrderLine> lines,
  required bool express,
  required String payment,
  required OrderStatus status,
  required Random r,
}) {
  final history = _history(placed, status, r);
  status = history.last.status;
  final subtotal = lines.fold<double>(0, (s, l) => s + l.total);
  final shipping = express
      ? expressDeliveryFee
      : (subtotal >= freeDeliveryThreshold ? 0.0 : standardDeliveryFee);
  final online = payment == _payments[0] || payment == _payments[1];
  final paymentStatus = status == OrderStatus.cancelled
      ? (online ? PaymentStatus.refunded : PaymentStatus.pending)
      : (online || status == OrderStatus.delivered
            ? PaymentStatus.paid
            : PaymentStatus.pending);
  return Order(
    id: id,
    invoiceNo: 'INV-${placed.year}-${seq.toString().padLeft(5, '0')}',
    placedOn: placed,
    customer: customer,
    address: address,
    lines: lines,
    shipping: shipping,
    deliveryMethod: express ? 'Express Same-Day' : 'Standard Delivery',
    paymentMethod: payment,
    paymentStatus: paymentStatus,
    status: status,
    history: history,
  );
}

/// ~4 months of deterministic orders, newest first.
List<Order> seedOrders(List<Product> products) {
  final r = Random(2026);
  final pool = [
    for (final p in products)
      if (p.variants.isNotEmpty) p,
  ];
  if (pool.isEmpty) return [];
  final byId = {for (final p in pool) p.id: p};
  // Picks [id] if the catalog has it, otherwise a stand-in, so the two
  // featured orders survive catalog edits.
  Product pick(String id, int fallback) =>
      byId[id] ?? pool[fallback % pool.length];
  // Popular products are picked more often.
  final weighted = <Product>[
    for (final p in pool) ...List.filled(p.isBestseller ? 4 : 1, p),
  ];

  final start = DateTime(2026, 8, 10);
  final drafts = <(DateTime, int)>[]; // (placed, customer index)
  for (
    var d = start;
    d.isBefore(referenceNow);
    d = d.add(const Duration(days: 1))
  ) {
    // Volume grows over time (marketing ramp-up) with weekend peaks.
    final age = referenceNow.difference(d).inDays;
    final weekend =
        d.weekday == DateTime.friday || d.weekday == DateTime.saturday;
    final count =
        (age > 60 ? 1 : 2) +
        r.nextInt(age > 60 ? 2 : (age > 30 ? 3 : 4)) +
        (weekend ? 1 : 0);
    for (var i = 0; i < count; i++) {
      final placed = d.add(
        Duration(hours: 8 + r.nextInt(13), minutes: r.nextInt(60)),
      );
      if (placed.isAfter(referenceNow)) continue;
      drafts.add((placed, r.nextInt(_customers.length)));
    }
  }
  drafts.sort((a, b) => a.$1.compareTo(b.$1));

  final orders = <Order>[];
  var seq = 1;
  final usedIds = {84920, 71356};
  for (final (placed, ci) in drafts) {
    final ageHours = referenceNow.difference(placed).inHours;
    final OrderStatus status;
    if (r.nextDouble() < 0.05) {
      status = OrderStatus.cancelled;
    } else if (ageHours > 96) {
      status = OrderStatus.delivered;
    } else if (ageHours > 48) {
      status = r.nextBool()
          ? OrderStatus.delivered
          : OrderStatus.outForDelivery;
    } else if (ageHours > 20) {
      status = [OrderStatus.packed, OrderStatus.outForDelivery][r.nextInt(2)];
    } else {
      status = [
        OrderStatus.placed,
        OrderStatus.placed,
        OrderStatus.qualityCheck,
        OrderStatus.packed,
      ][r.nextInt(4)];
    }

    final lineCount = 1 + r.nextInt(4);
    final picked = <String>{};
    final lines = <OrderLine>[];
    for (var i = 0; i < lineCount; i++) {
      final p = weighted[r.nextInt(weighted.length)];
      if (!picked.add(p.id)) continue;
      final v = r.nextInt(p.variants.length);
      lines.add(
        _line(p, v, 1 + (r.nextDouble() < 0.25 ? 1 + r.nextInt(2) : 0)),
      );
    }

    int idNum;
    do {
      idNum = 10000 + r.nextInt(89999);
    } while (!usedIds.add(idNum));

    orders.add(
      _order(
        id: 'AFLAH-$idNum',
        seq: seq++,
        placed: placed,
        customer: _customers[ci == 0 ? 1 : ci],
        address: _addresses[ci % _addresses.length],
        lines: lines,
        express: r.nextDouble() < 0.18,
        payment: _payments[r.nextInt(_payments.length)],
        status: status,
        r: r,
      ),
    );
  }

  // The two sample orders shown in the storefront's order tracker.
  orders.add(
    _order(
      id: 'AFLAH-71356',
      seq: seq++,
      placed: DateTime(2026, 11, 14, 18, 5),
      customer: _customers[0],
      address: _addresses[0],
      lines: [
        _line(pick('pure-and-sure-desi-ghee', 0), 0, 1),
        _line(pick('pure-and-sure-organic-moringa-powder', 1), 0, 1),
        _line(
          pick('pure-and-sure-organic-filter-coffee-powder-smooth', 2),
          0,
          1,
        ),
      ],
      express: false,
      payment: _payments[0],
      status: OrderStatus.delivered,
      r: r,
    ),
  );
  orders.add(
    _order(
      id: 'AFLAH-84920',
      seq: seq++,
      placed: DateTime(2026, 12, 3, 10, 24),
      customer: _customers[0],
      address: _addresses[0],
      lines: [
        _line(pick('pure-and-sure-organic-groundnut-oil', 3), 0, 1),
        _line(pick('pure-and-sure-organic-toor-dal', 4), 0, 2),
        _line(pick('pure-and-sure-organic-turmeric-powder', 5), 0, 1),
      ],
      express: false,
      payment: _payments[1],
      status: OrderStatus.packed,
      r: r,
    ),
  );

  // Invoice numbers follow the order date.
  orders.sort((a, b) => a.placedOn.compareTo(b.placedOn));
  for (var i = 0; i < orders.length; i++) {
    orders[i].invoiceNo =
        'INV-${orders[i].placedOn.year}-${(i + 1).toString().padLeft(5, '0')}';
  }
  return orders.reversed.toList();
}
