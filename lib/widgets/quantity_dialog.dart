import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../state/catalog_store.dart';
import '../theme/app_theme.dart';

/// Asks for new quantities on [order]'s items, showing what is in stock.
/// Returns line index → new quantity (0 removes the item), or null.
Future<Map<int, int>?> showQuantityDialog(BuildContext context, Order order) =>
    showDialog<Map<int, int>>(
      context: context,
      builder: (_) => _QuantityDialog(order: order),
    );

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({required this.order});
  final Order order;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final List<int> _qty = [for (final l in widget.order.lines) l.quantity];

  int? _stock(CatalogStore catalog, OrderLine l) {
    final p = catalog.productById(l.productId);
    if (p == null) return null;
    for (final v in p.variants) {
      if (v.label == l.variant) return v.stock;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogStore>();
    final lines = widget.order.lines;
    final changed = [
      for (var i = 0; i < lines.length; i++) _qty[i] != lines[i].quantity,
    ].any((c) => c);
    final allRemoved = _qty.every((q) => q == 0);
    return AlertDialog(
      title: const Text('Change quantities'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'For when there is less in stock than ordered: agree the new '
                'quantities with the customer first. Set 0 to remove an item. '
                'Delivery stays as placed; discounts follow their items.',
                style: AppText.sans(13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              for (final (i, l) in lines.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.name,
                              style: AppText.sans(14, weight: FontWeight.w600),
                            ),
                            Text(
                              '${l.variant} · ordered ${l.quantityText}'
                              '${switch (_stock(catalog, l)) {
                                final s? => ' · $s in stock',
                                null => '',
                              }}',
                              style: AppText.sans(
                                12.5,
                                color: (_stock(catalog, l) ?? 1 << 30) < _qty[i]
                                    ? AppColors.error
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Less ${l.name}',
                        onPressed: _qty[i] == 0
                            ? null
                            : () => setState(() => _qty[i]--),
                        icon: const Icon(LucideIcons.minus, size: 18),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          '${_qty[i]}',
                          key: ValueKey('qty-$i'),
                          textAlign: TextAlign.center,
                          style: AppText.sans(15, weight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'More ${l.name}',
                        onPressed: () => setState(() => _qty[i]++),
                        icon: const Icon(LucideIcons.plus, size: 18),
                      ),
                    ],
                  ),
                ),
              if (allRemoved)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Keep at least one item, or cancel the order instead.',
                    style: AppText.sans(13, color: AppColors.error),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: !changed || allRemoved
              ? null
              : () => Navigator.pop(context, {
                  for (var i = 0; i < lines.length; i++)
                    if (_qty[i] != lines[i].quantity) i: _qty[i],
                }),
          child: const Text('Save quantities'),
        ),
      ],
    );
  }
}
