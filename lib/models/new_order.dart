import 'app_user.dart';
import 'order.dart';

/// A delivery address, as the store saves it (`users/{uid}/addresses`) and
/// writes it on an order.
class DeliveryAddress {
  const DeliveryAddress({
    this.label = '',
    required this.name,
    required this.phone,
    required this.line1,
    this.line2 = '',
    required this.area,
    required this.zone,
    this.city = 'Doha',
  });

  final String label;
  final String name;
  final String phone;
  final String line1;
  final String line2;
  final String area;
  final String zone;
  final String city;

  factory DeliveryAddress.fromMap(Map<String, dynamic> m) => DeliveryAddress(
    label: '${m['label'] ?? ''}',
    name: '${m['name'] ?? ''}',
    phone: '${m['phone'] ?? ''}',
    line1: '${m['line1'] ?? ''}',
    line2: '${m['line2'] ?? ''}',
    area: '${m['area'] ?? ''}',
    zone: '${m['zone'] ?? ''}',
    city: '${m['city'] ?? 'Doha'}',
  );

  /// The fields stored on an order (no label).
  Map<String, Object?> toMap() => {
    'name': name,
    'phone': phone,
    'line1': line1,
    'line2': line2,
    'area': area,
    'zone': zone,
    'city': city,
  };

  String get oneLine => [
    line1,
    if (line2.isNotEmpty) line2,
    'Zone $zone, $area',
    city,
  ].join(', ');
}

/// Payment methods the store offers; an admin order may also be on credit.
const paymentMethods = ['Cash on Delivery', 'Card on Delivery'];

/// An order the admin places on behalf of a customer or business owner.
/// It is numbered in that account's series (POU or POB) and shows in their
/// My Orders like one they placed themselves.
class NewAdminOrder {
  const NewAdminOrder({
    required this.user,
    required this.address,
    required this.lines,
    required this.paymentMethod,
    this.credit,
  });

  /// Set when [paymentMethod] is [creditMethod].
  final CreditTerms? credit;

  final AppUser user;
  final DeliveryAddress address;
  final List<OrderLine> lines;
  final String paymentMethod;

  /// POB for business owners, POU for everyone else, as on the store.
  String get series => user.role == UserRole.business ? 'POB' : 'POU';

  /// Business accounts never pay delivery.
  bool get freeDelivery => user.role == UserRole.business;

  /// Delivery for this order under [fee] / [freeAbove], as the store
  /// charges it.
  num shippingUnder(num fee, num freeAbove) =>
      freeDelivery || subtotal >= freeAbove ? 0 : fee;

  /// Summed the way the store sums it, so the database rules agree.
  double get subtotal => lines.fold(0.0, (s, l) => s + l.total);

  Map<String, Object?> customerMap() => {
    'name': user.name,
    'email': user.email,
    'phone': user.phone,
    'type': user.role == UserRole.business ? 'business' : 'customer',
    'businessName': user.businessName,
  };
}

/// e.g. POU_000012.
String orderNumber(String series, int seq) =>
    '${series}_${seq.toString().padLeft(6, '0')}';
