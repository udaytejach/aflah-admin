import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../services/exports.dart';
import '../state/catalog_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class ProductsScreen extends StatefulWidget {
  /// 'alerts' shows low + out of stock products.
  final String? initialStock;
  final String? initialCategory;
  const ProductsScreen({super.key, this.initialStock, this.initialCategory});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const _pageSize = 20;
  String _query = '';
  late String _category = widget.initialCategory ?? 'all';
  late String _stock = widget.initialStock ?? 'all';
  String _visibility = 'all';
  String _sub = 'all';
  int _page = 0;
  final _selected = <String>{};

  @override
  void didUpdateWidget(ProductsScreen old) {
    super.didUpdateWidget(old);
    if (old.initialStock != widget.initialStock ||
        old.initialCategory != widget.initialCategory) {
      setState(() {
        _stock = widget.initialStock ?? 'all';
        _category = widget.initialCategory ?? 'all';
        _page = 0;
      });
    }
  }

  void _set(VoidCallback f) => setState(() {
    f();
    _page = 0;
    _selected.clear();
  });

  List<Product> _filter(CatalogStore s) {
    final q = _query.trim().toLowerCase();
    return s.products.where((p) {
      if (_category != 'all' && p.categoryId != _category) return false;
      if (_sub != 'all' && p.subcategory != _sub) return false;
      switch (_stock) {
        case 'in' when p.isOutOfStock || p.isLowStock:
        case 'low' when !p.isLowStock:
        case 'out' when !p.isOutOfStock:
        case 'alerts' when !(p.isLowStock || p.isOutOfStock):
          return false;
      }
      if (_visibility == 'active' && !p.isActive) return false;
      if (_visibility == 'hidden' && p.isActive) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.brand.toLowerCase().contains(q) ||
          p.id.contains(q) ||
          p.variants.any((v) => v.sku.toLowerCase().contains(q));
    }).toList();
  }

  String _summary(CatalogStore s) => [
    _category == 'all' ? 'All categories' : s.categoryName(_category),
    const {
      'all': 'Any stock',
      'in': 'In stock',
      'low': 'Low stock',
      'out': 'Out of stock',
      'alerts': 'Stock alerts',
    }[_stock]!,
    if (_visibility != 'all') _visibility == 'active' ? 'Active' : 'Hidden',
  ].join(' · ');

  Future<void> _delete(List<Product> items) async {
    final store = context.read<CatalogStore>();
    final ok = await confirmDialog(
      context,
      title: items.length == 1
          ? 'Delete "${items.first.name}"?'
          : 'Delete ${items.length} products?',
      message: 'This removes them from the catalog. Past orders keep their line items.',
    );
    if (!ok || !mounted) return;
    store.deleteProducts(items.map((p) => p.id));
    setState(_selected.clear);
    showToast(
      context,
      items.length == 1
          ? 'Product deleted'
          : '${items.length} products deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();
    final list = _filter(store);
    final pageItems = list.skip(_page * _pageSize).take(_pageSize).toList();
    final selected = store.products
        .where((p) => _selected.contains(p.id))
        .toList();

    return PageBody(
      children: [
        PageHeader(
          title: 'Products',
          subtitle:
              '${store.products.length} products · ${store.lowStockCount} low stock · ${store.outOfStockCount} out of stock',
          actions: [
            ExportMenu(
              onExcel: () => Exports.excel(
                context,
                [Exports.products(list, store), Exports.variants(list, store)],
                'products',
                subtitle: 'Products: ${_summary(store)}',
              ),
              onPdf: () => Exports.pdf(
                context,
                [Exports.products(list, store), Exports.variants(list, store)],
                'products',
                title: 'Product catalog',
                subtitle: '${list.length} products · ${_summary(store)}',
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => context.go('/products/new'),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('Add product'),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SearchField(
              hint: 'Search name, ID or SKU',
              onChanged: (v) => _set(() => _query = v),
            ),
            FilterDropdown<String>(
              value: _category,
              icon: LucideIcons.layoutGrid,
              items: {
                'all': 'All categories',
                for (final c in store.categories) c.id: c.shortName,
              },
              onChanged: (v) => _set(() => _category = v),
            ),
            FilterDropdown<String>(
              value: _sub,
              icon: LucideIcons.tags,
              items: {
                'all': 'All sub-categories',
                for (final s in store.allSubcategories) s: s,
              },
              onChanged: (v) => _set(() => _sub = v),
            ),
            FilterDropdown<String>(
              value: _stock,
              icon: LucideIcons.boxes,
              items: const {
                'all': 'Any stock',
                'in': 'In stock',
                'low': 'Low stock',
                'out': 'Out of stock',
                'alerts': 'Stock alerts',
              },
              onChanged: (v) => _set(() => _stock = v),
            ),
            FilterDropdown<String>(
              value: _visibility,
              icon: LucideIcons.eye,
              items: const {
                'all': 'Active & hidden',
                'active': 'Active only',
                'hidden': 'Hidden only',
              },
              onChanged: (v) => _set(() => _visibility = v),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_selected.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_selected.length} selected',
                  style: AppText.sans(14, weight: FontWeight.w700),
                ),
                OutlinedButton(
                  onPressed: () {
                    store.setProductsActive(_selected, true);
                    showToast(
                      context,
                      '${_selected.length} products are now visible in the store',
                    );
                  },
                  child: const Text('Show in store'),
                ),
                OutlinedButton(
                  onPressed: () {
                    store.setProductsActive(_selected, false);
                    showToast(
                      context,
                      '${_selected.length} products hidden from the store',
                    );
                  },
                  child: const Text('Hide from store'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                  onPressed: () => _delete(selected),
                  child: const Text('Delete'),
                ),
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Clear'),
                ),
              ],
            ),
          ),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.packageSearch,
              title: 'No products found',
              message: 'Try a different search or filter.',
            ),
          )
        else ...[
          AdminTable<Product>(
            items: pageItems,
            onTap: (p) => context.go('/products/${p.id}'),
            selected: _selected,
            idOf: (p) => p.id,
            onSelect: (p, v) => setState(
              () => v ? _selected.add(p.id) : _selected.remove(p.id),
            ),
            onSelectAll: (v) => setState(() {
              for (final p in pageItems) {
                v ? _selected.add(p.id) : _selected.remove(p.id);
              }
            }),
            columns: [
              TableCol(
                'Product',
                (p) => Row(
                  children: [
                    NetThumb(p.imageUrl, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(13.5, weight: FontWeight.w700),
                          ),
                          Text(
                            [
                              if (p.brand.isNotEmpty) p.brand,
                              p.variants.isEmpty || p.variants.first.sku.isEmpty
                                  ? p.id
                                  : p.variants.first.sku,
                              if (p.badge != null) p.badge!,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(
                              12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                flex: 3,
              ),
              TableCol(
                'Category',
                (p) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      store.categoryName(p.categoryId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(13),
                    ),
                    if (p.subcategory.isNotEmpty)
                      Text(
                        p.subcategory,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                  ],
                ),
                flex: 1.4,
              ),
              TableCol(
                'Price',
                (p) => Text(
                  p.minPrice == p.maxPrice
                      ? qar(p.minPrice)
                      : '${qar(p.minPrice)} – ${p.maxPrice.toStringAsFixed(2)}',
                  style: AppText.sans(13, weight: FontWeight.w600),
                ),
                flex: 1.6,
              ),
              TableCol(
                'Stock',
                (p) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${p.totalStock} units · ${p.variants.length} sizes',
                      style: AppText.sans(12.5),
                    ),
                    const SizedBox(height: 3),
                    StatusChip(p.stockLabel, _stockColor(p), dense: true),
                  ],
                ),
                flex: 1.4,
              ),
              TableCol(
                'In store',
                (p) => Switch(
                  value: p.isActive,
                  onChanged: (v) {
                    store.setProductsActive([p.id], v);
                    showToast(
                      context,
                      v
                          ? '${p.name} is visible in the store'
                          : '${p.name} hidden from the store',
                    );
                  },
                ),
                flex: 0.8,
              ),
              TableCol(
                '',
                (p) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      onPressed: () => context.go('/products/${p.id}'),
                      icon: const Icon(LucideIcons.pencil, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => _delete([p]),
                      icon: const Icon(
                        LucideIcons.trash2,
                        size: 17,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ),
                width: 108,
                alignEnd: true,
              ),
            ],
            mobileCard: (p) => Row(
              children: [
                NetThumb(p.imageUrl, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                      Text(
                        '${store.categoryName(p.categoryId)} · from ${qar(p.minPrice)}',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusChip(p.stockLabel, _stockColor(p), dense: true),
                          if (!p.isActive)
                            const StatusChip(
                              'Hidden',
                              AppColors.textSecondary,
                              dense: true,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          Pager(
            page: _page,
            pageSize: _pageSize,
            total: list.length,
            onPage: (p) => setState(() => _page = p),
          ),
        ],
      ],
    );
  }

  static Color _stockColor(Product p) => p.isOutOfStock
      ? AppColors.error
      : p.isLowStock
      ? AppColors.gold
      : const Color(0xFF15803D);
}
