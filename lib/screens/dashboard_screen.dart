import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../models/product.dart';
import '../state/catalog_store.dart';
import '../state/order_store.dart';
import '../state/sales_report.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import 'orders_screen.dart' show OrderMobileCard, orderColumns;

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final catalog = context.watch<CatalogStore>();
    final today = store.today;
    final cur = SalesReport(
      allOrders: store.orders,
      from: today.subtract(const Duration(days: 29)),
      to: today,
      catalog: catalog,
    );
    final prev = SalesReport(
      allOrders: store.orders,
      from: today.subtract(const Duration(days: 59)),
      to: today.subtract(const Duration(days: 30)),
      catalog: catalog,
    );
    String delta(double a, double b) {
      if (b == 0) return 'vs previous 30 days';
      final p = (a - b) / b * 100;
      return '${p >= 0 ? '▲' : '▼'} ${p.abs().toStringAsFixed(1)}% vs previous 30 days';
    }

    final daily = cur.daily;
    final todayOrders = store.orders
        .where((o) => _sameDay(o.placedOn, today))
        .toList();
    final stockAlerts =
        catalog.products.where((p) => p.isLowStock || p.isOutOfStock).toList()
          ..sort((a, b) => a.totalStock.compareTo(b.totalStock));
    final statusCounts = {
      for (final s in OrderStatus.values) s: store.countWhere(s),
    };

    return PageBody(
      children: [
        PageHeader(
          title: 'Dashboard',
          subtitle:
              'Store performance for the last 30 days · ${formatShortDate(today)}',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/reports'),
              icon: const Icon(LucideIcons.chartColumn, size: 17),
              label: const Text('Full reports'),
            ),
          ],
        ),
        ResponsiveGrid(
          mobile: 1,
          tablet: 2,
          desktop: 4,
          children: [
            KpiTile(
              label: 'Revenue (30 days)',
              value: qar(cur.grossSales, decimals: false),
              icon: LucideIcons.banknote,
              note: delta(cur.grossSales, prev.grossSales),
            ),
            KpiTile(
              label: 'Orders (30 days)',
              value: '${cur.orderCount}',
              icon: LucideIcons.shoppingBag,
              color: const Color(0xFF4B6B8A),
              note: delta(
                cur.orderCount.toDouble(),
                prev.orderCount.toDouble(),
              ),
              onTap: () => context.go('/orders'),
            ),
            KpiTile(
              label: 'Orders to fulfil',
              value: '${store.openCount}',
              icon: LucideIcons.packageOpen,
              color: AppColors.accent,
              note: '${todayOrders.length} placed today',
              onTap: () => context.go('/orders?status=open'),
            ),
            KpiTile(
              label: 'Stock alerts',
              value: '${stockAlerts.length}',
              icon: LucideIcons.triangleAlert,
              color: AppColors.error,
              note:
                  '${catalog.outOfStockCount} out of stock · ${catalog.lowStockCount} low',
              onTap: () => context.go('/products?stock=alerts'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _TwoUp(
          flexLeft: 3,
          left: Panel(
            title: 'Revenue, last 30 days',
            trailing: Text(
              'Avg order ${qar(cur.averageOrderValue)}',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
            child: BarChart(
              values: [for (final d in daily) d.revenue],
              labels: [for (final d in daily) formatDayMonth(d.day)],
              format: (v) => qar(v),
            ),
          ),
          right: Panel(
            title: 'Orders by status',
            child: Column(
              children: [
                for (final s in OrderStatus.values)
                  InkWell(
                    onTap: () => context.go('/orders?status=${s.name}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          StatusChip(s.label, s.color, dense: true),
                          const Spacer(),
                          Text(
                            '${statusCounts[s]}',
                            style: AppText.sans(14, weight: FontWeight.w700),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            LucideIcons.chevronRight,
                            size: 15,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Recent orders',
          trailing: TextButton(
            onPressed: () => context.go('/orders'),
            child: const Text('View all'),
          ),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
          child: AdminTable<Order>(
            items: store.orders.take(6).toList(),
            columns: orderColumns(compact: true),
            mobileCard: (o) => OrderMobileCard(order: o),
            onTap: (o) => context.go('/orders/${o.id}'),
            minWidth: 720,
          ),
        ),
        const SizedBox(height: 16),
        _TwoUp(
          left: Panel(
            title: 'Top products (30 days)',
            child: HBarList(
              items: [
                for (final r in cur.byProduct.take(6)) (r.label, r.revenue),
              ],
              format: (v) => qar(v, decimals: false),
            ),
          ),
          right: Panel(
            title: 'Stock alerts',
            trailing: TextButton(
              onPressed: () => context.go('/products?stock=alerts'),
              child: const Text('Manage'),
            ),
            child: stockAlerts.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.circleCheck,
                    title: 'All stocked up',
                    message: 'No low or out-of-stock products.',
                  )
                : Column(
                    children: [
                      for (final p in stockAlerts.take(6))
                        _StockRow(product: p),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _StockRow extends StatelessWidget {
  final Product product;
  const _StockRow({required this.product});

  @override
  Widget build(BuildContext context) {
    final low = product.variants
        .where((v) => v.stock < lowStockThreshold)
        .toList();
    return InkWell(
      onTap: () => context.go('/products/${product.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            NetThumb(product.imageUrl, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(13.5, weight: FontWeight.w600),
                  ),
                  Text(
                    low.map((v) => '${v.label}: ${v.stock}').join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(
              product.stockLabel,
              product.isOutOfStock ? AppColors.error : AppColors.gold,
              dense: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Two panels side by side on desktop, stacked otherwise.
class _TwoUp extends StatelessWidget {
  final Widget left;
  final Widget right;
  final int flexLeft;
  const _TwoUp({required this.left, required this.right, this.flexLeft = 1});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 900
          ? Column(children: [left, const SizedBox(height: 16), right])
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: flexLeft, child: left),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: right),
                ],
              ),
            ),
    );
  }
}
