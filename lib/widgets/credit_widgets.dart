import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/new_order.dart' show paymentMethods;
import '../models/order.dart';
import '../state/credit_report.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

const overdueRed = Color(0xFFB91C1C);
const dueSoonAmber = Color(0xFFB45309);

/// e.g. "Credit · 30 days" or "Credit · until 15 Jan 2027".
String creditLabel(CreditTerms t) => 'Credit · ${t.describe(formatShortDate)}';

/// "Overdue 5 days", "Due today", "Due in 3 days" or "Due 15 Jan 2027",
/// coloured by urgency. For a days-based order not yet delivered: "Due
/// 30 days after delivery".
class CreditDueChip extends StatelessWidget {
  const CreditDueChip({super.key, required this.order, required this.now});
  final Order order;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final due = order.creditDue;
    if (due == null) {
      final days = order.credit?.days;
      return StatusChip(
        days == null ? 'No credit date' : 'Due $days days after delivery',
        AppColors.textSecondary,
        dense: true,
      );
    }
    final late = order.daysOverdue(now);
    final owing = order.balance > 0;
    final (label, color) = !owing
        ? ('Settled', const Color(0xFF15803D))
        : late > 0
        ? ('Overdue $late day${late == 1 ? '' : 's'}', overdueRed)
        : late == 0
        ? ('Due today', dueSoonAmber)
        : late >= -7
        ? ('Due in ${-late} day${late == -1 ? '' : 's'}', dueSoonAmber)
        : ('Due ${formatShortDate(due)}', AppColors.textSecondary);
    return StatusChip(label, color, dense: true);
  }
}

/// Pay now (cash or card on delivery) or credit on 30 / 45 days or until a
/// date.
class PaymentTermsPicker extends StatelessWidget {
  const PaymentTermsPicker({
    super.key,
    required this.method,
    required this.credit,
    required this.onChanged,
  });

  /// A [paymentMethods] entry, or [creditMethod].
  final String method;
  final CreditTerms? credit;
  final void Function(String method, CreditTerms? credit) onChanged;

  Future<void> _pickDate(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final d = await showDatePicker(
      context: context,
      initialDate: credit?.until ?? today.add(const Duration(days: 30)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Pay by',
    );
    if (d != null) onChanged(creditMethod, CreditTerms.until(d));
  }

  @override
  Widget build(BuildContext context) {
    final isCredit = method == creditMethod;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: method,
          onChanged: (v) {
            if (v == null) return;
            onChanged(
              v,
              v == creditMethod ? credit ?? CreditTerms.presets.first : null,
            );
          },
          child: Column(
            children: [
              for (final m in paymentMethods)
                RadioListTile<String>(
                  value: m,
                  contentPadding: EdgeInsets.zero,
                  title: Text(m),
                  subtitle: const Text('Pay now, on delivery'),
                ),
              const RadioListTile<String>(
                value: creditMethod,
                contentPadding: EdgeInsets.zero,
                title: Text(creditMethod),
                subtitle: Text('Pay later, by the credit date'),
              ),
            ],
          ),
        ),
        if (isCredit) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in CreditTerms.presets)
                ChoiceChip(
                  label: Text('${t.days} days'),
                  selected: credit == t,
                  onSelected: (_) => onChanged(creditMethod, t),
                ),
              ChoiceChip(
                avatar: Icon(
                  LucideIcons.calendar,
                  size: 15,
                  color: credit?.until != null
                      ? Colors.white
                      : AppColors.textPrimary,
                ),
                label: Text(
                  credit?.until == null
                      ? 'Choose date'
                      : 'Until ${formatShortDate(credit!.until!)}',
                ),
                selected: credit?.until != null,
                onSelected: (_) => _pickDate(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            credit?.until != null
                ? 'Payment is due by this date.'
                : 'Days count from delivery, when the invoice is issued.',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

/// Changes an order between pay now and credit.
/// Changes how [o] is paid. With [startOnCredit] the dialog opens on
/// credit, for a pay-now order about to be delivered on credit.
Future<void> showPaymentTermsDialog(
  BuildContext context,
  Order o, {
  bool startOnCredit = false,
}) async {
  var method = o.isCredit || startOnCredit
      ? creditMethod
      : (paymentMethods.contains(o.paymentMethod)
            ? o.paymentMethod
            : paymentMethods.first);
  CreditTerms? credit =
      o.credit ?? (startOnCredit ? CreditTerms.presets.first : null);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Payment type', style: AppText.serif(22)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, minWidth: 320),
          child: SingleChildScrollView(
            child: PaymentTermsPicker(
              method: method,
              credit: credit,
              onChanged: (m, c) => setState(() {
                method = m;
                credit = c;
              }),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final err = context.read<OrderStore>().setPaymentTerms(
    o,
    method == creditMethod ? credit : null,
    payNowMethod: method == creditMethod ? paymentMethods.first : method,
  );
  showToast(
    context,
    err ??
        (o.isCredit
            ? '${o.id} is now on ${creditLabel(o.credit!).toLowerCase()}'
            : '${o.id} is now pay now (${o.paymentMethod})'),
    icon: err == null ? null : LucideIcons.info,
  );
}

/// Records a payment received against a credit order: full or partial,
/// by cash or bank transfer.
Future<void> showSettlementDialog(BuildContext context, Order o) =>
    showDialog<void>(
      context: context,
      builder: (_) => _SettlementDialog(order: o),
    );

class _SettlementDialog extends StatefulWidget {
  const _SettlementDialog({required this.order});
  final Order order;

  @override
  State<_SettlementDialog> createState() => _SettlementDialogState();
}

class _SettlementDialogState extends State<_SettlementDialog> {
  late final _amount = TextEditingController(
    text: widget.order.balance.toStringAsFixed(2),
  );
  final _reference = TextEditingController();
  SettlementMode _mode = SettlementMode.cash;
  late DateTime _date = DateUtils.dateOnly(context.read<OrderStore>().today);
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  void _save() {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final now = context.read<OrderStore>().today;
    // The date picked, at the current time when it is today.
    final at = DateUtils.isSameDay(_date, now)
        ? now
        : DateTime(_date.year, _date.month, _date.day, 12);
    final err = context.read<OrderStore>().recordSettlement(
      widget.order,
      amount: amount,
      mode: _mode,
      at: at,
      reference: _reference.text,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context);
    final o = widget.order;
    showToast(
      context,
      o.balance == 0
          ? '${qar(amount)} received · ${o.id} is settled'
          : '${qar(amount)} received · ${qar(o.balance)} still due',
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final after = roundQar(o.balance - amount);
    return AlertDialog(
      title: Text('Record payment', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, minWidth: 320),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${o.id} · ${o.customer.name}\n'
                'Total ${qar(o.netTotal)} · paid ${qar(o.paid)} · '
                'due ${qar(o.balance)}',
                style: AppText.sans(13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Amount received (QAR)',
                  helperText:
                      'Less than the full amount records a partial '
                      'payment.',
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 14),
              Text('Payment mode', style: AppText.sans(13)),
              const SizedBox(height: 6),
              SegmentedButton<SettlementMode>(
                segments: const [
                  ButtonSegment(
                    value: SettlementMode.cash,
                    icon: Icon(LucideIcons.banknote, size: 16),
                    label: Text('Cash'),
                  ),
                  ButtonSegment(
                    value: SettlementMode.bankTransfer,
                    icon: Icon(LucideIcons.landmark, size: 16),
                    label: Text('Bank Transfer'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reference,
                      decoration: InputDecoration(
                        labelText: _mode == SettlementMode.bankTransfer
                            ? 'Transfer reference (optional)'
                            : 'Receipt no. (optional)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: o.placedOn.subtract(const Duration(days: 1)),
                        lastDate: context.read<OrderStore>().today,
                        helpText: 'Received on',
                      );
                      if (d != null) setState(() => _date = d);
                    },
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text(formatShortDate(_date)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Left to pay after this',
                        style: AppText.sans(13.5, weight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      after <= 0 ? 'Settled' : qar(after),
                      style: AppText.sans(
                        14,
                        weight: FontWeight.w800,
                        color: after <= 0
                            ? const Color(0xFF15803D)
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: AppText.sans(13, color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _save, child: const Text('Record payment')),
      ],
    );
  }
}

/// Records one payment from an account that covers several of its credit
/// orders, paying the earliest credit date first. [account] is the
/// account's [accountKey]; [name] is shown in the title.
Future<void> showAccountPaymentDialog(
  BuildContext context, {
  required String account,
  required String name,
}) => showDialog<void>(
  context: context,
  builder: (_) => _AccountPaymentDialog(account: account, name: name),
);

class _AccountPaymentDialog extends StatefulWidget {
  const _AccountPaymentDialog({required this.account, required this.name});
  final String account;
  final String name;

  @override
  State<_AccountPaymentDialog> createState() => _AccountPaymentDialogState();
}

class _AccountPaymentDialogState extends State<_AccountPaymentDialog> {
  late final List<Order> _owing = creditAlerts(
    context.read<OrderStore>().orders.where(
      (o) => accountKey(o) == widget.account,
    ),
  );
  late final double _owed = roundQar(
    _owing.fold<double>(0, (s, o) => s + o.outstanding),
  );
  late final _amount = TextEditingController(text: _owed.toStringAsFixed(2));
  final _reference = TextEditingController();
  SettlementMode _mode = SettlementMode.cash;
  late DateTime _date = DateUtils.dateOnly(context.read<OrderStore>().today);
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  double get _value => double.tryParse(_amount.text.trim()) ?? 0;

  void _save() {
    final store = context.read<OrderStore>();
    final now = store.today;
    final at = DateUtils.isSameDay(_date, now)
        ? now
        : DateTime(_date.year, _date.month, _date.day, 12);
    final (err, parts) = store.recordAccountPayment(
      widget.account,
      amount: _value,
      mode: _mode,
      at: at,
      reference: _reference.text,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context);
    final settled = parts.where((p) => p.$1.balance == 0).length;
    final left = roundQar(_owed - _value);
    showToast(
      context,
      '${qar(_value)} received over ${parts.length} '
      'order${parts.length == 1 ? '' : 's'} · $settled settled'
      '${left > 0 ? ' · ${qar(left)} still outstanding' : ''}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = context.read<OrderStore>().today;
    final parts = {
      for (final (o, part) in allocatePayment(_owing, _value)) o.id: part,
    };
    final after = roundQar(_owed - _value);
    final firstPlaced = _owing.isEmpty
        ? now
        : _owing.map((o) => o.placedOn).reduce((a, b) => a.isBefore(b) ? a : b);
    return AlertDialog(
      title: Text('Record payment', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, minWidth: 320),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.name} · ${_owing.length} '
                'order${_owing.length == 1 ? '' : 's'} outstanding · '
                '${qar(_owed)} due',
                style: AppText.sans(13, color: AppColors.textSecondary),
              ),
              if (_owing.isEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Nothing is outstanding on this account.',
                  style: AppText.sans(13.5),
                ),
              ] else ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _amount,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d*\.?\d{0,2}'),
                    ),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Amount received (QAR)',
                    helperText:
                        'Paid into the orders with the earliest credit '
                        'date first.',
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 14),
                Text('Payment mode', style: AppText.sans(13)),
                const SizedBox(height: 6),
                SegmentedButton<SettlementMode>(
                  segments: const [
                    ButtonSegment(
                      value: SettlementMode.cash,
                      icon: Icon(LucideIcons.banknote, size: 16),
                      label: Text('Cash'),
                    ),
                    ButtonSegment(
                      value: SettlementMode.bankTransfer,
                      icon: Icon(LucideIcons.landmark, size: 16),
                      label: Text('Bank Transfer'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _reference,
                        decoration: InputDecoration(
                          labelText: _mode == SettlementMode.bankTransfer
                              ? 'Transfer reference (optional)'
                              : 'Receipt no. (optional)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: firstPlaced.subtract(
                            const Duration(days: 1),
                          ),
                          lastDate: context.read<OrderStore>().today,
                          helpText: 'Received on',
                        );
                        if (d != null) setState(() => _date = d);
                      },
                      icon: const Icon(LucideIcons.calendar, size: 16),
                      label: Text(formatShortDate(_date)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'How it is applied',
                  style: AppText.sans(13, weight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Column(
                    children: [
                      for (final o in _owing)
                        _AllocationRow(
                          order: o,
                          part: parts[o.id] ?? 0,
                          now: now,
                        ),
                      const Divider(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Left outstanding after this',
                              style: AppText.sans(
                                13.5,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            after <= 0 ? 'All settled' : qar(after),
                            style: AppText.sans(
                              14,
                              weight: FontWeight.w800,
                              color: after <= 0
                                  ? const Color(0xFF15803D)
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: AppText.sans(13, color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (_owing.isNotEmpty)
          ElevatedButton(onPressed: _save, child: const Text('Record payment')),
      ],
    );
  }
}

/// One order in the lump-sum preview: what it owes and what it gets.
class _AllocationRow extends StatelessWidget {
  const _AllocationRow({
    required this.order,
    required this.part,
    required this.now,
  });
  final Order order;
  final double part;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final full = part > 0 && roundQar(o.outstanding - part) == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.id, style: AppText.sans(13, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CreditDueChip(order: o, now: now),
                    Text(
                      'owes ${qar(o.outstanding)}',
                      style: AppText.sans(12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                part == 0 ? '—' : qar(part),
                style: AppText.sans(
                  13.5,
                  weight: FontWeight.w800,
                  color: part == 0
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
              Text(
                part == 0
                    ? 'Not reached'
                    : full
                    ? 'Settled'
                    : 'Part paid',
                style: AppText.sans(
                  11.5,
                  color: full
                      ? const Color(0xFF15803D)
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The payments received against [order], newest last, each removable
/// when [onRemove] is given.
class SettlementList extends StatelessWidget {
  const SettlementList({super.key, required this.order, this.onRemove});
  final Order order;
  final void Function(Settlement)? onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final x in order.settlements)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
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
                    '${formatShortDate(x.at)} · ${x.mode.label}${x.atDelivery ? ' · at delivery' : ''}'
                    '${x.reference.isEmpty ? '' : ' · ${x.reference}'}'
                    '${x.isLumpSumPart ? ' · part of ${qar(x.batchTotal)} '
                              'paid on several orders' : ''}',
                    style: AppText.sans(13),
                  ),
                ),
                Text(
                  qar(x.amount),
                  style: AppText.sans(13.5, weight: FontWeight.w700),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove payment',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onRemove!(x),
                    icon: const Icon(LucideIcons.x, size: 15),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
