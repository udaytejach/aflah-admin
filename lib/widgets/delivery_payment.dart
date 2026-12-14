import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/order.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';

/// What the admin chose for how an order is paid at delivery.
class DeliveryPaymentDraft extends ChangeNotifier {
  DeliveryPaymentDraft(Order o)
    : _pay = o.isCredit ? DeliveryPay.credit : DeliveryPay.full,
      _terms = o.credit ?? CreditTerms.presets.first,
      _mode = o.paymentMethod == 'Card on Delivery'
          ? SettlementMode.bankTransfer
          : SettlementMode.cash {
    // Typing an amount changes what can be saved, not only taps.
    paidNow.addListener(notifyListeners);
  }

  final paidNow = TextEditingController();
  final reference = TextEditingController();

  DeliveryPay _pay;
  DeliveryPay get pay => _pay;
  set pay(DeliveryPay v) {
    _pay = v;
    notifyListeners();
  }

  CreditTerms _terms;
  CreditTerms get terms => _terms;
  set terms(CreditTerms v) {
    _terms = v;
    notifyListeners();
  }

  SettlementMode _mode;
  SettlementMode get mode => _mode;
  set mode(SettlementMode v) {
    _mode = v;
    notifyListeners();
  }

  double get amount => roundQar(double.tryParse(paidNow.text.trim()) ?? 0);

  /// Paid now and left on credit, for an order worth [total].
  (double now, double credit) split(double total) => switch (pay) {
    DeliveryPay.full => (total, 0),
    DeliveryPay.part => (amount, roundQar(total - amount)),
    DeliveryPay.credit => (0, total),
  };

  /// What is wrong with the choice, or null when it can be saved.
  String? problem(double total) {
    if (pay != DeliveryPay.part) return null;
    final a = amount;
    if (a <= 0) return 'Enter the amount paid now';
    if (a >= total) return 'That is the whole amount: choose Paid in full';
    return null;
  }

  /// The credit date once delivered today.
  DateTime dueDate(DateTime today) =>
      terms.dueFrom(today) ?? today.add(Duration(days: terms.days ?? 0));

  void changed() => notifyListeners();

  @override
  void dispose() {
    paidNow.removeListener(notifyListeners);
    paidNow.dispose();
    reference.dispose();
    super.dispose();
  }
}

/// Inline choice of how the customer pays when the order is handed over:
/// all now, part now and the rest on credit, or all on credit, with a
/// summary of what the invoice will show.
class DeliveryPaymentForm extends StatelessWidget {
  const DeliveryPaymentForm({
    super.key,
    required this.order,
    required this.draft,
    required this.today,
  });

  final Order order;
  final DeliveryPaymentDraft draft;
  final DateTime today;

  Future<void> _pickDate(BuildContext context) async {
    final day = DateUtils.dateOnly(today);
    final d = await showDatePicker(
      context: context,
      initialDate: draft.terms.until ?? day.add(const Duration(days: 30)),
      firstDate: day,
      lastDate: day.add(const Duration(days: 365)),
      helpText: 'Credit due by',
    );
    if (d != null) draft.terms = CreditTerms.until(d);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([draft, draft.paidNow]),
      builder: (context, _) {
        final total = order.netTotal;
        final (now, onCredit) = draft.split(total);
        final problem = draft.problem(total);
        final pay = draft.pay;
        final terms = draft.terms;

        Widget sectionLabel(String t) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(t, style: AppText.sans(13, weight: FontWeight.w700)),
        );

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primarySoft.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.handCoins,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Payment at delivery · ${qar(total)}',
                      style: AppText.sans(14, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<DeliveryPay>(
                  showSelectedIcon: false,
                  segments: [
                    for (final p in DeliveryPay.values)
                      ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {pay},
                  onSelectionChanged: (s) => draft.pay = s.first,
                ),
              ),
              if (pay != DeliveryPay.credit) ...[
                sectionLabel(pay == DeliveryPay.full ? 'Paid by' : 'Paid now'),
                if (pay == DeliveryPay.part) ...[
                  TextField(
                    controller: draft.paidNow,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount paid now (QAR)',
                      hintText: 'Less than ${total.toStringAsFixed(2)}',
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in SettlementMode.values)
                      ChoiceChip(
                        label: Text(
                          m == SettlementMode.cash ? 'Cash' : 'Card / transfer',
                        ),
                        selected: draft.mode == m,
                        onSelected: (_) => draft.mode = m,
                      ),
                  ],
                ),
                if (pay == DeliveryPay.part ||
                    draft.mode == SettlementMode.bankTransfer) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: draft.reference,
                    decoration: const InputDecoration(
                      labelText: 'Receipt / reference (optional)',
                    ),
                  ),
                ],
              ],
              if (pay != DeliveryPay.full) ...[
                sectionLabel(
                  pay == DeliveryPay.part
                      ? 'Rest on credit, due'
                      : 'On credit, due',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in CreditTerms.presets)
                      ChoiceChip(
                        label: Text('${t.days} days'),
                        selected: terms == t,
                        onSelected: (_) => draft.terms = t,
                      ),
                    ChoiceChip(
                      avatar: Icon(
                        LucideIcons.calendar,
                        size: 15,
                        color: terms.until != null
                            ? Colors.white
                            : AppColors.textPrimary,
                      ),
                      label: Text(
                        terms.until == null
                            ? 'Choose date'
                            : 'By ${formatShortDate(terms.until!)}',
                      ),
                      selected: terms.until != null,
                      onSelected: (_) => _pickDate(context),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              _Summary(
                rows: [
                  ('Order total', qar(total), false),
                  if (now > 0)
                    (
                      'Paid now (${draft.mode == SettlementMode.cash ? 'cash' : 'card / transfer'})',
                      qar(now),
                      false,
                    ),
                  if (onCredit > 0) ...[
                    ('On credit', qar(onCredit), true),
                    (
                      'Due by',
                      formatDate(draft.dueDate(DateUtils.dateOnly(today))),
                      false,
                    ),
                  ] else
                    ('Balance', 'Nothing left to pay', true),
                ],
              ),
              if (problem != null && draft.paidNow.text.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  problem,
                  style: AppText.sans(12.5, color: AppColors.error),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                onCredit > 0
                    ? 'The invoice shows what was paid at delivery and the '
                          'balance on credit with its due date.'
                    : 'The invoice is marked paid in full.',
                style: AppText.sans(12, color: AppColors.textSecondary),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.rows});
  final List<(String, String, bool)> rows;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        for (final (label, value, bold) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: AppText.sans(
                      13,
                      weight: bold ? FontWeight.w700 : FontWeight.w400,
                      color: bold
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  value,
                  style: AppText.sans(
                    bold ? 14 : 13.5,
                    weight: bold ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
