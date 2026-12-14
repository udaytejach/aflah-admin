import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../models/order.dart';
import '../services/export_table.dart';
import '../services/exports.dart';
import '../state/credit_report.dart';
import '../state/order_store.dart';
import '../state/user_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/credit_widgets.dart';

/// An account to pull a statement for: a registered user, or someone
/// known only from their orders.
class _Account {
  const _Account(this.key, this.name, this.detail, {this.business = false});
  final String key;
  final String name;
  final String detail;
  final bool business;
}

/// Statement of Account: one customer's or business's orders over a
/// period, with what is outstanding on each and overall, and the payments
/// received.
/// The statement's headline figures for its PDF, as the tiles on screen.
List<SummaryTile> statementSummary(Statement s, DateTime now) => [
  SummaryTile(
    'Billed in period',
    qar(s.billed),
    note: '${s.orders.length} order${s.orders.length == 1 ? '' : 's'}',
  ),
  SummaryTile(
    'Received in period',
    qar(s.paidInPeriod),
    note:
        '${s.settlements.length} payment${s.settlements.length == 1 ? '' : 's'}',
    color: '#15803D',
  ),
  SummaryTile(
    'Outstanding (period)',
    qar(s.outstanding),
    note: 'On orders placed in the period',
    color: '#B45309',
  ),
  SummaryTile(
    'Overall outstanding',
    qar(s.overallOutstanding),
    note: s.overallOverdue(now) > 0
        ? '${qar(s.overallOverdue(now))} overdue'
        : 'Nothing overdue',
    color: '#B91C1C',
  ),
];

/// The balance lines closing the statement PDF.
List<(String, String)> statementClosing(
  Statement s,
  DateTime now,
  String period,
) => [
  ('Billed in period', qar(s.billed)),
  ('Received in period', '-${qar(s.paidInPeriod)}'),
  if (s.refundedInPeriod > 0) ('Refunded in period', qar(s.refundedInPeriod)),
  ('Outstanding for $period', qar(s.outstanding)),
  if (s.overallOverdue(now) > 0)
    ('Overdue (overall)', qar(s.overallOverdue(now))),
  ('Overall outstanding', qar(s.overallOutstanding)),
];

class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key, this.accountKey});

  /// Preselected account ([accountKey] of its orders).
  final String? accountKey;

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  String? _key;
  late DateTime _from;
  late DateTime _to;
  int _fieldKey = 0;

  @override
  void initState() {
    super.initState();
    _key = widget.accountKey;
    final today = DateUtils.dateOnly(context.read<OrderStore>().today);
    _to = today;
    _from = DateTime(today.year, today.month - 1, today.day);
  }

  @override
  void didUpdateWidget(StatementScreen old) {
    super.didUpdateWidget(old);
    if (old.accountKey != widget.accountKey) _key = widget.accountKey;
  }

  List<_Account> _accounts(List<AppUser> users, List<Order> orders) {
    final byKey = <String, _Account>{};
    for (final u in users) {
      final business = u.role == UserRole.business;
      byKey[u.uid] = _Account(
        u.uid,
        business && u.businessName.isNotEmpty ? u.businessName : u.name,
        business ? 'Business · ${u.name} · ${u.email}' : u.email,
        business: business,
      );
    }
    for (final o in orders) {
      final k = accountKey(o);
      byKey.putIfAbsent(
        k,
        () => _Account(
          k,
          o.customer.isBusiness && o.customer.businessName.isNotEmpty
              ? o.customer.businessName
              : o.customer.name,
          o.customer.isBusiness
              ? 'Business · ${o.customer.name} · ${o.customer.email}'
              : o.customer.email,
          business: o.customer.isBusiness,
        ),
      );
    }
    return byKey.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateUtils.dateOnly(DateTime.now()),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Statement period',
    );
    if (r != null) {
      setState(() {
        _from = r.start;
        _to = r.end;
      });
    }
  }

  void _preset(int months) {
    final today = DateUtils.dateOnly(context.read<OrderStore>().today);
    setState(() {
      _to = today;
      _from = DateTime(today.year, today.month - months, today.day);
    });
  }

  static String _terms(Order o) => o.isCredit
      ? 'Credit ${o.credit!.describe(formatShortDate)}'
      : o.paymentMethod;

  static String _due(Order o) => !o.isCredit
      ? '-'
      : o.creditDue == null
      ? '${o.credit!.days} days after delivery'
      : formatShortDate(o.creditDue!);

  List<ExportTable> _tables(Statement s, _Account a) => [
    ExportTable(
      title: 'Orders',
      headers: const [
        'Date',
        'Order',
        'Status',
        'Terms',
        'Credit date',
        'Total',
        'Paid',
        'Outstanding',
      ],
      moneyColumns: const {5, 6, 7},
      pdfFlex: const [1.3, 1.5, 1.4, 1.6, 1.4, 1.2, 1.2, 1.3],
      rows: [
        for (final o in s.orders)
          [
            formatShortDate(o.placedOn),
            o.id,
            o.status.label,
            _terms(o),
            _due(o),
            o.status.isVoid ? 0.0 : o.netTotal,
            o.paid,
            o.outstanding,
          ],
      ],
    ),
    ExportTable(
      title: 'Payments and refunds',
      headers: const ['Date', 'Order', 'Mode', 'Reference', 'Amount'],
      moneyColumns: const {4},
      pdfFlex: const [1.3, 1.5, 1.4, 2.4, 1.3],
      rows: [
        for (final (o, r) in s.refunds)
          [
            formatShortDate(r.at),
            o.id,
            r.full ? 'Refund (returned)' : 'Refund (items returned)',
            r.reason,
            -r.refund,
          ],
        for (final (o, x) in s.settlements)
          [
            formatShortDate(x.at),
            o.id,
            x.mode.label,
            [
              if (x.reference.isNotEmpty) x.reference,
              if (x.isLumpSumPart) 'part of ${qar(x.batchTotal)}',
            ].join(' · '),
            x.amount,
          ],
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrderStore>();
    final now = orders.today;
    final accounts = _accounts(context.watch<UserStore>().users, orders.orders);
    final account = accounts.where((a) => a.key == _key).firstOrNull;
    final s = account == null
        ? null
        : Statement.build(orders.orders, account.key, from: _from, to: _to);
    final period = '${formatShortDate(_from)} – ${formatShortDate(_to)}';

    return PageBody(
      children: [
        PageHeader(
          title: 'Statement of account',
          subtitle: account == null
              ? 'Choose a customer or business to see their statement'
              : '${account.name} · $period',
          actions: [
            if (s != null && s.overallOutstanding > 0)
              ElevatedButton.icon(
                onPressed: () => showAccountPaymentDialog(
                  context,
                  account: account!.key,
                  name: account.name,
                ),
                icon: const Icon(LucideIcons.handCoins, size: 17),
                label: const Text('Record payment'),
              ),
            if (s != null)
              OutlinedButton.icon(
                onPressed: () => Exports.pdf(
                  context,
                  _tables(s, account!),
                  'statement-${account.name}',
                  title: 'Statement of account · ${account.name}',
                  subtitle: period,
                  summary: statementSummary(s, now),
                  closing: statementClosing(s, now, period),
                ),
                icon: const Icon(LucideIcons.download, size: 17),
                label: const Text('Download PDF'),
              ),
          ],
        ),
        Panel(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 360,
                child: account != null
                    ? InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Account',
                          prefixIcon: Icon(LucideIcons.user, size: 18),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                account.name,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.sans(
                                  14,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() {
                                _key = null;
                                _fieldKey++;
                              }),
                              child: const Icon(LucideIcons.x, size: 16),
                            ),
                          ],
                        ),
                      )
                    : Autocomplete<_Account>(
                        key: ValueKey('account-$_fieldKey'),
                        displayStringForOption: (a) => a.name,
                        optionsBuilder: (t) {
                          final q = t.text.trim().toLowerCase();
                          return accounts
                              .where(
                                (a) =>
                                    q.isEmpty ||
                                    a.name.toLowerCase().contains(q) ||
                                    a.detail.toLowerCase().contains(q),
                              )
                              .take(10);
                        },
                        onSelected: (a) => setState(() => _key = a.key),
                        fieldViewBuilder: (context, c, focus, _) => TextField(
                          controller: c,
                          focusNode: focus,
                          decoration: const InputDecoration(
                            labelText: 'Customer or business',
                            prefixIcon: Icon(LucideIcons.search, size: 18),
                          ),
                        ),
                        optionsViewBuilder: (context, onSelected, options) =>
                            Align(
                              alignment: Alignment.topLeft,
                              child: Material(
                                elevation: 6,
                                borderRadius: BorderRadius.circular(10),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 320,
                                    maxWidth: 420,
                                  ),
                                  child: ListView(
                                    shrinkWrap: true,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    children: [
                                      for (final a in options)
                                        ListTile(
                                          dense: true,
                                          leading: Icon(
                                            a.business
                                                ? LucideIcons.building2
                                                : LucideIcons.user,
                                            size: 18,
                                          ),
                                          title: Text(a.name),
                                          subtitle: Text(a.detail),
                                          onTap: () => onSelected(a),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ),
              ),
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(LucideIcons.calendarRange, size: 17),
                label: Text(period),
              ),
              for (final (label, months) in [
                ('1 month', 1),
                ('3 months', 3),
                ('12 months', 12),
              ])
                ActionChip(
                  label: Text(label),
                  onPressed: () => _preset(months),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (s == null)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.fileText,
              title: 'No account chosen',
              message:
                  'Pick a customer or business above. Their orders in the '
                  'period, with the outstanding amount and credit date of '
                  'each, are listed here.',
            ),
          )
        else ...[
          ResponsiveGrid(
            mobile: 2,
            children: [
              KpiTile(
                label: 'Billed in period',
                value: qar(s.billed),
                icon: LucideIcons.receipt,
                note:
                    '${s.orders.length} order${s.orders.length == 1 ? '' : 's'}',
              ),
              KpiTile(
                label: 'Received in period',
                value: qar(s.paidInPeriod),
                icon: LucideIcons.handCoins,
                color: const Color(0xFF15803D),
                note:
                    '${s.settlements.length} payment${s.settlements.length == 1 ? '' : 's'}',
              ),
              KpiTile(
                label: 'Outstanding (period)',
                value: qar(s.outstanding),
                icon: LucideIcons.wallet,
                color: dueSoonAmber,
                note: 'On orders placed in the period',
              ),
              KpiTile(
                label: 'Overall outstanding',
                value: qar(s.overallOutstanding),
                icon: LucideIcons.landmark,
                color: overdueRed,
                note: s.overallOverdue(now) > 0
                    ? '${qar(s.overallOverdue(now))} overdue'
                    : 'Nothing overdue',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Orders',
            padding: s.orders.isEmpty
                ? const EdgeInsets.all(18)
                : const EdgeInsets.fromLTRB(0, 18, 0, 0),
            child: s.orders.isEmpty
                ? Text(
                    'No orders in this period.',
                    style: AppText.sans(13, color: AppColors.textSecondary),
                  )
                : AdminTable<Order>(
                    items: s.orders,
                    minWidth: 980,
                    onTap: (o) => context.go('/orders/${o.id}'),
                    columns: [
                      TableCol(
                        'Date',
                        (o) => Text(
                          formatShortDate(o.placedOn),
                          style: AppText.sans(13),
                        ),
                        flex: 1.1,
                      ),
                      TableCol(
                        'Order',
                        (o) => Text(
                          o.id,
                          style: AppText.sans(13, weight: FontWeight.w700),
                        ),
                        flex: 1.3,
                      ),
                      TableCol(
                        'Status',
                        (o) => StatusChip(
                          o.status.label,
                          o.status.color,
                          dense: true,
                        ),
                        flex: 1.4,
                      ),
                      TableCol(
                        'Terms',
                        (o) => Text(_terms(o), style: AppText.sans(12.5)),
                        flex: 1.4,
                      ),
                      TableCol(
                        'Credit date',
                        (o) => o.isCredit
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_due(o), style: AppText.sans(12.5)),
                                  if (o.outstanding > 0)
                                    CreditDueChip(order: o, now: now),
                                ],
                              )
                            : Text('—', style: AppText.sans(13)),
                        flex: 1.5,
                      ),
                      TableCol(
                        'Total',
                        (o) => Text(
                          qar(o.status.isVoid ? 0 : o.netTotal),
                          style: AppText.sans(13),
                        ),
                        flex: 1.1,
                        alignEnd: true,
                      ),
                      TableCol(
                        'Paid',
                        (o) => Text(qar(o.paid), style: AppText.sans(13)),
                        flex: 1.1,
                        alignEnd: true,
                      ),
                      TableCol(
                        'Outstanding',
                        (o) => Text(
                          qar(o.outstanding),
                          style: AppText.sans(
                            13.5,
                            weight: FontWeight.w800,
                            color: o.isOverdue(now)
                                ? overdueRed
                                : AppColors.textPrimary,
                          ),
                        ),
                        flex: 1.2,
                        alignEnd: true,
                      ),
                    ],
                    mobileCard: (o) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${o.id} · ${formatShortDate(o.placedOn)}',
                                style: AppText.sans(
                                  13.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              qar(o.outstanding),
                              style: AppText.sans(
                                14,
                                weight: FontWeight.w800,
                                color: o.isOverdue(now)
                                    ? overdueRed
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${o.status.label} · ${_terms(o)} · total '
                          '${qar(o.netTotal)} · paid ${qar(o.paid)}',
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (o.isCredit) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Credit date: ${_due(o)}',
                            style: AppText.sans(12.5),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Payments and refunds',
            child: s.settlements.isEmpty && s.refunds.isEmpty
                ? Text(
                    'No payments in this period.',
                    style: AppText.sans(13, color: AppColors.textSecondary),
                  )
                : Column(
                    children: [
                      for (final (o, r) in s.refunds)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.undo2,
                                size: 16,
                                color: AppColors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${formatShortDate(r.at)} · '
                                  '${o.id} · Refund for return · '
                                  '${r.reason}',
                                  style: AppText.sans(13),
                                ),
                              ),
                              Text(
                                '-${qar(r.refund)}',
                                style: AppText.sans(
                                  13.5,
                                  weight: FontWeight.w700,
                                  color: AppColors.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final (o, x) in s.settlements)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Icon(
                                x.mode == SettlementMode.cash
                                    ? LucideIcons.banknote
                                    : LucideIcons.landmark,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${formatShortDate(x.at)} · ${o.id} · '
                                  '${x.mode.label}'
                                  '${x.reference.isEmpty ? '' : ' · ${x.reference}'}'
                                  '${x.isLumpSumPart ? ' · part of ${qar(x.batchTotal)}' : ''}',
                                  style: AppText.sans(13),
                                ),
                              ),
                              Text(
                                qar(x.amount),
                                style: AppText.sans(
                                  13.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}
