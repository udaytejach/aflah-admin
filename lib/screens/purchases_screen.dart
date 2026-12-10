import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/purchase.dart';
import '../state/purchase_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Purchases from suppliers, with their cost headers.
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<PurchaseStore>();
    final q = _query.trim().toLowerCase();
    final list = store.purchases.where((p) {
      if (q.isEmpty) return true;
      return [
        p.id,
        p.supplier,
        p.reference,
        p.notes,
        ...p.lines.map((l) => l.label),
        ...p.items.map((i) => '${i.name} ${i.variant} ${i.sku}'),
      ].any((f) => f.toLowerCase().contains(q));
    }).toList();
    final spent = list.fold<int>(0, (s, p) => s + cents(p.total)) / 100;

    return PageBody(
      children: [
        PageHeader(
          title: 'Purchases',
          subtitle: store.loaded
              ? '${list.length} purchases · ${qar(spent)} spent'
              : 'Stock and costs bought from suppliers',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/profit'),
              icon: const Icon(LucideIcons.trendingUp, size: 17),
              label: const Text('Profit & loss'),
            ),
            ElevatedButton.icon(
              onPressed: () => context.go('/purchases/new'),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('New purchase'),
            ),
          ],
        ),
        SearchField(
          hint: 'Search number, supplier, invoice or header',
          width: 360,
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 14),
        if (!store.loaded)
          const Panel(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (store.error != null)
          Panel(
            child: EmptyState(
              icon: LucideIcons.cloudOff,
              title: 'Purchases unavailable',
              message: store.error!,
            ),
          )
        else if (list.isEmpty)
          Panel(
            child: EmptyState(
              icon: LucideIcons.receiptText,
              title: q.isEmpty ? 'No purchases yet' : 'No matches',
              message: q.isEmpty
                  ? 'Add what you buy from suppliers, with logistics and any '
                        'other costs, to see your profit and loss.'
                  : 'Try another search.',
            ),
          )
        else
          AdminTable<Purchase>(
            items: list,
            minWidth: 820,
            onTap: (p) => showPurchase(context, p),
            columns: [
              TableCol(
                'Purchase',
                (p) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.id,
                      style: AppText.sans(13.5, weight: FontWeight.w700),
                    ),
                    Text(
                      formatDate(p.date),
                      style: AppText.sans(12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                flex: 1.2,
              ),
              TableCol(
                'Supplier',
                (p) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.supplier,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(13.5, weight: FontWeight.w600),
                    ),
                    if (p.reference.isNotEmpty)
                      Text(
                        'Invoice ${p.reference}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                  ],
                ),
                flex: 1.5,
              ),
              TableCol(
                'Bought',
                (p) => Text(
                  p.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
                flex: 2,
              ),
              TableCol(
                'Total',
                (p) => Text(
                  qar(p.total),
                  style: AppText.sans(13.5, weight: FontWeight.w700),
                ),
                alignEnd: true,
              ),
            ],
            mobileCard: (p) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.id,
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      qar(p.total),
                      style: AppText.sans(14, weight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${p.supplier} · ${formatDate(p.date)}',
                  style: AppText.sans(13),
                ),
                Text(
                  p.summary,
                  style: AppText.sans(12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The purchase's details, with a way to delete it.
Future<void> showPurchase(BuildContext context, Purchase p) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Purchase ${p.id}', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, minWidth: 320),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kv('Supplier', p.supplier),
              if (p.reference.isNotEmpty) _kv('Supplier invoice', p.reference),
              _kv('Purchase date', formatDate(p.date)),
              if (p.createdBy.isNotEmpty)
                _kv(
                  'Submitted by',
                  p.createdAt == null
                      ? p.createdBy
                      : '${p.createdBy}, ${formatDateTime(p.createdAt!)}',
                ),
              const Divider(height: 24),
              for (final i in p.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${i.name} (${i.variant})\n'
                          '${i.quantity} × ${qar(i.unitCost)}',
                          style: AppText.sans(14),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(qar(i.amount), style: AppText.sans(14)),
                    ],
                  ),
                ),
              if (p.items.isNotEmpty && p.lines.isNotEmpty)
                const Divider(height: 16),
              for (final l in p.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.label, style: AppText.sans(14))),
                      Text(qar(l.amount), style: AppText.sans(14)),
                    ],
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total (verified)',
                      style: AppText.sans(15, weight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    qar(p.total),
                    style: AppText.sans(15, weight: FontWeight.w800),
                  ),
                ],
              ),
              if (p.notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  p.notes,
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          onPressed: () async {
            final store = ctx.read<PurchaseStore>();
            final ok = await confirmDialog(
              ctx,
              title: 'Delete ${p.id}?',
              message: [
                'Its ${qar(p.total)} will no longer count in profit and loss.',
                if (p.units > 0)
                  'Its ${p.units} ${p.units == 1 ? 'unit' : 'units'} will be '
                      'taken back out of stock.',
                'The number ${p.id} is not reused.',
              ].join(' '),
            );
            if (!ok || !ctx.mounted) return;
            final (message, done) = await store.delete(p);
            if (ctx.mounted) Navigator.pop(ctx);
            if (!context.mounted) return;
            showToast(
              context,
              message,
              icon: done ? null : LucideIcons.circleAlert,
            );
          },
          icon: const Icon(LucideIcons.trash2, size: 16),
          label: const Text('Delete'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

Widget _kv(String k, String v) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 130,
        child: Text(k, style: AppText.sans(13, color: AppColors.textSecondary)),
      ),
      Expanded(child: Text(v, style: AppText.sans(13.5))),
    ],
  ),
);
