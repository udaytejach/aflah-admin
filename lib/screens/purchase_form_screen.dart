import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../models/purchase.dart';
import '../state/catalog_store.dart';
import '../state/order_store.dart';
import '../state/purchase_store.dart';
import '../theme/app_theme.dart';
import '../widgets/batch_widgets.dart';
import '../widgets/common.dart';

const _green = Color(0xFF15803D);

final _money = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))];
final _whole = [FilteringTextInputFormatter.digitsOnly];

/// A product row being typed.
class _Item {
  Product? product;
  String? variant;
  final quantity = TextEditingController();
  final cost = TextEditingController();
  final batch = TextEditingController();
  DateTime? expiry;
  String warehouseId = '';
  final key = UniqueKey();

  int? get qty => int.tryParse(quantity.text.trim());
  double? get unitCost => double.tryParse(cost.text.trim());
  double get amount => cents(unitCost ?? 0) * (qty ?? 0) / 100;

  ProductVariant? get size {
    for (final v in product?.variants ?? const <ProductVariant>[]) {
      if (v.label == variant) return v;
    }
    return null;
  }

  void dispose() {
    quantity.dispose();
    cost.dispose();
    batch.dispose();
  }
}

/// A cost header being typed.
class _Line {
  _Line([String label = '']) : label = TextEditingController(text: label);
  final TextEditingController label;
  final amount = TextEditingController();
  final key = UniqueKey();

  double? get value => double.tryParse(amount.text.trim());

  void dispose() {
    label.dispose();
    amount.dispose();
  }
}

/// Records a purchase: supplier, the products bought (added to stock), other
/// costs under headers the admin names, and the supplier's invoice total,
/// which must match.
class PurchaseFormScreen extends StatefulWidget {
  const PurchaseFormScreen({super.key, this.today});

  /// For tests; defaults to the admin panel's clock.
  final DateTime? today;

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _supplier = TextEditingController();
  final _reference = TextEditingController();
  final _deliveryNote = TextEditingController();
  final _notes = TextEditingController();
  final _invoiceTotal = TextEditingController();

  /// The admin panel's clock (the real date outside tests).
  late final DateTime _today = _dayOnly(
    widget.today ?? context.read<OrderStore>().today,
  );
  late DateTime _date = _today;
  final _items = [_Item()];
  final _lines = [_Line('Logistics')];
  bool _saving = false;
  String? _error;

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void dispose() {
    for (final c in [
      _supplier,
      _reference,
      _deliveryNote,
      _notes,
      _invoiceTotal,
    ]) {
      c.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  double get _productsSum =>
      _items.fold<int>(0, (s, i) => s + cents(i.amount)) / 100;
  double get _costsSum =>
      _lines.fold<int>(0, (s, l) => s + cents(l.value ?? 0)) / 100;
  double get _sum => (cents(_productsSum) + cents(_costsSum)) / 100;
  int get _units => _items.fold(0, (s, i) => s + (i.qty ?? 0));

  double? get _entered => double.tryParse(_invoiceTotal.text.trim());
  bool get _matches => _entered != null && cents(_entered!) == cents(_sum);

  void _later(void Function() dispose) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => dispose());

  void _addItem() => setState(() {
    // A new row starts in the same warehouse as the last one.
    _items.add(
      _Item()..warehouseId = _items.isEmpty ? '' : _items.last.warehouseId,
    );
    _error = null;
  });

  void _removeItem(_Item i) {
    setState(() => _items.remove(i));
    _later(i.dispose); // after the row has left the tree
  }

  void _addLine([String label = '']) => setState(() {
    _lines.add(_Line(label));
    _error = null;
  });

  void _removeLine(_Line l) {
    setState(() => _lines.remove(l));
    _later(l.dispose);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: _today,
      currentDate: _today,
    );
    if (d != null) setState(() => _date = d);
  }

  String? _check() {
    if (_items.isEmpty && _lines.isEmpty) {
      return 'Add a product or a cost header';
    }
    final products = <String>{};
    for (final i in _items) {
      if (i.product != null &&
          i.variant != null &&
          !products.add(
            '${i.product!.id}/${i.variant}/'
            '${i.batch.text.trim().toLowerCase()}',
          )) {
        return '${i.product!.name} (${i.variant}), batch '
            '${i.batch.text.trim()}, is listed twice. Combine them.';
      }
    }
    final headers = <String>{};
    for (final l in _lines) {
      final k = l.label.text.trim().toLowerCase();
      if (k.isNotEmpty && !headers.add(k)) {
        return '"${l.label.text.trim()}" is listed twice. Combine them.';
      }
    }
    if (_sum <= 0) return 'The total must be more than QAR 0';
    return null;
  }

  Future<void> _submit() async {
    final formOk = _formKey.currentState?.validate() ?? false;
    setState(() => _error = _check());
    if (!formOk || _error != null) return;
    if (!_matches) {
      showToast(
        context,
        'The invoice total does not match the products and costs',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    final p = NewPurchase(
      supplier: _supplier.text.trim(),
      reference: _reference.text.trim(),
      deliveryNote: _deliveryNote.text.trim(),
      date: _date,
      notes: _notes.text.trim(),
      items: [
        for (final i in _items)
          PurchaseItem(
            productId: i.product!.id,
            name: i.product!.name,
            variant: i.variant!,
            sku: i.size?.sku ?? '',
            quantity: i.qty!,
            unitCost: i.unitCost!,
            batchNumber: i.batch.text.trim(),
            expiry: i.expiry,
            warehouseId: i.warehouseId,
          ),
      ],
      lines: [
        for (final l in _lines) CostLine(l.label.text.trim(), l.value ?? 0),
      ],
      total: _entered!,
    );
    final ok = await confirmDialog(
      context,
      title: 'Submit this purchase?',
      message: [
        '${p.supplier}, ${formatDate(p.date)}: ${qar(p.total)}.',
        if (_units > 0)
          '$_units ${_units == 1 ? 'unit' : 'units'} will be added to stock.',
        'Submitted purchases can\'t be edited; you can delete one (which '
            'takes its units back out of stock) and enter it again.',
      ].join(' '),
      confirmLabel: 'Submit',
      destructive: false,
    );
    if (!ok || !mounted) return;
    final store = context.read<PurchaseStore>();
    final router = GoRouter.of(context);
    setState(() => _saving = true);
    try {
      final message = await store.submit(p);
      if (!mounted) return;
      showToast(context, message);
      router.go('/purchases');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, '$e', icon: LucideIcons.circleAlert);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = Breakpoints.isMobile(context);
    final catalog = context.watch<CatalogStore>().products;
    final known = context.watch<PurchaseStore>().knownHeaders;
    final used = {for (final l in _lines) l.label.text.trim().toLowerCase()};
    final suggestions = known
        .where((h) => !used.contains(h.toLowerCase()))
        .toList();

    Widget pair(Widget a, Widget b) => mobile
        ? Column(children: [a, const SizedBox(height: 12), b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          );

    Widget totalRow(String label, double v, {bool big = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppText.sans(
                big ? 15 : 13.5,
                weight: big ? FontWeight.w700 : FontWeight.w500,
                color: big ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            qar(v),
            style: AppText.sans(
              big ? 18 : 14,
              weight: big ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/purchases'),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('All purchases'),
          ),
        ),
        const PageHeader(
          title: 'New purchase',
          subtitle: 'Products bought go into stock; every cost counts in P&L',
        ),
        Form(
          key: _formKey,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Panel(
                  title: 'Supplier',
                  child: Column(
                    children: [
                      pair(
                        TextFormField(
                          controller: _supplier,
                          decoration: const InputDecoration(
                            labelText: 'Supplier *',
                            prefixIcon: Icon(LucideIcons.building2, size: 18),
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter the supplier'
                              : null,
                        ),
                        TextFormField(
                          controller: _reference,
                          decoration: const InputDecoration(
                            labelText: 'Supplier invoice no. (optional)',
                            prefixIcon: Icon(LucideIcons.hash, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      pair(
                        TextFormField(
                          controller: _deliveryNote,
                          decoration: const InputDecoration(
                            labelText: 'Delivery note no. (optional)',
                            prefixIcon: Icon(LucideIcons.truck, size: 18),
                          ),
                        ),
                        const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),
                      pair(
                        InkWell(
                          onTap: _pickDate,
                          borderRadius: BorderRadius.circular(10),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Purchase date',
                              prefixIcon: Icon(LucideIcons.calendar, size: 18),
                            ),
                            child: Text(formatDate(_date)),
                          ),
                        ),
                        TextFormField(
                          controller: _notes,
                          decoration: const InputDecoration(
                            labelText: 'Notes (optional)',
                            prefixIcon: Icon(LucideIcons.notebookPen, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'Products bought',
                  trailing: TextButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add product'),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Pick each product and size, with the quantity, '
                        'what one unit cost, and the batch no. and expiry '
                        'date printed on it. The quantities are added to '
                        'stock under their batch when you submit.',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final i in _items)
                        _ItemRow(
                          key: i.key,
                          item: i,
                          catalog: catalog,
                          mobile: mobile,
                          today: _today,
                          onChanged: () => setState(() {}),
                          onRemove: () => _removeItem(i),
                        ),
                      if (_items.isEmpty)
                        Text(
                          'No products on this purchase.',
                          style: AppText.sans(
                            13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'Other costs',
                  trailing: TextButton.icon(
                    onPressed: () => _addLine(),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add header'),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Name each cost and its amount: logistics, customs, '
                        'packaging, or anything else.',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final l in _lines)
                        Padding(
                          key: l.key,
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: l.label,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Header',
                                  ),
                                  validator: (v) => (v ?? '').trim().isEmpty
                                      ? 'Name this cost'
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: l.amount,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: _money,
                                  decoration: const InputDecoration(
                                    labelText: 'Amount (QAR)',
                                  ),
                                  validator: (v) =>
                                      double.tryParse((v ?? '').trim()) == null
                                      ? 'Enter an amount'
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: IconButton(
                                  tooltip: 'Remove header',
                                  onPressed: () => _removeLine(l),
                                  icon: const Icon(LucideIcons.x, size: 18),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (suggestions.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Quick add:',
                              style: AppText.sans(
                                12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            for (final h in suggestions)
                              ActionChip(
                                avatar: const Icon(LucideIcons.plus, size: 14),
                                label: Text(h),
                                onPressed: () => _addLine(h),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'Verify and submit',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      totalRow(
                        'Products ($_units ${_units == 1 ? 'unit' : 'units'})',
                        _productsSum,
                      ),
                      totalRow('Other costs', _costsSum),
                      const Divider(height: 18),
                      totalRow('Total', _sum, big: true),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: AppText.sans(13, color: AppColors.error),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Type the total from the supplier\'s invoice. It must '
                        'equal the total above.',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _invoiceTotal,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: _money,
                        decoration: const InputDecoration(
                          labelText: 'Invoice total (QAR) *',
                          prefixIcon: Icon(LucideIcons.shieldCheck, size: 18),
                        ),
                        validator: (v) =>
                            double.tryParse((v ?? '').trim()) == null
                            ? 'Enter the invoice total'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      _VerifyLine(
                        entered: _entered,
                        sum: _sum,
                        matches: _matches,
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          onPressed: _saving ? null : _submit,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(LucideIcons.check, size: 17),
                          label: const Text('Submit purchase'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Product, size, quantity and unit cost for one product bought.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.catalog,
    required this.mobile,
    required this.today,
    required this.onChanged,
    required this.onRemove,
  });

  final _Item item;
  final List<Product> catalog;
  final bool mobile;
  final DateTime today;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final product = Autocomplete<Product>(
      displayStringForOption: (p) => p.name,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        if (q.isEmpty) return catalog.take(8);
        return catalog
            .where(
              (p) =>
                  p.name.toLowerCase().contains(q) ||
                  p.brand.toLowerCase().contains(q) ||
                  p.variants.any((x) => x.sku.toLowerCase().contains(q)),
            )
            .take(8);
      },
      onSelected: (p) {
        i.product = p;
        i.variant = p.variants.length == 1 ? p.variants.first.label : null;
        onChanged();
      },
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340, maxWidth: 480),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 6),
              children: [
                for (final p in options)
                  ListTile(
                    dense: true,
                    leading: NetThumb(p.imageUrl, size: 36),
                    title: Text(
                      p.name,
                      style: AppText.sans(13.5, weight: FontWeight.w600),
                    ),
                    subtitle: _Codes(p),
                    onTap: () => onSelected(p),
                  ),
              ],
            ),
          ),
        ),
      ),
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextFormField(
        controller: controller,
        focusNode: focus,
        onFieldSubmitted: (_) => onSubmit(),
        onChanged: (t) {
          if (i.product != null && t != i.product!.name) {
            i.product = null;
            i.variant = null;
            onChanged();
          }
        },
        decoration: const InputDecoration(
          labelText: 'Product',
          hintText: 'Type a name, brand or barcode',
          prefixIcon: Icon(LucideIcons.search, size: 17),
        ),
        validator: (_) =>
            i.product == null ? 'Pick a product from the list' : null,
      ),
    );
    final size = DropdownButtonFormField<String>(
      key: ValueKey('${i.key}-${i.product?.id}'),
      initialValue: i.variant,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Size'),
      items: [
        for (final v in i.product?.variants ?? const <ProductVariant>[])
          DropdownMenuItem(
            value: v.label,
            child: Text(
              '${v.label} · ${v.stock} in stock',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: i.product == null
          ? null
          : (v) {
              i.variant = v;
              onChanged();
            },
      validator: (v) => i.product != null && v == null ? 'Pick a size' : null,
    );
    final qty = TextFormField(
      controller: i.quantity,
      onChanged: (_) => onChanged(),
      keyboardType: TextInputType.number,
      inputFormatters: _whole,
      decoration: const InputDecoration(labelText: 'Qty'),
      validator: (v) =>
          (int.tryParse((v ?? '').trim()) ?? 0) < 1 ? 'At least 1' : null,
    );
    final batch = BatchNumberField(controller: i.batch, onChanged: onChanged);
    final expiry = ExpiryField(
      key: ValueKey('${i.key}-expiry'),
      today: today,
      initialValue: i.expiry,
      onPicked: (d) {
        i.expiry = d;
        onChanged();
      },
    );
    final warehouse = WarehouseField(
      value: i.warehouseId,
      onChanged: (v) {
        i.warehouseId = v;
        onChanged();
      },
    );
    final sells = i.size?.price;
    final cost = TextFormField(
      controller: i.cost,
      onChanged: (_) => onChanged(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: _money,
      decoration: InputDecoration(
        labelText: 'Unit cost (QAR)',
        helperText: sells == null ? null : 'Sells at ${qar(sells)}',
      ),
      validator: (v) =>
          double.tryParse((v ?? '').trim()) == null ? 'Enter the cost' : null,
    );
    final total = SizedBox(
      width: 96,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(
          qar(i.amount),
          textAlign: TextAlign.right,
          style: AppText.sans(14, weight: FontWeight.w700),
        ),
      ),
    );
    final remove = Padding(
      padding: const EdgeInsets.only(top: 4),
      child: IconButton(
        tooltip: 'Remove product',
        onPressed: onRemove,
        icon: const Icon(LucideIcons.x, size: 18),
      ),
    );

    if (mobile) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: product),
                remove,
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: size),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: qty),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: batch),
                const SizedBox(width: 10),
                Expanded(child: expiry),
              ],
            ),
            const SizedBox(height: 10),
            warehouse,
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cost),
                total,
              ],
            ),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: product),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: size),
              const SizedBox(width: 10),
              SizedBox(width: 80, child: qty),
              remove,
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: batch),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: expiry),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: warehouse),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: cost),
              total,
              const SizedBox(width: 44),
            ],
          ),
        ],
      ),
    );
  }
}

/// A product's codes in the picker: brand, and each size's barcode / SKU.
class _Codes extends StatelessWidget {
  const _Codes(this.p);
  final Product p;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (p.brand.isNotEmpty)
        Text(p.brand, style: AppText.sans(12, color: AppColors.textSecondary)),
      for (final v in p.variants)
        Row(
          children: [
            const Icon(
              LucideIcons.scanBarcode,
              size: 13,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '${v.sku.isEmpty ? 'No code' : v.sku} · ${v.label}',
                overflow: TextOverflow.ellipsis,
                style: AppText.sans(
                  12,
                  weight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

class _VerifyLine extends StatelessWidget {
  const _VerifyLine({
    required this.entered,
    required this.sum,
    required this.matches,
  });
  final double? entered;
  final double sum;
  final bool matches;

  @override
  Widget build(BuildContext context) {
    if (entered == null) return const SizedBox.shrink();
    final diff = (cents(entered!) - cents(sum)) / 100;
    final (icon, color, text) = matches
        ? (LucideIcons.circleCheck, _green, 'Matches the total')
        : (
            LucideIcons.circleAlert,
            AppColors.error,
            'Differs by ${qar(diff.abs())}: products and costs add up to '
                '${qar(sum)}',
          );
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppText.sans(13.5, weight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }
}
