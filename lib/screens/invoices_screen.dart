import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../services/exports.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/invoice_view.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  static const _pageSize = 20;
  String _query = '';
  String _month = 'all'; // 'yyyy-mm'
  String _payment = 'all';
  int _page = 0;
  final _selected = <String>{};

  void _set(VoidCallback f) => setState(() {
    f();
    _page = 0;
    _selected.clear();
  });

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';
  static String _monthLabel(String k) {
    final p = k.split('-');
    return '${_monthNames[int.parse(p[1]) - 1]} ${p[0]}';
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final months = {for (final o in store.orders) _key(o.placedOn)}.toList()
      ..sort((a, b) => b.compareTo(a));
    final q = _query.trim().toLowerCase();
    final list = store.orders.where((o) {
      if (_month != 'all' && _key(o.placedOn) != _month) return false;
      if (_payment == 'void' && o.status != OrderStatus.cancelled) return false;
      if (_payment != 'all' &&
          _payment != 'void' &&
          o.paymentStatus.name != _payment) {
        return false;
      }
      return q.isEmpty ||
          o.invoiceNo.toLowerCase().contains(q) ||
          o.id.toLowerCase().contains(q) ||
          o.customer.name.toLowerCase().contains(q);
    }).toList();
    final pageItems = list.skip(_page * _pageSize).take(_pageSize).toList();
    final selected = list.where((o) => _selected.contains(o.id)).toList();
    final issued = list.where((o) => o.status != OrderStatus.cancelled);
    final billed = issued.fold<double>(0, (s, o) => s + o.total);
    final outstanding = issued
        .where((o) => o.paymentStatus == PaymentStatus.pending)
        .fold<double>(0, (s, o) => s + o.total);
    final period = _month == 'all' ? 'All months' : _monthLabel(_month);

    return PageBody(
      children: [
        PageHeader(
          title: 'Invoices',
          subtitle: 'One invoice is issued per order. Cancelled orders are marked void.',
          actions: [
            ExportMenu(
              label: 'Export register',
              onExcel: () => Exports.excel(
                context,
                [Exports.invoices(list)],
                'invoice_register',
                subtitle: 'Invoice register: $period',
              ),
              onPdf: () => Exports.pdf(
                context,
                [Exports.invoices(list)],
                'invoice_register',
                title: 'Invoice register',
                subtitle:
                    '$period · ${list.length} invoices · billed ${qar(billed)}',
              ),
            ),
            ElevatedButton.icon(
              onPressed: list.isEmpty
                  ? null
                  : () => Exports.invoicePdf(
                      context,
                      selected.isNotEmpty ? selected : list.take(100).toList(),
                    ),
              icon: const Icon(LucideIcons.download, size: 17),
              label: Text(
                selected.isNotEmpty
                    ? 'Download ${selected.length} PDFs'
                    : 'Download all (PDF)',
              ),
            ),
          ],
        ),
        ResponsiveGrid(
          mobile: 1,
          tablet: 3,
          desktop: 3,
          children: [
            KpiTile(
              label: 'Invoices ($period)',
              value: '${list.length}',
              icon: LucideIcons.receipt,
            ),
            KpiTile(
              label: 'Total billed',
              value: qar(billed, decimals: false),
              icon: LucideIcons.banknote,
              color: const Color(0xFF15803D),
            ),
            KpiTile(
              label: 'Awaiting payment',
              value: qar(outstanding, decimals: false),
              icon: LucideIcons.hourglass,
              color: AppColors.accent,
              note: 'Cash / card on delivery',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SearchField(
              hint: 'Search invoice, order or customer',
              onChanged: (v) => _set(() => _query = v),
            ),
            FilterDropdown<String>(
              value: _month,
              icon: LucideIcons.calendar,
              items: {
                'all': 'All months',
                for (final m in months) m: _monthLabel(m),
              },
              onChanged: (v) => _set(() => _month = v),
            ),
            FilterDropdown<String>(
              value: _payment,
              icon: LucideIcons.wallet,
              items: {
                'all': 'Any payment status',
                for (final p in PaymentStatus.values) p.name: p.label,
                'void': 'Void',
              },
              onChanged: (v) => _set(() => _payment = v),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.receipt,
              title: 'No invoices',
              message: 'Nothing matches these filters.',
            ),
          )
        else ...[
          AdminTable<Order>(
            items: pageItems,
            onTap: (o) => showInvoicePreview(context, o),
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
            columns: [
              TableCol(
                'Invoice',
                (o) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      o.invoiceNo,
                      style: AppText.sans(13.5, weight: FontWeight.w700),
                    ),
                    Text(
                      formatShortDate(o.placedOn),
                      style: AppText.sans(12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                flex: 1.5,
              ),
              TableCol(
                'Order',
                (o) => InkWell(
                  onTap: () => context.go('/orders/${o.id}'),
                  child: Text(
                    o.id,
                    style: AppText.sans(
                      13,
                      weight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                flex: 1.2,
              ),
              TableCol(
                'Customer',
                (o) => Text(
                  o.customer.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(13),
                ),
                flex: 1.6,
              ),
              TableCol(
                'Amount',
                (o) => Text(
                  qar(o.total),
                  style: AppText.sans(13.5, weight: FontWeight.w700),
                ),
                flex: 1.1,
                alignEnd: true,
              ),
              TableCol(
                'Status',
                (o) => o.status == OrderStatus.cancelled
                    ? const StatusChip(
                        'Void',
                        AppColors.textSecondary,
                        dense: true,
                      )
                    : StatusChip(
                        o.paymentStatus.label,
                        o.paymentStatus.color,
                        dense: true,
                      ),
                flex: 1,
              ),
              TableCol(
                '',
                (o) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Preview',
                      onPressed: () => showInvoicePreview(context, o),
                      icon: const Icon(LucideIcons.eye, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Download PDF',
                      onPressed: () => Exports.invoicePdf(context, [o]),
                      icon: const Icon(LucideIcons.download, size: 17),
                    ),
                  ],
                ),
                width: 108,
                alignEnd: true,
              ),
            ],
            mobileCard: (o) => Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.invoiceNo,
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                      Text(
                        '${o.id} · ${o.customer.name}',
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        formatShortDate(o.placedOn),
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      o.status == OrderStatus.cancelled
                          ? const StatusChip(
                              'Void',
                              AppColors.textSecondary,
                              dense: true,
                            )
                          : StatusChip(
                              o.paymentStatus.label,
                              o.paymentStatus.color,
                              dense: true,
                            ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      qar(o.total),
                      style: AppText.sans(14, weight: FontWeight.w800),
                    ),
                    IconButton(
                      tooltip: 'Download PDF',
                      onPressed: () => Exports.invoicePdf(context, [o]),
                      icon: const Icon(LucideIcons.download, size: 18),
                    ),
                  ],
                ),
              ],
            ),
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
