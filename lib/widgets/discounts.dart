import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/order.dart';
import '../theme/app_theme.dart';

const savingsGreen = Color(0xFF15803D);

/// The admin's answer in the discount dialog.
sealed class DiscountChoice {
  const DiscountChoice();
}

class DiscountSet extends DiscountChoice {
  const DiscountSet(this.discount);
  final Discount discount;
}

class DiscountRemoved extends DiscountChoice {
  const DiscountRemoved();
}

/// Asks for a discount on [base] (QAR), as a percentage or an amount.
/// For an order line give [units]: an amount then comes off each unit.
/// Null when cancelled.
Future<DiscountChoice?> showDiscountDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required double base,
  int? units,
  Discount? current,
}) => showDialog<DiscountChoice>(
  context: context,
  builder: (_) => _DiscountDialog(
    title: title,
    subtitle: subtitle,
    base: base,
    units: units,
    current: current,
  ),
);

class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog({
    required this.title,
    required this.subtitle,
    required this.base,
    this.units,
    this.current,
  });

  final String title;
  final String subtitle;
  final double base;

  /// Set for an order line: amounts are per unit.
  final int? units;
  final Discount? current;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<_DiscountDialog> {
  late DiscountType _type = widget.current?.type ?? DiscountType.percent;
  late final _value = TextEditingController(
    text: widget.current == null ? '' : _plain(widget.current!.value),
  );

  static String _plain(double v) => v == v.roundToDouble()
      ? v.toStringAsFixed(0)
      : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  double? get _parsed => double.tryParse(_value.text.trim());

  bool get _perUnit => widget.units != null && _type == DiscountType.amount;

  /// The most an amount may be: one unit's price on a line, else the base.
  double get _maxAmount => widget.units != null
      ? roundQar(widget.base / widget.units!)
      : widget.base;

  String? get _error {
    final v = _parsed;
    if (_value.text.trim().isEmpty) return null;
    if (v == null || v <= 0) return 'Enter a number above 0';
    if (_type == DiscountType.percent && v > 100) return 'At most 100%';
    if (_type == DiscountType.amount && v > _maxAmount) {
      return _perUnit
          ? 'At most ${qar(_maxAmount)}, the price of one'
          : 'At most ${qar(_maxAmount)}';
    }
    return null;
  }

  Discount? get _discount {
    final v = _parsed;
    if (v == null || _error != null || v <= 0) return null;
    return Discount(_type, v, perUnit: _perUnit);
  }

  @override
  Widget build(BuildContext context) {
    final d = _discount;
    final off = d?.amountOn(widget.base, units: widget.units ?? 1) ?? 0;
    Widget row(String l, String v, {bool bold = false, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l,
                  style: AppText.sans(
                    13.5,
                    weight: bold ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              Text(
                v,
                style: AppText.sans(
                  13.5,
                  weight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: color ?? AppColors.textPrimary,
                ),
              ),
            ],
          ),
        );
    return AlertDialog(
      title: Text(widget.title, style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, minWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.subtitle,
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            SegmentedButton<DiscountType>(
              segments: const [
                ButtonSegment(
                  value: DiscountType.percent,
                  icon: Icon(LucideIcons.percent, size: 16),
                  label: Text('Percent'),
                ),
                ButtonSegment(
                  value: DiscountType.amount,
                  icon: Icon(LucideIcons.banknote, size: 16),
                  label: Text('Amount (QAR)'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: _type == DiscountType.percent
                    ? 'Discount (%)'
                    : _perUnit
                    ? 'Discount per item (QAR)'
                    : 'Discount (QAR)',
                helperText: _perUnit
                    ? 'Taken off each of the ${widget.units} items'
                    : null,
                suffixText: _type == DiscountType.percent ? '%' : 'QAR',
                errorText: _error,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (d != null) Navigator.pop(context, DiscountSet(d));
              },
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  row('Amount before discount', qar(widget.base)),
                  row(
                    d == null
                        ? 'Discount'
                        : d.perUnit
                        ? 'Discount (${d.label} × ${widget.units})'
                        : 'Discount (${d.label})',
                    off == 0 ? '—' : '-${qar(off)}',
                    color: off == 0 ? null : savingsGreen,
                  ),
                  const Divider(height: 14),
                  row('After discount', qar(widget.base - off), bold: true),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, const DiscountRemoved()),
            child: const Text('Remove discount'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: d == null
              ? null
              : () => Navigator.pop(context, DiscountSet(d)),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

/// The money summary under an order's items: subtotal, each kind of
/// discount, delivery and the total, then the total discount.
class OrderTotals extends StatelessWidget {
  const OrderTotals({
    super.key,
    required this.order,
    this.onEditOrderDiscount,
    this.showPayment = false,
  });

  /// Adds credit terms, amount received and balance due (for invoices).
  final bool showPayment;

  final Order order;

  /// Shown as an edit/add link next to the order discount when set.
  final VoidCallback? onEditOrderDiscount;

  @override
  Widget build(BuildContext context) {
    final o = order;
    Widget row(
      String l,
      String v, {
      bool bold = false,
      Color? color,
      Widget? action,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    l,
                    style: AppText.sans(
                      bold ? 15 : 13.5,
                      weight: bold ? FontWeight.w800 : FontWeight.w400,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            v,
            style: AppText.sans(
              bold ? 15 : 13.5,
              weight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
    Widget link(String label) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: InkWell(
        onTap: onEditOrderDiscount,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            label,
            style: AppText.sans(
              12.5,
              weight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
    final od = o.orderDiscount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row('Subtotal (${o.itemCount} items)', qar(o.subtotal)),
        if (o.lineDiscountTotal > 0)
          row(
            'Item discounts',
            '-${qar(o.lineDiscountTotal)}',
            color: savingsGreen,
          ),
        if (od != null)
          row(
            'Order discount (${od.label})',
            '-${qar(o.orderDiscountAmount)}',
            color: savingsGreen,
            action: onEditOrderDiscount == null ? null : link('Edit'),
          )
        else if (onEditOrderDiscount != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onEditOrderDiscount,
              icon: const Icon(LucideIcons.tag, size: 15),
              label: const Text('Add order discount'),
            ),
          ),
        row(o.deliveryMethod, o.shipping == 0 ? 'FREE' : qar(o.shipping)),
        const Divider(height: 18),
        row('Total', qar(o.total), bold: true),
        if (o.hasReturns) ...[
          row(
            'Returned items (${o.returnedUnits})',
            '-${qar(o.returnedValue)}',
            color: AppColors.error,
          ),
          row('Total after returns', qar(o.netTotal), bold: true),
          if (o.refunded > 0)
            row(
              'Refunded to customer',
              qar(o.refunded),
              color: AppColors.error,
            ),
        ],
        if (showPayment && o.isCredit) ...[
          const SizedBox(height: 6),
          row('Payment terms', 'Credit ${o.credit!.describe(formatShortDate)}'),
          for (final s in o.settlements)
            row(paymentLabel(s, formatShortDate), '-${qar(s.amount)}'),
          row(
            o.balance > 0 ? 'Balance on credit' : 'Balance',
            qar(o.balance),
            bold: true,
          ),
          if (o.balance > 0)
            if (o.creditDue case final due?)
              row('Due by', formatShortDate(due), bold: true),
        ],
        if (o.hasDiscount) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: savingsGreen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: savingsGreen.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.tag, size: 16, color: savingsGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Total discount',
                    style: AppText.sans(
                      13.5,
                      weight: FontWeight.w700,
                      color: savingsGreen,
                    ),
                  ),
                ),
                Text(
                  '-${qar(o.discountTotal)}',
                  style: AppText.sans(
                    14,
                    weight: FontWeight.w800,
                    color: savingsGreen,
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
