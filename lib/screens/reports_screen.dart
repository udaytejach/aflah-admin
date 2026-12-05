import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../services/exports.dart';
import '../state/catalog_store.dart';
import '../state/order_store.dart';
import '../state/sales_report.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

enum _Preset { d7, d30, d90, thisMonth, lastMonth, all, custom }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _Preset _preset = _Preset.d30;
  DateTimeRange? _custom;

  static const _labels = {
    _Preset.d7: 'Last 7 days',
    _Preset.d30: 'Last 30 days',
    _Preset.d90: 'Last 90 days',
    _Preset.thisMonth: 'This month',
    _Preset.lastMonth: 'Last month',
    _Preset.all: 'All time',
    _Preset.custom: 'Custom',
  };

  DateTimeRange _range(OrderStore store) {
    final t = store.today;
    final today = DateTime(t.year, t.month, t.day);
    return switch (_preset) {
      _Preset.d7 => DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      _Preset.d30 => DateTimeRange(
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      _Preset.d90 => DateTimeRange(
        start: today.subtract(const Duration(days: 89)),
        end: today,
      ),
      _Preset.thisMonth => DateTimeRange(
        start: DateTime(today.year, today.month),
        end: today,
      ),
      _Preset.lastMonth => DateTimeRange(
        start: DateTime(today.year, today.month - 1),
        end: DateTime(today.year, today.month, 0),
      ),
      _Preset.all => DateTimeRange(
        start: store.orders.isEmpty ? today : store.orders.last.placedOn,
        end: today,
      ),
      _Preset.custom =>
        _custom ??
            DateTimeRange(
              start: today.subtract(const Duration(days: 29)),
              end: today,
            ),
    };
  }

  Future<void> _pickCustom(OrderStore store) async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026, 1, 1),
      lastDate: store.today,
      initialDateRange: _range(store),
      currentDate: store.today,
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _preset = _Preset.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final catalog = context.watch<CatalogStore>();
    final range = _range(store);
    final r = SalesReport(
      allOrders: store.orders,
      from: range.start,
      to: range.end,
      catalog: catalog,
    );
    final daily = r.daily;
    final rangeLabel = '${formatShortDate(r.from)} – ${formatShortDate(r.to)}';

    final payments = r.byPayment;
    final statuses = r.statusCounts;

    return PageBody(
      children: [
        PageHeader(
          title: 'Reports',
          subtitle:
              'Sales for $rangeLabel · cancelled orders excluded from revenue',
          actions: [
            OutlinedButton.icon(
              onPressed: () => Exports.reportExcel(context, r, r.orders),
              icon: const Icon(LucideIcons.fileSpreadsheet, size: 17),
              label: const Text('Excel report'),
            ),
            ElevatedButton.icon(
              onPressed: () => Exports.reportPdf(context, r),
              icon: const Icon(LucideIcons.fileText, size: 17),
              label: const Text('PDF report'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _Preset.values)
              ChoiceChip(
                label: Text(
                  p == _Preset.custom && _custom != null
                      ? rangeLabel
                      : _labels[p]!,
                ),
                avatar: p == _Preset.custom
                    ? Icon(
                        LucideIcons.calendarRange,
                        size: 15,
                        color: _preset == p
                            ? Colors.white
                            : AppColors.textSecondary,
                      )
                    : null,
                selected: _preset == p,
                showCheckmark: false,
                labelStyle: AppText.sans(
                  13,
                  weight: FontWeight.w600,
                  color: _preset == p ? Colors.white : AppColors.textPrimary,
                ),
                onSelected: (_) => p == _Preset.custom
                    ? _pickCustom(store)
                    : setState(() => _preset = p),
              ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          mobile: 1,
          tablet: 2,
          desktop: 4,
          children: [
            KpiTile(
              label: 'Gross sales',
              value: qar(r.grossSales, decimals: false),
              icon: LucideIcons.banknote,
              note: 'Net ${qar(r.netSales, decimals: false)} excl. delivery',
            ),
            KpiTile(
              label: 'Orders',
              value: '${r.orderCount}',
              icon: LucideIcons.shoppingBag,
              color: const Color(0xFF4B6B8A),
              note: '${r.cancelledCount} cancelled',
            ),
            KpiTile(
              label: 'Average order value',
              value: qar(r.averageOrderValue),
              icon: LucideIcons.receipt,
              color: AppColors.accent,
              note: '${r.unitsSold} units sold',
            ),
            KpiTile(
              label: 'Customers',
              value: '${r.uniqueCustomers}',
              icon: LucideIcons.users,
              color: const Color(0xFF6B8F71),
              note:
                  '${qar(r.pendingCollection, decimals: false)} awaiting payment',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Revenue by day',
          child: daily.isEmpty
              ? const EmptyState(
                  icon: LucideIcons.chartColumn,
                  title: 'No data',
                  message: 'No orders in this period.',
                )
              : BarChart(
                  values: [for (final d in daily) d.revenue],
                  labels: [for (final d in daily) formatDayMonth(d.day)],
                  format: (v) => qar(v),
                  height: 240,
                ),
        ),
        const SizedBox(height: 16),
        _Split(
          left: Panel(
            title: 'Sales by category',
            child: r.byCategory.isEmpty
                ? const Text('No sales in this period.')
                : HBarList(
                    items: [for (final x in r.byCategory) (x.label, x.revenue)],
                    format: (v) => qar(v, decimals: false),
                  ),
          ),
          right: Column(
            children: [
              Panel(
                title: 'Payment methods',
                child: DonutChart(
                  centerLabel: '${r.orderCount}\norders',
                  format: (v) => '${v.round()}',
                  slices: [
                    for (var i = 0; i < payments.length; i++)
                      (
                        payments[i].label,
                        payments[i].orders.toDouble(),
                        DonutChart.palette[i % DonutChart.palette.length],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'Order status (all orders in period)',
                child: Column(
                  children: [
                    for (final s in OrderStatus.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            StatusChip(s.label, s.color, dense: true),
                            const Spacer(),
                            Text(
                              '${statuses[s]}',
                              style: AppText.sans(14, weight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _RankTable(
          title: 'Top products',
          label: 'Product',
          rows: r.byProduct.take(10).toList(),
        ),
        const SizedBox(height: 16),
        _Split(
          left: _RankTable(
            title: 'Sales by area',
            label: 'Area',
            rows: r.byArea,
          ),
          right: _RankTable(
            title: 'Top customers',
            label: 'Customer',
            rows: r.byCustomer.take(8).toList(),
          ),
        ),
      ],
    );
  }
}

class _Split extends StatelessWidget {
  final Widget left;
  final Widget right;
  const _Split({required this.left, required this.right});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 900
        ? Column(children: [left, const SizedBox(height: 16), right])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 16),
              Expanded(child: right),
            ],
          ),
  );
}

class _RankTable extends StatelessWidget {
  final String title;
  final String label;
  final List<ReportRow> rows;
  const _RankTable({
    required this.title,
    required this.label,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (s, r) => s + r.revenue);
    TextStyle head = AppText.sans(
      11.5,
      weight: FontWeight.w700,
      color: AppColors.textSecondary,
      letterSpacing: 0.6,
    );
    return Panel(
      title: title,
      child: rows.isEmpty
          ? const Text('No sales in this period.')
          : Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: 28),
                    Expanded(
                      flex: 4,
                      child: Text(label.toUpperCase(), style: head),
                    ),
                    Expanded(
                      child: Text(
                        'ORDERS',
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'UNITS',
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'REVENUE',
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 18),
                for (var i = 0; i < rows.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: AppText.sans(
                              12.5,
                              weight: FontWeight.w700,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: Text(
                            rows[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(13.5, weight: FontWeight.w600),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${rows[i].orders}',
                            textAlign: TextAlign.right,
                            style: AppText.sans(13),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${rows[i].units}',
                            textAlign: TextAlign.right,
                            style: AppText.sans(13),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '${qar(rows[i].revenue, decimals: false)}  ·  ${total == 0 ? 0 : (rows[i].revenue / total * 100).round()}%',
                            textAlign: TextAlign.right,
                            style: AppText.sans(13, weight: FontWeight.w700),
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
