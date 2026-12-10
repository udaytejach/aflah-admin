import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../state/order_store.dart';
import '../state/profit_report.dart';
import '../state/purchase_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

const _green = Color(0xFF15803D);

enum _Period { thisMonth, lastMonth, last3, thisYear, all }

const _periodLabels = {
  _Period.thisMonth: 'This month',
  _Period.lastMonth: 'Last month',
  _Period.last3: 'Last 3 months',
  _Period.thisYear: 'This year',
  _Period.all: 'All time',
};

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Revenue from delivered orders against purchase costs.
class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key});

  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen> {
  _Period _period = _Period.thisMonth;

  DateTimeRange _range(DateTime now, OrderStore orders, PurchaseStore buys) {
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _Period.thisMonth:
        return DateTimeRange(
          start: DateTime(today.year, today.month),
          end: today,
        );
      case _Period.lastMonth:
        return DateTimeRange(
          start: DateTime(today.year, today.month - 1),
          end: DateTime(today.year, today.month, 0),
        );
      case _Period.last3:
        return DateTimeRange(
          start: DateTime(today.year, today.month - 2),
          end: today,
        );
      case _Period.thisYear:
        return DateTimeRange(start: DateTime(today.year), end: today);
      case _Period.all:
        var first = today;
        for (final o in orders.orders) {
          if (o.placedOn.isBefore(first)) first = o.placedOn;
        }
        for (final p in buys.purchases) {
          if (p.date.isBefore(first)) first = p.date;
        }
        return DateTimeRange(start: first, end: today);
    }
  }

  static String _month(DateTime m) => '${_months[m.month - 1]} ${m.year}';

  static String _signed(double v) => v < 0 ? '−${qar(-v)}' : qar(v);

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrderStore>();
    final buys = context.watch<PurchaseStore>();
    final r = _range(orders.today, orders, buys);
    final report = ProfitReport(
      orders: orders.orders,
      purchases: buys.purchases,
      from: r.start,
      to: r.end,
    );
    final margin = report.margin;
    final profitColor = report.isLoss ? AppColors.error : _green;

    return PageBody(
      children: [
        PageHeader(
          title: 'Profit & loss',
          subtitle: '${formatDate(report.from)} – ${formatDate(report.to)}',
          actions: [
            FilterDropdown<_Period>(
              value: _period,
              icon: LucideIcons.calendar,
              items: _periodLabels,
              onChanged: (v) => setState(() => _period = v),
            ),
            ElevatedButton.icon(
              onPressed: () => context.go('/purchases/new'),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('New purchase'),
            ),
          ],
        ),
        if (buys.error != null) ...[
          Panel(
            child: EmptyState(
              icon: LucideIcons.cloudOff,
              title: 'Purchases unavailable',
              message: buys.error!,
            ),
          ),
          const SizedBox(height: 14),
        ],
        ResponsiveGrid(
          children: [
            KpiTile(
              label: 'Revenue',
              value: qar(report.revenue),
              icon: LucideIcons.wallet,
              note: '${report.sales.length} delivered orders',
            ),
            KpiTile(
              label: 'Purchases',
              value: qar(report.cost),
              icon: LucideIcons.receiptText,
              color: AppColors.accent,
              note: '${report.purchases.length} purchases',
              onTap: () => context.go('/purchases'),
            ),
            KpiTile(
              label: report.isLoss ? 'Loss' : 'Profit',
              value: _signed(report.profit),
              icon: report.isLoss
                  ? LucideIcons.trendingDown
                  : LucideIcons.trendingUp,
              color: profitColor,
              note: 'Revenue minus purchases',
            ),
            KpiTile(
              label: 'Margin',
              value: margin == null
                  ? '—'
                  : '${(margin * 100).toStringAsFixed(1)}%',
              icon: LucideIcons.percent,
              color: profitColor,
              note: 'Profit as a share of revenue',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Revenue counts orders marked delivered in this period, delivery '
          'charges included. Purchases count by their purchase date.'
          '${report.open.isEmpty ? '' : ' Not yet counted: ${report.open.length} open orders worth ${qar(report.openValue)}.'}',
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, c) {
            final months = _MonthsPanel(rows: report.byMonth, month: _month);
            final heads = _HeadersPanel(rows: report.byHeader);
            if (c.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [months, const SizedBox(height: 16), heads],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: months),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: heads),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MonthsPanel extends StatelessWidget {
  const _MonthsPanel({required this.rows, required this.month});
  final List<MonthRow> rows;
  final String Function(DateTime) month;

  @override
  Widget build(BuildContext context) {
    Widget cell(String t, {bool bold = false, Color? color, int flex = 2}) =>
        Expanded(
          flex: flex,
          child: Text(
            t,
            textAlign: flex == 2 ? TextAlign.right : TextAlign.left,
            style: AppText.sans(
              13,
              weight: bold ? FontWeight.w700 : FontWeight.w500,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        );
    final head = AppText.sans(12, color: AppColors.textSecondary);
    return Panel(
      title: 'By month',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(flex: 2, child: Text('Month', style: head)),
              for (final h in ['Revenue', 'Purchases', 'Profit / loss'])
                Expanded(
                  flex: 2,
                  child: Text(h, textAlign: TextAlign.right, style: head),
                ),
            ],
          ),
          const Divider(height: 18),
          for (final m in rows.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      month(m.month),
                      style: AppText.sans(13, weight: FontWeight.w600),
                    ),
                  ),
                  cell(qar(m.revenue)),
                  cell(qar(m.cost)),
                  cell(
                    m.profit < 0 ? '−${qar(-m.profit)}' : qar(m.profit),
                    bold: true,
                    color: m.profit < 0 ? AppColors.error : _green,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HeadersPanel extends StatelessWidget {
  const _HeadersPanel({required this.rows});
  final List<HeaderRow> rows;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Purchase costs by header',
      child: rows.isEmpty
          ? Text(
              'No purchases in this period.',
              style: AppText.sans(13, color: AppColors.textSecondary),
            )
          : Column(
              children: [
                for (final h in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                h.label,
                                style: AppText.sans(
                                  13,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${qar(h.amount)} · '
                              '${(h.share * 100).toStringAsFixed(0)}%',
                              style: AppText.sans(13),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: h.share,
                            minHeight: 6,
                            color: AppColors.accent,
                            backgroundColor: AppColors.border,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
