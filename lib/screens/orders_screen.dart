import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../services/exports.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

List<TableCol<Order>> orderColumns({bool compact = false}) => [
  TableCol(
    'Order',
    (o) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(o.id, style: AppText.sans(13.5, weight: FontWeight.w700)),
        Text(
          formatDateTime(o.placedOn),
          style: AppText.sans(12, color: AppColors.textSecondary),
        ),
      ],
    ),
    flex: 1.5,
  ),
  TableCol(
    'Customer',
    (o) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          o.customer.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.sans(13.5, weight: FontWeight.w600),
        ),
        Text(
          o.customer.isBusiness
              ? 'Business · ${o.customer.businessName.isEmpty ? o.address.area : o.customer.businessName}'
              : o.address.area,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.sans(12, color: AppColors.textSecondary),
        ),
      ],
    ),
    flex: 1.6,
  ),
  if (!compact)
    TableCol(
      'Items',
      (o) => Text(
        o.partlyReturned
            ? '${o.keptItemCount}/${o.itemCount}'
            : '${o.itemCount}',
        style: AppText.sans(13.5),
      ),
      flex: 0.5,
      alignEnd: true,
    ),
  TableCol(
    'Total',
    (o) => Text(
      qar(o.netTotal),
      style: AppText.sans(13.5, weight: FontWeight.w700),
    ),
    flex: 1,
    alignEnd: true,
  ),
  if (!compact)
    TableCol(
      'Payment',
      (o) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            o.paymentMethod,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.sans(12.5),
          ),
          const SizedBox(height: 3),
          StatusChip(o.paymentLabel, o.paymentStatus.color, dense: true),
        ],
      ),
      flex: 1.5,
    ),
  TableCol(
    'Status',
    (o) => StatusChip(o.status.label, o.status.color, dense: true),
    flex: 1.5,
  ),
];

class OrderMobileCard extends StatelessWidget {
  final Order order;
  const OrderMobileCard({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                o.id,
                style: AppText.sans(14.5, weight: FontWeight.w700),
              ),
            ),
            Text(
              qar(o.netTotal),
              style: AppText.sans(14.5, weight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          '${o.customer.name} · ${o.address.area} · ${o.itemCount} items'
          '${o.partlyReturned ? ' · ${o.returnedUnits} returned' : ''}',
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
        Text(
          formatDateTime(o.placedOn),
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            StatusChip(o.status.label, o.status.color, dense: true),
            StatusChip(o.paymentLabel, o.paymentStatus.color, dense: true),
          ],
        ),
      ],
    );
  }
}

enum DateFilter {
  all('All time'),
  today('Today'),
  week('Last 7 days'),
  month('Last 30 days'),
  quarter('Last 90 days');

  final String label;
  const DateFilter(this.label);

  bool matches(DateTime d, DateTime today) {
    final start = DateTime(today.year, today.month, today.day);
    return switch (this) {
      all => true,
      DateFilter.today => !d.isBefore(start),
      week => !d.isBefore(start.subtract(const Duration(days: 6))),
      month => !d.isBefore(start.subtract(const Duration(days: 29))),
      quarter => !d.isBefore(start.subtract(const Duration(days: 89))),
    };
  }
}

class OrdersScreen extends StatefulWidget {
  /// 'open', or an [OrderStatus] name.
  final String? initialStatus;
  const OrdersScreen({super.key, this.initialStatus});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  static const _pageSize = 20;
  String _query = '';
  String _status = 'all';
  DateFilter _date = DateFilter.all;
  String _payment = 'All payments';
  int _page = 0;
  final _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus ?? 'all';
  }

  @override
  void didUpdateWidget(OrdersScreen old) {
    super.didUpdateWidget(old);
    if (old.initialStatus != widget.initialStatus) {
      setState(() {
        _status = widget.initialStatus ?? 'all';
        _page = 0;
      });
    }
  }

  List<Order> _filter(OrderStore store) {
    final q = _query.trim().toLowerCase();
    return store.orders.where((o) {
      // Returned orders live under Returns.
      if (o.status == OrderStatus.returned) return false;
      if (_status == 'open' && !o.status.isOpen) return false;
      if (_status != 'all' && _status != 'open' && o.status.name != _status) {
        return false;
      }
      if (!_date.matches(o.placedOn, store.today)) return false;
      if (_payment != 'All payments' && o.paymentMethod != _payment) {
        return false;
      }
      if (q.isEmpty) return true;
      return o.id.toLowerCase().contains(q) ||
          o.invoiceNo.toLowerCase().contains(q) ||
          o.customer.name.toLowerCase().contains(q) ||
          o.customer.phone
              .replaceAll(' ', '')
              .contains(q.replaceAll(' ', '')) ||
          o.address.area.toLowerCase().contains(q);
    }).toList();
  }

  void _set(VoidCallback f) => setState(() {
    f();
    _page = 0;
    _selected.clear();
  });

  String get _filterSummary => [
    if (_status != 'all')
      _status == 'open'
          ? 'Open orders'
          : OrderStatus.values.byName(_status).label,
    _date.label,
    if (_payment != 'All payments') _payment,
    if (_query.isNotEmpty) 'Search "$_query"',
  ].join(' · ');

  Future<void> _bulkStatus(OrderStatus s) async {
    final store = context.read<OrderStore>();
    final n = _selected.length;
    final ok = await confirmDialog(
      context,
      title: 'Update $n orders?',
      message:
          'Set the status of $n selected orders to "${s.label}". Customers would be notified once Firebase is connected.',
      confirmLabel: 'Update',
      destructive: s == OrderStatus.cancelled,
    );
    if (!ok || !mounted) return;
    final unpaid = store.orders
        .where((o) => _selected.contains(o.id))
        .where((o) => o.status != s && OrderStore.needsPayment(o, s))
        .length;
    final done = store.bulkUpdateStatus(_selected, s);
    setState(_selected.clear);
    showToast(
      context,
      unpaid > 0
          ? '$done orders marked as ${s.label}. $unpaid not delivered: '
                'mark their payment received first.'
          : '$done orders marked as ${s.label}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final list = _filter(store);
    final pageItems = list.skip(_page * _pageSize).take(_pageSize).toList();
    final payments = {
      'All payments',
      ...store.orders.map((o) => o.paymentMethod),
    };
    final selectedOrders = list.where((o) => _selected.contains(o.id)).toList();

    return PageBody(
      children: [
        PageHeader(
          title: 'Orders',
          subtitle:
              '${store.orders.length - store.returns.length} orders · '
              '${store.openCount} waiting to be fulfilled',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/returns'),
              icon: const Icon(LucideIcons.undo2, size: 17),
              label: Text('Returns (${store.returns.length})'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/orders/deleted'),
              icon: const Icon(LucideIcons.archiveX, size: 17),
              label: const Text('Deleted'),
            ),
            ElevatedButton.icon(
              onPressed: () => context.go('/orders/new'),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('New order'),
            ),
            ExportMenu(
              onExcel: () => Exports.excel(
                context,
                [Exports.orders(list), Exports.orderLines(list)],
                'orders',
                subtitle: 'Orders: $_filterSummary',
              ),
              onPdf: () => Exports.pdf(
                context,
                [Exports.orders(list)],
                'orders',
                title: 'Orders',
                subtitle: '${list.length} orders · $_filterSummary',
              ),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (key, label, count) in [
                ('all', 'All', store.orders.length),
                ('open', 'Open', store.openCount),
                for (final s in OrderStatus.values)
                  if (s != OrderStatus.returned)
                    (s.name, s.label, store.countWhere(s)),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$label ($count)'),
                    selected: _status == key,
                    showCheckmark: false,
                    labelStyle: AppText.sans(
                      13,
                      weight: FontWeight.w600,
                      color: _status == key
                          ? Colors.white
                          : AppColors.textPrimary,
                    ),
                    onSelected: (_) => _set(() => _status = key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SearchField(
              hint: 'Search order, invoice, customer, phone',
              width: 320,
              onChanged: (v) => _set(() => _query = v),
            ),
            FilterDropdown<DateFilter>(
              value: _date,
              items: {for (final d in DateFilter.values) d: d.label},
              icon: LucideIcons.calendar,
              onChanged: (v) => _set(() => _date = v),
            ),
            FilterDropdown<String>(
              value: _payment,
              items: {for (final p in payments) p: p},
              icon: LucideIcons.creditCard,
              onChanged: (v) => _set(() => _payment = v),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_selected.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_selected.length} selected',
                  style: AppText.sans(14, weight: FontWeight.w700),
                ),
                MenuAnchor(
                  menuChildren: [
                    for (final s in OrderStatus.values)
                      if (s != OrderStatus.returned)
                        MenuItemButton(
                          leadingIcon: Icon(
                            Icons.circle,
                            size: 10,
                            color: s.color,
                          ),
                          onPressed: () => _bulkStatus(s),
                          child: Text(s.label),
                        ),
                  ],
                  builder: (context, c, _) => ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () => c.isOpen ? c.close() : c.open(),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: const Text('Update status'),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => Exports.invoicePdf(context, selectedOrders),
                  icon: const Icon(LucideIcons.receipt, size: 16),
                  label: const Text('Invoices PDF'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => Exports.invoicePdf(
                    context,
                    selectedOrders,
                    packingSlip: true,
                  ),
                  icon: const Icon(LucideIcons.packageCheck, size: 16),
                  label: const Text('Packing slips'),
                ),
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Clear'),
                ),
              ],
            ),
          ),
        if (store.loading)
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
              title: 'Orders unavailable',
              message: store.error!,
            ),
          )
        else if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.inbox,
              title: 'No orders found',
              message: 'Try another status, date range or search term.',
            ),
          )
        else ...[
          AdminTable<Order>(
            items: pageItems,
            columns: orderColumns(),
            mobileCard: (o) => OrderMobileCard(order: o),
            onTap: (o) => context.go('/orders/${o.id}'),
            selected: _selected,
            idOf: (o) => o.id,
            onSelect: (o, v) => setState(
              () => v ? _selected.add(o.id) : _selected.remove(o.id),
            ),
            onSelectAll: (v) => setState(() {
              for (final o in pageItems) {
                v ? _selected.add(o.id) : _selected.remove(o.id);
              }
            }),
          ),
          Pager(
            page: _page,
            pageSize: _pageSize,
            total: list.length,
            onPage: (p) => setState(() => _page = p),
          ),
        ],
      ],
    );
  }
}
