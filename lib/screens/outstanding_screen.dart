import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../services/export_table.dart';
import '../services/exports.dart';
import '../state/credit_report.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/credit_widgets.dart';

/// What every customer and business owes on delivered credit orders.
class OutstandingScreen extends StatelessWidget {
  const OutstandingScreen({super.key});

  static ExportTable table(List<AccountBalance> rows) => ExportTable(
    title: 'Outstanding by account',
    headers: const [
      'Account',
      'Contact',
      'Phone',
      'Email',
      'Open orders',
      'Outstanding',
      'Overdue',
      'Next credit date',
    ],
    moneyColumns: const {5, 6},
    pdfFlex: const [2.4, 1.8, 1.4, 2.2, 0.9, 1.3, 1.3, 1.5],
    pdfColumns: const [0, 2, 4, 5, 6, 7],
    rows: [
      for (final a in rows)
        [
          a.displayName,
          a.customer.name,
          a.customer.phone,
          a.customer.email,
          a.orders.length,
          a.outstanding,
          a.overdue,
          a.nextDue == null ? '-' : formatShortDate(a.nextDue!),
        ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final now = store.today;
    final rows = accountBalances(store.orders, now);
    final total = roundQar(rows.fold<double>(0, (s, a) => s + a.outstanding));
    final overdue = roundQar(rows.fold<double>(0, (s, a) => s + a.overdue));
    final alerts = creditAlerts(store.orders);
    final dueSoon = roundQar(
      alerts
          .where((o) {
            final d = o.daysOverdue(now);
            return d <= 0 && d >= -7;
          })
          .fold<double>(0, (s, o) => s + o.outstanding),
    );

    return PageBody(
      children: [
        PageHeader(
          title: 'Outstanding',
          subtitle: 'Credit owed on delivered orders, by account',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/statements'),
              icon: const Icon(LucideIcons.fileText, size: 17),
              label: const Text('Statement of account'),
            ),
            ExportMenu(
              onExcel: () =>
                  Exports.excel(context, [table(rows)], 'outstanding'),
              onPdf: () => Exports.pdf(
                context,
                [table(rows)],
                'outstanding',
                title: 'Outstanding by account',
                subtitle:
                    'Total ${qar(total)} · overdue ${qar(overdue)} · '
                    'as of ${formatShortDate(now)}',
              ),
            ),
          ],
        ),
        ResponsiveGrid(
          mobile: 2,
          children: [
            KpiTile(
              label: 'Total outstanding',
              value: qar(total),
              icon: LucideIcons.wallet,
              note: '${alerts.length} orders',
            ),
            KpiTile(
              label: 'Overdue',
              value: qar(overdue),
              icon: LucideIcons.triangleAlert,
              color: overdueRed,
              note: 'Past the credit date',
              onTap: () => context.go('/alerts?tab=credit&due=overdue'),
            ),
            KpiTile(
              label: 'Due in 7 days',
              value: qar(dueSoon),
              icon: LucideIcons.calendarClock,
              color: dueSoonAmber,
              onTap: () => context.go('/alerts?tab=credit&due=soon'),
            ),
            KpiTile(
              label: 'Accounts owing',
              value: '${rows.length}',
              icon: LucideIcons.users,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (rows.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.circleCheck,
              title: 'Nothing outstanding',
              message:
                  'Delivered credit orders with money still to collect '
                  'appear here.',
            ),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: AdminTable<AccountBalance>(
              items: rows,
              minWidth: 900,
              onTap: (a) => context.go(
                '/statements?account=${Uri.encodeComponent(a.key)}',
              ),
              columns: [
                TableCol('Account', (a) => _AccountCell(a), flex: 2.4),
                TableCol(
                  'Phone',
                  (a) => SelectableText(
                    a.customer.phone.isEmpty ? '—' : a.customer.phone,
                    style: AppText.sans(13),
                  ),
                  flex: 1.3,
                ),
                TableCol(
                  'Orders',
                  (a) => Text('${a.orders.length}', style: AppText.sans(13)),
                  flex: 0.7,
                ),
                TableCol(
                  'Next credit date',
                  (a) => CreditDueChip(order: a.orders.first, now: now),
                  flex: 1.5,
                ),
                TableCol(
                  'Overdue',
                  (a) => Text(
                    a.overdue == 0 ? '—' : qar(a.overdue),
                    style: AppText.sans(
                      13.5,
                      weight: FontWeight.w700,
                      color: a.overdue == 0
                          ? AppColors.textSecondary
                          : overdueRed,
                    ),
                  ),
                  flex: 1.2,
                  alignEnd: true,
                ),
                TableCol(
                  'Outstanding',
                  (a) => Text(
                    qar(a.outstanding),
                    style: AppText.sans(13.5, weight: FontWeight.w800),
                  ),
                  flex: 1.2,
                  alignEnd: true,
                ),
                TableCol('', (a) => _PayButton(a), width: 176, alignEnd: true),
              ],
              mobileCard: (a) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: _AccountCell(a)),
                      Text(
                        qar(a.outstanding),
                        style: AppText.sans(14.5, weight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CreditDueChip(order: a.orders.first, now: now),
                      _PayButton(a),
                      Text(
                        '${a.orders.length} order'
                        '${a.orders.length == 1 ? '' : 's'}'
                        '${a.overdue > 0 ? ' · ${qar(a.overdue)} overdue' : ''}',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AccountCell extends StatelessWidget {
  const _AccountCell(this.a);
  final AccountBalance a;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(a.displayName, style: AppText.sans(14, weight: FontWeight.w700)),
      Text(
        a.customer.isBusiness
            ? 'Business · ${a.customer.name}'
            : 'Customer · ${a.customer.email}',
        style: AppText.sans(12.5, color: AppColors.textSecondary),
      ),
    ],
  );
}

/// Records one payment across the account's outstanding orders.
class _PayButton extends StatelessWidget {
  const _PayButton(this.a);
  final AccountBalance a;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
    onPressed: () =>
        showAccountPaymentDialog(context, account: a.key, name: a.displayName),
    icon: const Icon(LucideIcons.handCoins, size: 15),
    label: const Text('Record payment'),
  );
}
