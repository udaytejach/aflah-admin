import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../services/export_table.dart';
import '../services/exports.dart';
import '../state/catalog_store.dart';
import '../state/content_store.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/batch_widgets.dart';
import '../widgets/common.dart';

/// One line of stock: a batch of a product's size, or that size's units
/// with no batch recorded ([batch] null).
class StockRow {
  const StockRow(this.product, this.variant, this.batch, this.qty);
  final Product product;
  final ProductVariant variant;
  final StockBatch? batch;
  final int qty;

  String get warehouseId => batch?.warehouseId ?? '';
}

/// Every unit in stock, by batch: where it is, when it expires, how many.
List<StockRow> stockRows(Iterable<Product> products) => [
  for (final p in products)
    for (final v in p.variants) ...[
      for (final b in v.batchesByExpiry)
        if (b.qty > 0) StockRow(p, v, b, b.qty),
      if (v.unbatched > 0) StockRow(p, v, null, v.unbatched),
    ],
];

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String _query = '';

  /// A warehouse id, '' for no warehouse, or null for all.
  String? _warehouse;

  /// 'all', 'soon' (within [expiringSoonDays]) or 'expired'.
  String _expiry = 'all';

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogStore>();
    final content = context.watch<ContentStore>();
    final now = context.watch<OrderStore>().today;
    final all = stockRows(catalog.products);
    final q = _query.trim().toLowerCase();
    final rows = all.where((r) {
      if (_warehouse != null && r.warehouseId != _warehouse) return false;
      final days = r.batch?.daysLeft(now);
      if (_expiry == 'soon' &&
          (days == null || days < 0 || days > expiringSoonDays)) {
        return false;
      }
      if (_expiry == 'expired' && (days == null || days >= 0)) return false;
      if (q.isEmpty) return true;
      return r.product.name.toLowerCase().contains(q) ||
          r.variant.sku.toLowerCase().contains(q) ||
          (r.batch?.number.toLowerCase().contains(q) ?? false);
    }).toList();

    int units(Iterable<StockRow> xs) => xs.fold(0, (s, r) => s + r.qty);
    final soon = all.where((r) {
      final d = r.batch?.daysLeft(now);
      return d != null && d >= 0 && d <= expiringSoonDays;
    });
    final expired = all.where((r) => (r.batch?.daysLeft(now) ?? 0) < 0);

    ExportTable table() => ExportTable(
      title: 'Stock by batch',
      headers: const [
        'Product',
        'Size',
        'Barcode / SKU',
        'Batch',
        'Warehouse',
        'Expiry',
        'Quantity',
        'Unit',
      ],
      pdfFlex: const [2.4, 1, 1.6, 1.2, 1.4, 1.1, 0.9, 0.8],
      rows: [
        for (final r in rows)
          [
            r.product.name,
            r.variant.label,
            r.variant.sku,
            r.batch?.number ?? 'No batch',
            content.warehouseName(r.warehouseId),
            r.batch == null ? '' : formatShortDate(r.batch!.expiry),
            r.qty,
            r.product.unit.many,
          ],
      ],
    );

    return PageBody(
      children: [
        PageHeader(
          title: 'Stock',
          subtitle:
              'Every batch in stock: where it is kept, when it expires and '
              'how much is left. Oldest stock is sold first.',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/warehouses'),
              icon: const Icon(LucideIcons.warehouse, size: 17),
              label: const Text('Warehouses'),
            ),
            ExportMenu(
              onExcel: () => Exports.excel(context, [table()], 'stock'),
              onPdf: () => Exports.pdf(
                context,
                [table()],
                'stock',
                title: 'Stock by batch',
                subtitle: 'As of ${formatShortDate(now)}',
              ),
            ),
          ],
        ),
        ResponsiveGrid(
          mobile: 2,
          children: [
            KpiTile(
              label: 'Units in stock',
              value: '${units(all)}',
              icon: LucideIcons.package,
              note: '${all.where((r) => r.batch != null).length} batches',
            ),
            KpiTile(
              label: 'Expiring in $expiringSoonDays days',
              value: '${units(soon)}',
              icon: LucideIcons.calendarClock,
              color: expiringAmber,
              note: '${soon.length} batches',
              onTap: () => setState(() => _expiry = 'soon'),
            ),
            KpiTile(
              label: 'Expired',
              value: '${units(expired)}',
              icon: LucideIcons.triangleAlert,
              color: expiredRed,
              note: '${expired.length} batches',
              onTap: () => setState(() => _expiry = 'expired'),
            ),
            KpiTile(
              label: 'No batch recorded',
              value: '${units(all.where((r) => r.batch == null))}',
              icon: LucideIcons.packageOpen,
              note: 'Older stock',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Panel(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search product, barcode or batch',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                width: 240,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _warehouse,
                  decoration: const InputDecoration(labelText: 'Warehouse'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All warehouses'),
                    ),
                    for (final w in content.warehouses)
                      DropdownMenuItem(value: w.id, child: Text(w.name)),
                    const DropdownMenuItem(
                      value: '',
                      child: Text('No warehouse'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _warehouse = v),
                ),
              ),
              for (final (k, label) in [
                ('all', 'Any expiry'),
                ('soon', 'Expiring soon'),
                ('expired', 'Expired'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _expiry == k,
                  onSelected: (_) => setState(() => _expiry = k),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (rows.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.packageSearch,
              title: 'Nothing here',
              message:
                  'No stock matches. Stock comes in through purchases, or '
                  'by raising a product\'s stock on its page.',
            ),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: AdminTable<StockRow>(
              items: rows,
              minWidth: 1000,
              onTap: (r) => context.go('/products/${r.product.id}'),
              columns: [
                TableCol(
                  'Product',
                  (r) => Row(
                    children: [
                      NetThumb(r.product.imageUrl, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              r.product.name,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.sans(
                                13.5,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${r.variant.label} · ${r.variant.sku}',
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
                  'Batch',
                  (r) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        r.batch?.number ?? 'No batch',
                        style: AppText.sans(
                          13,
                          weight: FontWeight.w600,
                          color: r.batch == null
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                        ),
                      ),
                      if ((r.batch?.source ?? '').isNotEmpty)
                        Text(
                          r.batch!.source,
                          style: AppText.sans(
                            12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  flex: 1.3,
                ),
                TableCol(
                  'Warehouse',
                  (r) => Text(
                    content.warehouseName(r.warehouseId),
                    style: AppText.sans(13),
                  ),
                  flex: 1.4,
                ),
                TableCol(
                  'Expiry',
                  (r) => r.batch == null
                      ? Text('—', style: AppText.sans(13))
                      : ExpiryChip(batch: r.batch!, now: now),
                  flex: 1.4,
                ),
                TableCol(
                  'Quantity',
                  (r) => Text(
                    r.product.unit.count(r.qty),
                    style: AppText.sans(13.5, weight: FontWeight.w700),
                  ),
                  flex: 1,
                  alignEnd: true,
                ),
                TableCol(
                  '',
                  (r) => r.batch == null || content.warehouses.isEmpty
                      ? const SizedBox.shrink()
                      : TextButton.icon(
                          onPressed: () => showMoveBatchDialog(context, r),
                          icon: const Icon(
                            LucideIcons.arrowRightLeft,
                            size: 15,
                          ),
                          label: const Text('Move'),
                        ),
                  width: 100,
                  alignEnd: true,
                ),
              ],
              mobileCard: (r) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${r.product.name} · ${r.variant.label}',
                          style: AppText.sans(13.5, weight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        r.product.unit.count(r.qty),
                        style: AppText.sans(13.5, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.batch == null ? 'No batch' : 'Batch ${r.batch!.number}'}'
                    ' · ${content.warehouseName(r.warehouseId)}',
                    style: AppText.sans(12.5, color: AppColors.textSecondary),
                  ),
                  if (r.batch != null) ExpiryChip(batch: r.batch!, now: now),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Moves some or all of a batch to another warehouse.
Future<void> showMoveBatchDialog(BuildContext context, StockRow r) =>
    showDialog<void>(
      context: context,
      builder: (_) => _MoveDialog(row: r),
    );

class _MoveDialog extends StatefulWidget {
  const _MoveDialog({required this.row});
  final StockRow row;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  late final _qty = TextEditingController(text: '${widget.row.qty}');
  String _to = '';
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  void _move() {
    final r = widget.row;
    final n = int.tryParse(_qty.text.trim()) ?? 0;
    if (n < 1 || n > r.qty) {
      setState(() => _error = 'Between 1 and ${r.qty}');
      return;
    }
    if (_to.isEmpty || _to == r.warehouseId) {
      setState(() => _error = 'Pick another warehouse');
      return;
    }
    final catalog = context.read<CatalogStore>();
    final p = catalog.productById(r.product.id)!.copy();
    final v = p.variants.firstWhere(
      (x) => x.sku == r.variant.sku && x.label == r.variant.label,
    );
    final from = v.batches.firstWhere((b) => b.sameBatch(r.batch!));
    from.qty -= n;
    final moved = StockBatch(
      number: from.number,
      expiry: from.expiry,
      qty: n,
      receivedAt: from.receivedAt,
      source: from.source,
      warehouseId: _to,
    );
    final same = v.batches.where((b) => b.sameBatch(moved)).firstOrNull;
    if (same != null) {
      same.qty += n;
    } else {
      v.batches.add(moved);
    }
    v.batches.removeWhere((b) => b.qty <= 0);
    catalog.upsertProduct(p);
    Navigator.pop(context);
    final names = context.read<ContentStore>();
    showToast(
      context,
      '${p.unit.count(n)} of batch ${from.number} moved to '
      '${names.warehouseName(_to)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final content = context.watch<ContentStore>();
    return AlertDialog(
      title: Text('Move stock', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, minWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${r.product.name} (${r.variant.label}) · batch '
              '${r.batch!.number}\n${r.product.unit.count(r.qty)} in '
              '${content.warehouseName(r.warehouseId)}',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _qty,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'How many (${r.product.unit.many})',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'To warehouse'),
              items: [
                for (final w in content.warehouses)
                  if (w.id != r.warehouseId)
                    DropdownMenuItem(value: w.id, child: Text(w.name)),
              ],
              onChanged: (v) => setState(() => _to = v ?? ''),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppText.sans(13, color: AppColors.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _move, child: const Text('Move')),
      ],
    );
  }
}
