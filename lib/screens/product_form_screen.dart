import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../state/catalog_store.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/batch_widgets.dart';
import '../widgets/common.dart';
import '../widgets/image_source_field.dart';
import '../widgets/product_delete.dart';
import 'not_found_screen.dart';

const _badges = ['None', 'Best Seller', 'New Launch'];

/// Add (productId == null) or edit a product.
class ProductFormScreen extends StatefulWidget {
  final String? productId;
  const ProductFormScreen({super.key, this.productId});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _VariantRow {
  final label = TextEditingController();
  final price = TextEditingController();
  final sku = TextEditingController();
  final stock = TextEditingController();

  /// Batch no. and expiry for stock being added.
  final batch = TextEditingController();
  DateTime? expiry;
  String warehouseId = '';

  /// The size as saved, with its batches; null for a new size.
  final ProductVariant? original;

  _VariantRow([this.original]) {
    final v = original;
    if (v != null) {
      label.text = v.label;
      price.text = v.price == 0 ? '' : v.price.toStringAsFixed(2);
      sku.text = v.sku;
      stock.text = '${v.stock}';
    }
  }

  int get before => original?.stock ?? 0;

  /// Units being added (positive) or taken out (negative) by this edit.
  int get change => (int.tryParse(stock.text.trim()) ?? before) - before;

  /// The size's batches after this edit: added stock goes in under the
  /// batch typed; stock taken out leaves the oldest units first.
  List<StockBatch> batchesAfter(int newStock, DateTime now) {
    final b = BatchedStock(before, original?.batches ?? const []);
    final d = newStock - before;
    if (d > 0) {
      b.put(
        d,
        batch: StockBatch(
          number: batch.text.trim(),
          expiry: expiry!,
          qty: d,
          receivedAt: now,
          warehouseId: warehouseId,
        ),
      );
    } else if (d < 0) {
      b.take(-d);
    }
    return b.batches;
  }

  void dispose() {
    for (final c in [label, price, sku, stock, batch]) {
      c.dispose();
    }
  }
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  Product? _draft;
  bool _missing = false;

  final _name = TextEditingController();
  final _short = TextEditingController();
  final _desc = TextEditingController();
  final _region = TextEditingController();
  final _brand = TextEditingController();
  String _subcategory = subcategories.first;
  final _imageInput = TextEditingController();
  final _variants = <_VariantRow>[];
  List<String> _images = [];

  /// Not edited here any more; a product keeps the tags it had.
  Set<String> _tags = {};
  String _categoryId = '';
  String _badge = 'None';
  bool _active = true;
  bool _bestseller = false;
  SaleUnit _unit = SaleUnit.piece;

  bool get _isNew => widget.productId == null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft != null || _missing) return;
    final store = context.read<CatalogStore>();
    final source = _isNew
        ? store.blankProduct()
        : store.productById(widget.productId!)?.copy();
    if (source == null) {
      _missing = true;
      return;
    }
    _draft = source;
    _name.text = source.name;
    _short.text = source.shortDescription;
    _desc.text = source.description;
    _region.text = source.region;
    _brand.text = source.brand;
    if (source.subcategory.isNotEmpty) _subcategory = source.subcategory;
    _images = [...source.imageUrls];
    _tags = {...source.tags};
    _categoryId = source.categoryId;
    // A badge no longer offered (such as Low GI) is dropped on save.
    _badge = _badges.contains(source.badge) ? source.badge! : 'None';
    _active = source.isActive;
    _bestseller = source.isBestseller;
    _unit = source.unit;
    _variants.addAll(source.variants.map(_VariantRow.new));
  }

  @override
  void dispose() {
    for (final c in [_name, _short, _desc, _region, _brand, _imageInput]) {
      c.dispose();
    }
    for (final v in _variants) {
      v.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) {
      showToast(
        context,
        'Please fix the highlighted fields',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    if (_images.isEmpty) {
      showToast(
        context,
        'Add at least one image',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    final store = context.read<CatalogStore>();
    final id = _isNew
        ? store.uniqueId(_name.text, store.products.map((p) => p.id))
        : _draft!.id;
    final code = id.toUpperCase().replaceAll('-', '');
    final now = context.read<OrderStore>().today;
    final product = Product(
      unit: _unit,
      id: id,
      name: _name.text.trim(),
      brand: _brand.text.trim(),
      subcategory: _subcategory,
      sortOrder: _draft?.sortOrder ?? 0,
      categoryId: _categoryId,
      shortDescription: _short.text.trim(),
      description: _desc.text.trim(),
      region: _region.text.trim(),
      imageUrls: _images,
      badge: _badge == 'None' ? null : _badge,
      isActive: _active,
      isBestseller: _bestseller,
      tags: _tags.toList(),
      variants: [
        for (final v in _variants)
          ProductVariant(
            label: v.label.text.trim(),
            price: double.parse(v.price.text.trim()),
            sku: v.sku.text.trim().isEmpty
                ? 'AFL-$code-${v.label.text.trim().replaceAll(' ', '').toUpperCase()}'
                : v.sku.text.trim(),
            stock: int.parse(v.stock.text.trim()),
            batches: v.batchesAfter(int.parse(v.stock.text.trim()), now),
          ),
      ],
    );
    store.upsertProduct(product);
    showToast(context, _isNew ? '"${product.name}" added' : 'Changes saved');
    context.go('/products');
  }

  Future<void> _delete() async {
    if (await deleteProductsChecked(context, [_draft!]) && mounted) {
      context.go('/products');
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    if (_missing) return const NotFoundScreen();
    final store = context.watch<CatalogStore>();
    final wide = MediaQuery.sizeOf(context).width > 1100;

    final details = Panel(
      title: 'Details',
      child: Column(
        children: [
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Product name'),
            validator: _required,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: store.categoryById(_categoryId) == null
                ? null
                : _categoryId,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final c in store.categories)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            validator: (v) => v == null ? 'Choose a category' : null,
            onChanged: (v) => setState(() {
              _categoryId = v ?? _categoryId;
              final options = store.subcategoriesOf(_categoryId);
              if (!options.contains(_subcategory)) {
                _subcategory = options.first;
              }
            }),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _brand,
                  decoration: const InputDecoration(
                    labelText: 'Brand',
                    hintText: 'e.g. Pure & Sure',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey(_categoryId),
                  isExpanded: true,
                  initialValue: _subcategory,
                  decoration: const InputDecoration(labelText: 'Sub-category'),
                  items: [
                    for (final s in {
                      ...store.subcategoriesOf(_categoryId),
                      _subcategory,
                    })
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: (v) =>
                      setState(() => _subcategory = v ?? _subcategory),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _short,
            decoration: const InputDecoration(
              labelText: 'Short description (shown on cards)',
            ),
            validator: _required,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _desc,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Full description (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _region,
            decoration: const InputDecoration(
              labelText: 'Farm origin / region',
              hintText: 'e.g. Anantapur, Andhra Pradesh',
            ),
          ),
        ],
      ),
    );

    final variants = Panel(
      title: 'Sizes, prices & stock',
      trailing: TextButton.icon(
        onPressed: () => setState(() => _variants.add(_VariantRow())),
        icon: const Icon(LucideIcons.plus, size: 16),
        label: const Text('Add size'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Sold by',
                style: AppText.sans(13.5, weight: FontWeight.w600),
              ),
              const SizedBox(width: 12),
              SegmentedButton<SaleUnit>(
                segments: const [
                  ButtonSegment(
                    value: SaleUnit.piece,
                    icon: Icon(LucideIcons.package, size: 16),
                    label: Text('Pieces'),
                  ),
                  ButtonSegment(
                    value: SaleUnit.box,
                    icon: Icon(LucideIcons.box, size: 16),
                    label: Text('Boxes'),
                  ),
                ],
                selected: {_unit},
                onSelectionChanged: (u) => setState(() => _unit = u.first),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Prices and stock count one ${_unit.one}.',
            style: AppText.sans(12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _variants.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _VariantEditor(
                key: ObjectKey(_variants[i]),
                row: _variants[i],
                index: i,
                canRemove: _variants.length > 1,
                unit: _unit,
                today: context.read<OrderStore>().today,
                onChanged: () => setState(() {}),
                onRemove: () => setState(() => _variants.removeAt(i).dispose()),
              ),
            ),
          Text(
            'Leave SKU empty to generate one. Sizes with fewer than '
            '$lowStockThreshold units are flagged as low stock. Stock you '
            'add needs its batch no. and expiry date; stock you take out '
            'leaves the oldest units first.',
            style: AppText.sans(12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );

    final media = Panel(
      title: 'Images',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < _images.length; i++)
                Stack(
                  children: [
                    NetThumb(_images[i], size: 88, radius: 10),
                    if (i == 0)
                      Positioned(
                        left: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Cover',
                            style: AppText.sans(
                              10,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              LucideIcons.x,
                              size: 14,
                              semanticLabel: 'Remove image',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          ImageSourceField(
            controller: _imageInput,
            folder: 'products/${widget.productId ?? 'new'}',
            label: 'Image URL',
            onAdd: (url) => setState(() {
              // The first real photo replaces the stand-in of a new product.
              _images.remove(placeholderImage);
              _images.add(url);
            }),
          ),
        ],
      ),
    );

    final publishing = Panel(
      title: 'Store settings',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Visible in store',
              style: AppText.sans(14, weight: FontWeight.w600),
            ),
            subtitle: Text(
              'Hidden products are kept but not shown to customers',
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Bestseller',
              style: AppText.sans(14, weight: FontWeight.w600),
            ),
            subtitle: Text(
              'Listed first in the store\'s Featured sort, and suggested on other product pages',
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
            value: _bestseller,
            onChanged: (v) => setState(() => _bestseller = v),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _badges.contains(_badge) ? _badge : 'None',
            decoration: const InputDecoration(labelText: 'Badge'),
            items: [
              for (final b in _badges)
                DropdownMenuItem(value: b, child: Text(b)),
            ],
            onChanged: (v) => setState(() => _badge = v ?? 'None'),
          ),
        ],
      ),
    );

    return Form(
      key: _form,
      child: PageBody(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/products'),
              icon: const Icon(LucideIcons.arrowLeft, size: 16),
              label: const Text('All products'),
            ),
          ),
          const SizedBox(height: 6),
          PageHeader(
            title: _isNew ? 'Add product' : 'Edit product',
            subtitle: _isNew ? 'Create a new catalog item' : _draft!.name,
            actions: [
              if (!_isNew)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                  onPressed: _delete,
                  icon: const Icon(LucideIcons.trash2, size: 17),
                  label: const Text('Delete'),
                ),
              OutlinedButton(
                onPressed: () => context.go('/products'),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(LucideIcons.save, size: 17),
                label: Text(_isNew ? 'Create product' : 'Save changes'),
              ),
            ],
          ),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    children: [details, const SizedBox(height: 16), variants],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [media, const SizedBox(height: 16), publishing],
                  ),
                ),
              ],
            )
          else ...[
            details,
            const SizedBox(height: 16),
            variants,
            const SizedBox(height: 16),
            media,
            const SizedBox(height: 16),
            publishing,
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => context.go('/products'),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(LucideIcons.save, size: 17),
                label: Text(_isNew ? 'Create product' : 'Save changes'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VariantEditor extends StatelessWidget {
  final _VariantRow row;
  final int index;
  final bool canRemove;
  final SaleUnit unit;
  final DateTime today;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  const _VariantEditor({
    super.key,
    required this.row,
    required this.index,
    required this.canRemove,
    required this.unit,
    required this.today,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    String? req(String? v) =>
        (v == null || v.trim().isEmpty) ? 'Required' : null;
    final fields = [
      TextFormField(
        controller: row.label,
        decoration: const InputDecoration(labelText: 'Size', hintText: '500 g'),
        validator: req,
      ),
      TextFormField(
        controller: row.price,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Price (QAR)'),
        validator: (v) {
          final d = double.tryParse(v?.trim() ?? '');
          return d == null || d <= 0 ? 'Enter a price' : null;
        },
      ),
      TextFormField(
        controller: row.stock,
        keyboardType: TextInputType.number,
        onChanged: (_) => onChanged(),
        decoration: InputDecoration(labelText: 'Stock (${unit.many})'),
        validator: (v) {
          final n = int.tryParse(v?.trim() ?? '');
          return n == null || n < 0 ? 'Whole number' : null;
        },
      ),
      TextFormField(
        controller: row.sku,
        decoration: const InputDecoration(
          labelText: 'Barcode / SKU (optional)',
        ),
      ),
    ];
    final remove = IconButton(
      tooltip: 'Remove size',
      onPressed: canRemove ? onRemove : null,
      icon: Icon(
        LucideIcons.trash2,
        size: 17,
        color: canRemove ? AppColors.error : AppColors.border,
      ),
    );
    final change = row.change;
    final adding = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text(
          row.before == 0
              ? 'Batch for the ${unit.count(change)} in stock'
              : 'Batch for the ${unit.count(change)} being added',
          style: AppText.sans(12.5, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: BatchNumberField(controller: row.batch)),
            const SizedBox(width: 8),
            Expanded(
              child: ExpiryField(
                today: today,
                initialValue: row.expiry,
                onPicked: (d) => row.expiry = d,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        WarehouseField(
          value: row.warehouseId,
          onChanged: (v) {
            row.warehouseId = v;
            onChanged();
          },
        ),
      ],
    );
    final existing = row.original;
    final batches = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (existing != null &&
            (existing.batches.isNotEmpty || existing.stock > 0)) ...[
          const SizedBox(height: 10),
          Text('In stock', style: AppText.sans(12.5, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          BatchList(variant: existing, now: today, unit: unit),
        ],
        if (change > 0) adding,
        if (change < 0) ...[
          const SizedBox(height: 8),
          Text(
            '${unit.count(-change)} will be taken out, oldest first.',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) => c.maxWidth < 560
                ? Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Size ${index + 1}',
                              style: AppText.sans(13, weight: FontWeight.w700),
                            ),
                          ),
                          remove,
                        ],
                      ),
                      for (final f in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: f,
                        ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: fields[0]),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: fields[1]),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: fields[2]),
                      const SizedBox(width: 8),
                      Expanded(flex: 4, child: fields[3]),
                      remove,
                    ],
                  ),
          ),
          batches,
        ],
      ),
    );
  }
}
