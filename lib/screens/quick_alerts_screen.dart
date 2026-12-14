import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../state/credit_report.dart';
import '../state/feedback_store.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/credit_widgets.dart';
import 'stock_alerts_screen.dart';

/// Things that need the admin's attention: customers waiting for stock, and
/// credit orders to collect payment on.
class QuickAlertsScreen extends StatelessWidget {
  const QuickAlertsScreen({super.key, this.tab, this.due});

  /// 'credit' opens the credit alerts.
  final String? tab;

  /// Credit filter: 'overdue', 'soon' or null for all.
  final String? due;

  @override
  Widget build(BuildContext context) {
    final waiting = context.watch<FeedbackStore>().waitingAlerts;
    final orders = context.watch<OrderStore>();
    final credit = creditAlerts(orders.orders).length;
    return DefaultTabController(
      key: ValueKey(tab),
      length: 2,
      initialIndex: tab == 'credit' ? 1 : 0,
      child: Column(
        children: [
          Material(
            color: AppColors.surface,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: AppText.sans(14, weight: FontWeight.w700),
              unselectedLabelStyle: AppText.sans(14),
              onTap: (i) =>
                  context.go(i == 1 ? '/alerts?tab=credit' : '/alerts'),
              tabs: [
                Tab(text: 'Stock alerts${waiting > 0 ? ' ($waiting)' : ''}'),
                Tab(text: 'Credit alerts${credit > 0 ? ' ($credit)' : ''}'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [
                const StockAlertsScreen(),
                _CreditAlerts(due: due),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Delivered credit orders with money to collect, earliest credit date on
/// top, with the phone number to call and a way to record the payment.
class _CreditAlerts extends StatefulWidget {
  const _CreditAlerts({this.due});
  final String? due;

  @override
  State<_CreditAlerts> createState() => _CreditAlertsState();
}

class _CreditAlertsState extends State<_CreditAlerts> {
  late String _due = widget.due ?? 'all';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final now = store.today;
    final all = creditAlerts(store.orders);
    final list = [
      for (final o in all)
        if (switch (_due) {
          'overdue' => o.daysOverdue(now) > 0,
          'soon' => o.daysOverdue(now) <= 0 && o.daysOverdue(now) >= -7,
          _ => true,
        })
          o,
    ];
    final overdue = all.where((o) => o.isOverdue(now)).length;
    return PageBody(
      children: [
        PageHeader(
          title: 'Credit alerts',
          subtitle: '${all.length} credit orders to collect · $overdue overdue',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/outstanding'),
              icon: const Icon(LucideIcons.wallet, size: 17),
              label: const Text('Outstanding by account'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in [
              ('all', 'All'),
              ('overdue', 'Overdue'),
              ('soon', 'Due in 7 days'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _due == key,
                onSelected: (_) => setState(() => _due = key),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (list.isEmpty)
          Panel(
            child: EmptyState(
              icon: LucideIcons.circleCheck,
              title: all.isEmpty ? 'Nothing to collect' : 'None here',
              message: all.isEmpty
                  ? 'Delivered credit orders with money still owed appear '
                        'here, earliest credit date first.'
                  : 'No credit orders match this filter.',
            ),
          )
        else
          for (final o in list) ...[
            _CreditAlertCard(order: o, now: now),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _CreditAlertCard extends StatelessWidget {
  const _CreditAlertCard({required this.order, required this.now});
  final Order order;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final c = o.customer;
    final overdue = o.isOverdue(now);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 44,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: overdue ? overdueRed : dueSoonAmber,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.isBusiness && c.businessName.isNotEmpty
                          ? '${c.businessName} · ${c.name}'
                          : c.name,
                      style: AppText.sans(15, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${o.id} · delivered '
                      '${o.deliveredAt == null ? '' : formatShortDate(o.deliveredAt!)}'
                      ' · ${creditLabel(o.credit!)}',
                      style: AppText.sans(12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    qar(o.outstanding),
                    style: AppText.sans(
                      16,
                      weight: FontWeight.w800,
                      color: overdue ? overdueRed : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  CreditDueChip(order: o, now: now),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (c.phone.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: c.phone));
                    showToast(context, '${c.phone} copied');
                  },
                  icon: const Icon(LucideIcons.phone, size: 16),
                  label: Text(c.phone),
                ),
              ElevatedButton.icon(
                onPressed: () => showSettlementDialog(context, o),
                icon: const Icon(LucideIcons.handCoins, size: 16),
                label: const Text('Record payment'),
              ),
              TextButton(
                onPressed: () => context.go('/orders/${o.id}'),
                child: const Text('View order'),
              ),
              TextButton(
                onPressed: () => context.go(
                  '/statements?account=${Uri.encodeComponent(accountKey(o))}',
                ),
                child: const Text('Statement'),
              ),
              if (o.paid > 0)
                Text(
                  'Received ${qar(o.paid)} of ${qar(o.netTotal)}',
                  style: AppText.sans(12.5, color: AppColors.textSecondary),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
