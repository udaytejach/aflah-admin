import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// The log of deleted orders: what was deleted, why, by whom and when.
class DeletedOrdersScreen extends StatelessWidget {
  const DeletedOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final list = context.watch<OrderStore>().deleted;
    String customer(Order o) =>
        o.customer.isBusiness && o.customer.businessName.isNotEmpty
        ? o.customer.businessName
        : o.customer.name;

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
        PageHeader(
          title: 'Deleted orders',
          subtitle:
              '${list.length} deleted · kept with the reason, for the '
              'record. Their order numbers are not reused.',
        ),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.archiveX,
              title: 'Nothing deleted',
              message:
                  'Orders you delete are listed here with the reason you '
                  'gave.',
            ),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: AdminTable<DeletedOrder>(
              items: list,
              minWidth: 960,
              columns: [
                TableCol(
                  'Order',
                  (d) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        d.order.id,
                        style: AppText.sans(13.5, weight: FontWeight.w700),
                      ),
                      Text(
                        'Was ${d.order.status.label}',
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  flex: 1.3,
                ),
                TableCol(
                  'Customer',
                  (d) => Text(customer(d.order), style: AppText.sans(13)),
                  flex: 1.5,
                ),
                TableCol(
                  'Total',
                  (d) => Text(qar(d.order.total), style: AppText.sans(13)),
                  flex: 1,
                  alignEnd: true,
                ),
                TableCol(
                  'Reason',
                  (d) => Text(d.record.reason, style: AppText.sans(13)),
                  flex: 2.6,
                ),
                TableCol(
                  'Deleted',
                  (d) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatDateTime(d.record.at),
                        style: AppText.sans(12.5),
                      ),
                      Text(
                        d.record.by,
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  flex: 1.7,
                ),
              ],
              mobileCard: (d) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${d.order.id} · ${customer(d.order)}',
                          style: AppText.sans(13.5, weight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        qar(d.order.total),
                        style: AppText.sans(13.5, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(d.record.reason, style: AppText.sans(13)),
                  Text(
                    '${formatDateTime(d.record.at)} · ${d.record.by}',
                    style: AppText.sans(12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
