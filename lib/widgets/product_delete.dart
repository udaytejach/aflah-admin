import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../state/catalog_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Deletes [items] after confirming, but only if every one of them has no
/// stock left. Otherwise it shows which products still have stock and deletes
/// nothing. Returns whether the products were deleted.
Future<bool> deleteProductsChecked(
  BuildContext context,
  List<Product> items,
) async {
  final store = context.read<CatalogStore>();
  // Check the saved stock, not unsaved edits on a form.
  final saved = [for (final p in items) store.productById(p.id) ?? p];
  final inStock = saved.where((p) => p.totalStock > 0).toList();
  if (inStock.isNotEmpty) {
    await showProductStockWarning(context, inStock, total: saved.length);
    return false;
  }
  final ok = await confirmDialog(
    context,
    title: saved.length == 1
        ? 'Delete "${saved.first.name}"?'
        : 'Delete ${saved.length} products?',
    message: 'This removes them from the catalog. Past orders keep their line items.',
  );
  if (!ok || !context.mounted) return false;
  store.deleteProducts(saved.map((p) => p.id));
  showToast(
    context,
    saved.length == 1 ? 'Product deleted' : '${saved.length} products deleted',
  );
  return true;
}

/// Explains that [inStock] still hold stock, so nothing can be deleted.
Future<void> showProductStockWarning(
  BuildContext context,
  List<Product> inStock, {
  required int total,
}) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    icon: const Icon(
      Icons.warning_amber_rounded,
      color: AppColors.error,
      size: 36,
    ),
    title: Text(
      total == 1
          ? "Can't delete: stock remaining"
          : "Can't delete these products",
      style: AppText.serif(22),
    ),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              total == 1
                  ? 'A product can only be deleted when its stock is 0.'
                  : '${inStock.length} of the $total selected products still '
                        'have stock. Products can only be deleted when their '
                        'stock is 0. Nothing was deleted.',
              style: AppText.sans(14, height: 1.5),
            ),
            const SizedBox(height: 14),
            for (final p in inStock) _StockLine(p),
            const SizedBox(height: 6),
            Text(
              'Sell or adjust the stock to 0 first, or hide the product '
              'from the store instead.',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    ),
    actions: [
      ElevatedButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('OK'),
      ),
    ],
  ),
);

class _StockLine extends StatelessWidget {
  final Product p;
  const _StockLine(this.p);

  @override
  Widget build(BuildContext context) {
    final sizes = [
      for (final v in p.variants)
        if (v.stock > 0) '${v.label}: ${v.stock}',
    ];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.name,
                  style: AppText.sans(14, weight: FontWeight.w600),
                ),
              ),
              Text(
                '${p.totalStock} in stock',
                style: AppText.sans(
                  13.5,
                  weight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
          if (p.variants.length > 1) ...[
            const SizedBox(height: 4),
            Text(
              sizes.join('  •  '),
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
