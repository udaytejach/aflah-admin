import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/repositories.dart' show OrderCreateFailure;
import '../models/app_user.dart';
import '../models/new_order.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../state/catalog_store.dart';
import '../state/order_store.dart';
import '../state/settings_store.dart';
import '../state/user_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/credit_widgets.dart';

/// One product size in the order being built.
class _Item {
  _Item(this.product, this.variant, this.quantity);
  final Product product;
  final ProductVariant variant;
  int quantity;

  double get total => variant.price * quantity;

  OrderLine toLine() => OrderLine(
    productId: product.id,
    name: product.name,
    variant: variant.label,
    sku: variant.sku,
    quantity: quantity,
    unitPrice: variant.price,
    imageUrl: product.imageUrl,
    unit: product.unit,
  );
}

/// Places an order on behalf of a customer or business owner. It is
/// numbered in their series and shows in their My Orders; discounts are
/// added on the order's page once it exists.
class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key});

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  AppUser? _user;
  List<DeliveryAddress>? _saved; // null while loading
  int _addressChoice = -1; // index in _saved, or -1 for a new address
  final _items = <_Item>[];
  String _payment = paymentMethods.first;
  CreditTerms? _credit;
  bool _busy = false;
  String? _error;

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _line1 = TextEditingController();
  final _line2 = TextEditingController();
  final _area = TextEditingController();
  final _zone = TextEditingController();
  final _city = TextEditingController(text: 'Doha');

  // The product being added.
  Product? _pick;
  ProductVariant? _pickVariant;
  final _qty = TextEditingController(text: '1');
  int _productFieldKey = 0;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _line1,
      _line2,
      _area,
      _zone,
      _city,
      _qty,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _selectUser(AppUser u) async {
    setState(() {
      _user = u;
      _saved = null;
      _addressChoice = -1;
      _name.text = u.name;
      _phone.text = u.phone;
      _error = null;
    });
    final list = await context.read<OrderStore>().addresses(u.uid);
    if (!mounted || _user?.uid != u.uid) return;
    setState(() {
      _saved = list;
      _addressChoice = list.isEmpty ? -1 : 0;
    });
  }

  DeliveryAddress? get _address {
    if (_addressChoice >= 0 && (_saved?.length ?? 0) > _addressChoice) {
      return _saved![_addressChoice];
    }
    final a = DeliveryAddress(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      line1: _line1.text.trim(),
      line2: _line2.text.trim(),
      area: _area.text.trim(),
      zone: _zone.text.trim(),
      city: _city.text.trim().isEmpty ? 'Doha' : _city.text.trim(),
    );
    return [a.name, a.phone, a.line1, a.area, a.zone].any((s) => s.isEmpty)
        ? null
        : a;
  }

  /// Units of [v] already in this order.
  int _inOrder(ProductVariant v) => _items
      .where((i) => identical(i.variant, v))
      .fold(0, (s, i) => s + i.quantity);

  int _available(ProductVariant v) => v.stock - _inOrder(v);

  void _addItem() {
    final p = _pick, v = _pickVariant;
    final q = int.tryParse(_qty.text.trim()) ?? 0;
    if (p == null || v == null || q <= 0) return;
    if (q > _available(v)) {
      showToast(
        context,
        'Only ${_available(v)} of ${p.name} (${v.label}) left in stock',
        icon: LucideIcons.info,
      );
      return;
    }
    setState(() {
      final same = _items.where((i) => identical(i.variant, v));
      if (same.isNotEmpty) {
        same.first.quantity += q;
      } else {
        _items.add(_Item(p, v, q));
      }
      _pick = null;
      _pickVariant = null;
      _qty.text = '1';
      _productFieldKey++; // clears the product search
    });
  }

  double get _subtotal => _items.fold(0.0, (s, i) => s + i.total);

  String? get _blocker {
    if (_user == null) return 'Choose a customer';
    if (_address == null) return 'Complete the delivery address';
    if (_items.isEmpty) return 'Add at least one product';
    if (context.read<SettingsStore>().delivery == null) {
      return 'Set delivery charges in Settings first';
    }
    return null;
  }

  Future<void> _create() async {
    if (_blocker != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final orders = context.read<OrderStore>();
    try {
      final id = await orders.createOrder(
        NewAdminOrder(
          user: _user!,
          address: _address!,
          lines: [for (final i in _items) i.toLine()],
          paymentMethod: _payment,
          credit: _payment == creditMethod ? _credit : null,
        ),
      );
      await _waitFor(orders, id);
      if (!mounted) return;
      showToast(context, 'Order $id created for ${_user!.name}');
      context.go('/orders/$id');
    } on OrderCreateFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not create the order: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Until the live order list has the new order, so its page opens.
  Future<void> _waitFor(OrderStore orders, String id) async {
    if (orders.byId(id) != null) return;
    final done = Completer<void>();
    void check() {
      if (orders.byId(id) != null && !done.isCompleted) done.complete();
    }

    orders.addListener(check);
    try {
      await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
    } finally {
      orders.removeListener(check);
    }
  }

  @override
  Widget build(BuildContext context) {
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _customerPanel(),
        const SizedBox(height: 16),
        _addressPanel(),
        const SizedBox(height: 16),
        _itemsPanel(),
      ],
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_paymentPanel(), const SizedBox(height: 16), _summaryPanel()],
    );
    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/orders'),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('All orders'),
          ),
        ),
        const SizedBox(height: 6),
        const PageHeader(
          title: 'New order',
          subtitle: 'Place an order on behalf of a customer or business',
        ),
        LayoutBuilder(
          builder: (context, c) => c.maxWidth < 960
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [main, const SizedBox(height: 16), side],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: main),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: side),
                  ],
                ),
        ),
      ],
    );
  }

  // ---- Customer ----

  Widget _customerPanel() {
    final users = context
        .watch<UserStore>()
        .users
        .where((u) => u.active)
        .toList();
    final u = _user;
    return Panel(
      title: '1. Customer',
      child: u != null
          ? Row(
              children: [
                CircleAvatar(
                  backgroundColor: u.role.color.withValues(alpha: 0.12),
                  child: Icon(
                    u.role == UserRole.business
                        ? LucideIcons.building2
                        : LucideIcons.user,
                    size: 18,
                    color: u.role.color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.role == UserRole.business && u.businessName.isNotEmpty
                            ? '${u.businessName} · ${u.name}'
                            : u.name,
                        style: AppText.sans(14.5, weight: FontWeight.w700),
                      ),
                      Text(
                        [u.email, if (u.phone.isNotEmpty) u.phone].join(' · '),
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(u.role.label, u.role.color, dense: true),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _user = null;
                          _saved = null;
                        }),
                  child: const Text('Change'),
                ),
              ],
            )
          : Autocomplete<AppUser>(
              displayStringForOption: (u) => u.name,
              optionsBuilder: (v) {
                final q = v.text.trim().toLowerCase();
                if (q.isEmpty) return users.take(8);
                return users
                    .where(
                      (u) => [
                        u.name,
                        u.email,
                        u.phone,
                        u.businessName,
                      ].any((s) => s.toLowerCase().contains(q)),
                    )
                    .take(8);
              },
              onSelected: _selectUser,
              fieldViewBuilder: (context, c, focus, onSubmit) => TextField(
                controller: c,
                focusNode: focus,
                decoration: const InputDecoration(
                  labelText: 'Search customer or business',
                  hintText: 'Name, email, phone or business name',
                  prefixIcon: Icon(LucideIcons.search, size: 18),
                ),
              ),
              optionsViewBuilder: (context, onSelected, options) => _Options(
                children: [
                  for (final u in options)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        u.role == UserRole.business
                            ? LucideIcons.building2
                            : LucideIcons.user,
                        size: 18,
                        color: u.role.color,
                      ),
                      title: Text(
                        u.role == UserRole.business && u.businessName.isNotEmpty
                            ? '${u.businessName} · ${u.name}'
                            : u.name,
                      ),
                      subtitle: Text('${u.role.label} · ${u.email}'),
                      onTap: () => onSelected(u),
                    ),
                ],
              ),
            ),
    );
  }

  // ---- Address ----

  Widget _addressPanel() {
    if (_user == null) {
      return Panel(
        title: '2. Delivery address',
        child: Text(
          'Choose a customer first.',
          style: AppText.sans(13, color: AppColors.textSecondary),
        ),
      );
    }
    final saved = _saved;
    Widget field(
      TextEditingController c,
      String label, {
      bool required = true,
      TextInputType? type,
    }) => TextField(
      controller: c,
      keyboardType: type,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: required ? label : '$label (optional)',
      ),
    );
    Widget pair(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      ),
    );
    return Panel(
      title: '2. Delivery address',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (saved == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else ...[
            RadioGroup<int>(
              groupValue: _addressChoice,
              onChanged: (v) => setState(() => _addressChoice = v ?? -1),
              child: Column(
                children: [
                  for (final (i, a) in saved.indexed)
                    RadioListTile<int>(
                      value: i,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        a.label.isEmpty ? a.name : '${a.label} · ${a.name}',
                        style: AppText.sans(13.5, weight: FontWeight.w600),
                      ),
                      subtitle: Text('${a.oneLine} · ${a.phone}'),
                    ),
                  RadioListTile<int>(
                    value: -1,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      saved.isEmpty
                          ? 'Enter the address'
                          : 'A different address',
                      style: AppText.sans(13.5, weight: FontWeight.w600),
                    ),
                    subtitle: saved.isEmpty
                        ? const Text('This customer has no saved addresses.')
                        : null,
                  ),
                ],
              ),
            ),
            if (_addressChoice == -1) ...[
              const SizedBox(height: 8),
              pair(
                field(_name, 'Recipient name'),
                field(_phone, 'Phone', type: TextInputType.phone),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: field(_line1, 'Building, street'),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: field(_line2, 'Flat, floor, landmark', required: false),
              ),
              pair(field(_area, 'Area'), field(_zone, 'Zone')),
              field(_city, 'City'),
            ],
          ],
        ],
      ),
    );
  }

  // ---- Items ----

  Widget _itemsPanel() {
    final products = context
        .watch<CatalogStore>()
        .products
        .where((p) => p.isActive && p.variants.isNotEmpty)
        .toList();
    final p = _pick;
    final v = _pickVariant;
    return Panel(
      title: '3. Products',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final i in _items) _itemRow(i),
          if (_items.isNotEmpty) const Divider(height: 24),
          Autocomplete<Product>(
            key: ValueKey('product-$_productFieldKey'),
            displayStringForOption: (p) => p.name,
            optionsBuilder: (t) {
              final q = t.text.trim().toLowerCase();
              if (q.isEmpty) return const Iterable<Product>.empty();
              return products
                  .where(
                    (p) =>
                        p.name.toLowerCase().contains(q) ||
                        p.brand.toLowerCase().contains(q) ||
                        p.variants.any((v) => v.sku.toLowerCase().contains(q)),
                  )
                  .take(8);
            },
            onSelected: (p) => setState(() {
              _pick = p;
              final inStock = p.variants.where((v) => _available(v) > 0);
              _pickVariant = inStock.isEmpty ? null : inStock.first;
              _qty.text = '1';
            }),
            fieldViewBuilder: (context, c, focus, onSubmit) => TextField(
              controller: c,
              focusNode: focus,
              decoration: const InputDecoration(
                labelText: 'Add a product',
                hintText: 'Search by name, brand or SKU',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
            ),
            optionsViewBuilder: (context, onSelected, options) => _Options(
              children: [
                for (final p in options)
                  ListTile(
                    dense: true,
                    leading: NetThumb(p.imageUrl, size: 36),
                    title: Text(p.name),
                    subtitle: Text(
                      p.totalStock == 0
                          ? 'Out of stock'
                          : '${p.variants.length} size'
                                '${p.variants.length == 1 ? '' : 's'} · '
                                '${p.totalStock} in stock',
                    ),
                    onTap: () => onSelected(p),
                  ),
              ],
            ),
          ),
          if (p != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 260,
                  child: DropdownButtonFormField<ProductVariant>(
                    isExpanded: true,
                    initialValue: v,
                    decoration: const InputDecoration(labelText: 'Size'),
                    items: [
                      for (final x in p.variants)
                        DropdownMenuItem(
                          value: x,
                          enabled: _available(x) > 0,
                          child: Text(
                            '${x.label} · ${qar(x.price)} · '
                            '${_available(x) > 0 ? '${_available(x)} left' : 'out of stock'}',
                            style: AppText.sans(
                              13.5,
                              color: _available(x) > 0
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                    onChanged: (x) => setState(() => _pickVariant = x),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _qty,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Qty (${p.unit.many})',
                    ),
                    onSubmitted: (_) => _addItem(),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: v == null ? null : _addItem,
                    icon: const Icon(LucideIcons.plus, size: 17),
                    label: const Text('Add to order'),
                  ),
                ),
                if (v == null)
                  Text(
                    'Out of stock',
                    style: AppText.sans(13, color: AppColors.error),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(_Item i) {
    final max = i.variant.stock;
    Widget step(IconData icon, VoidCallback? onTap) => IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      visualDensity: VisualDensity.compact,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          NetThumb(i.product.imageUrl, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.product.name,
                  style: AppText.sans(14, weight: FontWeight.w600),
                ),
                Text(
                  '${i.variant.label} · ${qar(i.variant.price)} per '
                  '${i.product.unit.one}',
                  style: AppText.sans(12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          step(
            LucideIcons.minus,
            i.quantity > 1 ? () => setState(() => i.quantity--) : null,
          ),
          SizedBox(
            width: 28,
            child: Text(
              '${i.quantity}',
              textAlign: TextAlign.center,
              style: AppText.sans(14, weight: FontWeight.w700),
            ),
          ),
          step(
            LucideIcons.plus,
            i.quantity < max ? () => setState(() => i.quantity++) : null,
          ),
          SizedBox(
            width: 96,
            child: Text(
              qar(i.total),
              textAlign: TextAlign.right,
              style: AppText.sans(14, weight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => setState(() => _items.remove(i)),
            icon: const Icon(LucideIcons.x, size: 16),
          ),
        ],
      ),
    );
  }

  // ---- Payment and summary ----

  Widget _paymentPanel() => Panel(
    title: '4. Payment',
    child: PaymentTermsPicker(
      method: _payment,
      credit: _credit,
      onChanged: (m, c) => setState(() {
        _payment = m;
        _credit = c;
      }),
    ),
  );

  Widget _summaryPanel() {
    final delivery = context.watch<SettingsStore>().delivery;
    final subtotal = _subtotal;
    final business = _user?.role == UserRole.business;
    final shipping = delivery == null || _items.isEmpty || business
        ? 0.0
        : subtotal >= delivery.freeAbove
        ? 0.0
        : delivery.fee;
    final blocker = _blocker;
    Widget row(String l, String v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l,
              style: AppText.sans(
                bold ? 15 : 13.5,
                weight: bold ? FontWeight.w800 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            v,
            style: AppText.sans(
              bold ? 15 : 13.5,
              weight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Panel(
      title: 'Summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(
            'Subtotal (${_items.fold(0, (s, i) => s + i.quantity)} items)',
            qar(subtotal),
          ),
          row(
            'Delivery',
            delivery == null
                ? '—'
                : shipping == 0
                ? 'FREE'
                : qar(shipping),
          ),
          const Divider(height: 18),
          row('Total', qar(subtotal + shipping), bold: true),
          const SizedBox(height: 10),
          Text(
            delivery == null
                ? 'Delivery charges are not set up yet.'
                : '${business ? 'Business accounts always get free delivery.' : 'Delivery is charged as on the store: free from ${qar(delivery.freeAbove)}.'} '
                      'You can add discounts on the order page once it is '
                      'created.',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error!,
                style: AppText.sans(13, color: AppColors.error),
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: blocker != null || _busy ? null : _create,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.check, size: 17),
              label: const Text('Create order'),
            ),
          ),
          if (blocker != null) ...[
            const SizedBox(height: 8),
            Text(
              blocker,
              textAlign: TextAlign.center,
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// The drop-down list under an autocomplete field.
class _Options extends StatelessWidget {
  const _Options({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320, maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 6),
          shrinkWrap: true,
          children: children,
        ),
      ),
    ),
  );
}
