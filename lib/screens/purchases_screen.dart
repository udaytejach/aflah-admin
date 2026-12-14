import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/purchase.dart';
import '../state/purchase_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/purchase_view.dart';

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

/// The purchase as a purchase order document, with a way to delete it.
Future<void> showPurchase(BuildContext context, Purchase p) =>
    showPurchaseDocument(
      context,
      p,
      onDelete: (ctx) async {
        final store = ctx.read<PurchaseStore>();
        final ok = await confirmDialog(
          ctx,
          title: 'Delete ${p.id}?',
          message: [
            'Its ${qar(p.total)} will no longer count in profit and loss.',
            if (p.units > 0)
              'Its ${p.units} ${p.units == 1 ? 'unit' : 'units'} will be '
                  'taken back out of stock, from its own batches first.',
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
    );
