import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Returns after delivery, whole orders or some of their items: the items
/// went back into stock and no longer count as sales.
class ReturnsScreen extends StatelessWidget {
  const ReturnsScreen({super.key});

  static String _customer(Order o) =>
      o.customer.isBusiness && o.customer.businessName.isNotEmpty
      ? o.customer.businessName
      : o.customer.name;

  static String _items(Order o, ReturnRecord r) => [
    for (final i in r.items)
      '${o.lines[i.line].unit.count(i.qty)} ${o.lines[i.line].name}',
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final list = store.returns;
    final value = roundQar(list.fold<double>(0, (s, x) => s + x.$2.value));
    final refunds = roundQar(list.fold<double>(0, (s, x) => s + x.$2.refund));
    final units = list.fold<int>(0, (s, x) => s + x.$2.units);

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
        const PageHeader(
          title: 'Returns',
          subtitle:
              'Items taken back after delivery: restocked, no longer '
              'counted as sales',
        ),
        ResponsiveGrid(
          mobile: 2,
          children: [
            KpiTile(
              label: 'Returns',
              value: '${list.length}',
              icon: LucideIcons.undo2,
              note: '${list.map((x) => x.$1.id).toSet().length} orders',
            ),
            KpiTile(
              label: 'Sales value returned',
              value: qar(value),
              icon: LucideIcons.receipt,
              note: 'Taken out of sales and profit',
            ),
            KpiTile(
              label: 'Refunds',
              value: qar(refunds),
              icon: LucideIcons.handCoins,
              color: AppColors.error,
              note: 'Paid by customers, to pay back',
            ),
            KpiTile(
              label: 'Units restocked',
              value: '$units',
              icon: LucideIcons.packagePlus,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.undo2,
              title: 'No returns',
              message:
                  'Open a delivered order and choose Return items to take '
                  'some or all of it back. Each return is listed here.',
            ),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: AdminTable<(Order, ReturnRecord)>(
              items: list,
              minWidth: 1040,
              onTap: (x) => context.go('/orders/${x.$1.id}'),
              columns: [
                TableCol(
                  'Order',
                  (x) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        x.$1.id,
                        style: AppText.sans(13.5, weight: FontWeight.w700),
                      ),
                      Text(
                        x.$2.full ? 'Whole order' : 'Part',
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  flex: 1.2,
                ),
                TableCol(
                  'Customer',
                  (x) => Text(_customer(x.$1), style: AppText.sans(13)),
                  flex: 1.4,
                ),
                TableCol(
                  'Returned',
                  (x) =>
                      Text(formatShortDate(x.$2.at), style: AppText.sans(13)),
                  flex: 1,
                ),
                TableCol(
                  'Items',
                  (x) => Text(
                    _items(x.$1, x.$2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(13),
                  ),
                  flex: 2,
                ),
                TableCol(
                  'Reason',
                  (x) => Text(
                    x.$2.reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(13),
                  ),
                  flex: 1.8,
                ),
                TableCol(
                  'Value',
                  (x) => Text(qar(x.$2.value), style: AppText.sans(13)),
                  flex: 1,
                  alignEnd: true,
                ),
                TableCol(
                  'Refund',
                  (x) {
                    final r = x.$2.refund;
                    return Text(
                      r > 0 ? qar(r) : '—',
                      style: AppText.sans(
                        13.5,
                        weight: FontWeight.w700,
                        color: r > 0
                            ? AppColors.error
                            : AppColors.textSecondary,
                      ),
                    );
                  },
                  flex: 1,
                  alignEnd: true,
                ),
              ],
              mobileCard: (x) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${x.$1.id} · ${_customer(x.$1)}',
                          style: AppText.sans(13.5, weight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        qar(x.$2.value),
                        style: AppText.sans(14, weight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(_items(x.$1, x.$2), style: AppText.sans(13)),
                  Text(
                    '${formatShortDate(x.$2.at)} · ${x.$2.reason}',
                    style: AppText.sans(12.5, color: AppColors.textSecondary),
                  ),
                  if (x.$2.refund > 0)
                    Text(
                      'Refund ${qar(x.$2.refund)}',
                      style: AppText.sans(
                        12.5,
                        weight: FontWeight.w700,
                        color: AppColors.error,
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
