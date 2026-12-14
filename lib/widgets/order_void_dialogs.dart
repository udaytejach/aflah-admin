import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Asks which items of a delivered order come back, and how many of each,
/// showing what that does to stock, sales, profit and what the customer is
/// owed. Returns true when the return was saved.
Future<bool> showReturnOrderDialog(BuildContext context, Order o) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _ReturnDialog(order: o),
  );
  return done ?? false;
}

/// Asks before deleting an order, showing what deleting it does. Returns
/// true when the order was deleted.
Future<bool> showDeleteOrderDialog(BuildContext context, Order o) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _DeleteDialog(order: o),
  );
  return done ?? false;
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.order});
  final Order order;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _reason = TextEditingController();
  bool _sure = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final store = context.read<OrderStore>();
    final o = widget.order;
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'Write the reason (at least 3 characters)');
      return;
    }
    setState(() => _busy = true);
    final (message, ok) = await store.deleteOrder(o, reason: _reason.text);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = message;
      });
      return;
    }
    Navigator.pop(context, true);
    showToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final paid = o.amountPaid;
    final restock = o.stockDeducted;

    final stock = _section(
      LucideIcons.packagePlus,
      restock ? 'Back into stock' : 'Stock',
      restock
          ? [
              for (final l in o.lines)
                _line(
                  '+ ${l.quantityText} · ${l.name} (${l.variant})',
                  color: AppColors.textPrimary,
                ),
              _line(
                'Each goes into the batch with the earliest expiry that '
                'has not expired yet.',
              ),
            ]
          : [_line('Not affected: the order was not packed yet.')],
    );

    final money = _section(LucideIcons.banknote, 'Money', [
      _line(
        'The order leaves every list and report. Its number ${o.id} stays '
        'used and is not given to another order.',
        color: AppColors.textPrimary,
      ),
      if (o.outstanding > 0)
        _line(
          'The ${qar(o.outstanding)} credit still owed is cancelled: '
          'nothing more is due from the customer.',
          color: AppColors.textPrimary,
        ),
      if (paid > 0)
        _line(
          'The customer paid ${qar(paid)}. '
          'Refund it to them yourself.',
          color: AppColors.error,
          bold: true,
        )
      else
        _line('Nothing was paid, so nothing is refunded.'),
    ]);

    final customer = _section(LucideIcons.user, 'Customer', [
      _line(
        '${o.customer.isBusiness && o.customer.businessName.isNotEmpty ? '${o.customer.businessName} · ' : ''}'
        '${o.customer.name} · ${o.customer.phone}',
        color: AppColors.textPrimary,
      ),
      _line('It disappears from their My Orders.'),
    ]);

    return AlertDialog(
      title: Text('Delete order ${o.id}?', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, minWidth: 340),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${o.status.label} · ${o.itemCount} items · total '
                '${qar(o.total)} · ${o.isCredit ? 'Credit' : o.paymentMethod} '
                '(${o.paymentLabel})',
                style: AppText.sans(13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              customer,
              stock,
              money,
              _section(LucideIcons.fileText, 'Kept on record', [
                _line(
                  'A copy stays under Orders → Deleted with your '
                  'reason, your name and the time.',
                ),
              ]),
              TextField(
                controller: _reason,
                autofocus: true,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Reason for deleting *',
                  hintText: 'e.g. Duplicate order, entered by mistake',
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sure,
                onChanged: (v) => setState(() => _sure = v ?? false),
                title: Text(
                  'I understand this can\'t be undone',
                  style: AppText.sans(13.5),
                ),
              ),
              if (_error != null)
                Text(_error!, style: AppText.sans(13, color: AppColors.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Keep order'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: !_sure || _busy ? null : _confirm,
          icon: Icon(LucideIcons.trash2, size: 17),
          label: Text('Delete order'),
        ),
      ],
    );
  }
}

Widget _section(IconData icon, String title, List<Widget> body) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: AppColors.primary),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.sans(13.5, weight: FontWeight.w700)),
            const SizedBox(height: 4),
            ...body,
          ],
        ),
      ),
    ],
  ),
);

Text _line(String t, {Color? color, bool bold = false}) => Text(
  t,
  style: AppText.sans(
    13,
    height: 1.45,
    weight: bold ? FontWeight.w700 : FontWeight.w400,
    color: color ?? AppColors.textSecondary,
  ),
);

String _customerName(Order o) =>
    '${o.customer.isBusiness && o.customer.businessName.isNotEmpty ? '${o.customer.businessName} · ' : ''}'
    '${o.customer.name} · ${o.customer.phone}';

class _ReturnDialog extends StatefulWidget {
  const _ReturnDialog({required this.order});
  final Order order;

  @override
  State<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<_ReturnDialog> {
  final _reason = TextEditingController();

  /// Units coming back, by line index.
  final _qty = <int, int>{};
  bool _sure = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  int get _units => _qty.values.fold(0, (s, q) => s + q);

  void _set(int i, int q) => setState(() {
    _qty[i] = q.clamp(0, widget.order.keptQty(i));
    _error = null;
  });

  void _all() => setState(() {
    for (final (i, _) in widget.order.lines.indexed) {
      _qty[i] = widget.order.keptQty(i);
    }
    _error = null;
  });

  Future<void> _confirm() async {
    final o = widget.order;
    if (_units == 0) {
      setState(() => _error = 'Choose what is being returned');
      return;
    }
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'Write the reason (at least 3 characters)');
      return;
    }
    setState(() => _busy = true);
    final store = context.read<OrderStore>();
    final err = await store.returnOrder(
      o,
      quantities: Map.of(_qty),
      reason: _reason.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    final r = o.lastReturn!;
    Navigator.pop(context, true);
    showToast(
      context,
      '${o.id}: ${r.units} ${r.units == 1 ? 'item' : 'items'} returned'
      '${o.stockDeducted || r.full ? ' and back in stock' : ''}'
      '${r.refund > 0 ? ' · refund ${qar(r.refund)}' : ''}',
    );
  }

  Widget _itemRow(int i) {
    final o = widget.order;
    final l = o.lines[i];
    final kept = o.keptQty(i);
    final back = o.returnedQty(i);
    final q = _qty[i] ?? 0;
    final each = o.returnValueOf(i, 1);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: q > 0 ? AppColors.primary : AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l.name} (${l.variant})',
                  style: AppText.sans(13.5, weight: FontWeight.w600),
                ),
                Text(
                  [
                    'Sold ${l.quantityText}',
                    if (back > 0) '${l.unit.count(back)} returned before',
                    '${qar(each)} each after discounts',
                  ].join(' · '),
                  style: AppText.sans(12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (kept == 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                'All returned',
                style: AppText.sans(12.5, color: AppColors.textSecondary),
              ),
            )
          else ...[
            IconButton(
              tooltip: 'Fewer ${l.name}',
              onPressed: q == 0 ? null : () => _set(i, q - 1),
              icon: const Icon(LucideIcons.minus, size: 16),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '$q / $kept',
                textAlign: TextAlign.center,
                style: AppText.sans(13.5, weight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'More ${l.name}',
              onPressed: q >= kept ? null : () => _set(i, q + 1),
              icon: const Icon(LucideIcons.plus, size: 16),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final quote = o.returnQuote(_qty);
    final newNet = roundQar(o.netTotal - quote.value);
    final owedBefore = o.balance;
    final owedAfter = () {
      final b = roundQar(newNet - (o.netPaid - quote.refund));
      return b < 0 ? 0.0 : b;
    }();
    final chosen = [
      for (final (i, l) in o.lines.indexed)
        if ((_qty[i] ?? 0) > 0) (l, _qty[i]!),
    ];

    final stock = _section(
      LucideIcons.packagePlus,
      o.stockDeducted ? 'Back into stock' : 'Stock',
      _units == 0
          ? [_line('Choose the items above.')]
          : o.stockDeducted
          ? [
              for (final (l, q) in chosen)
                _line(
                  '+ ${l.unit.count(q)} · ${l.name} (${l.variant})',
                  color: AppColors.textPrimary,
                ),
              _line(
                'Each goes into the batch with the earliest expiry that '
                'has not expired yet.',
              ),
            ]
          : [_line('Not affected: stock was never taken out for this order.')],
    );

    final money = _section(LucideIcons.banknote, 'Money', [
      if (_units == 0)
        _line('Nothing changes until you choose items.')
      else ...[
        _line(
          'Sales and profit go down by ${qar(quote.value)}: what '
          '${_units == 1 ? 'this item' : 'these items'} sold for after '
          'discounts${quote.full && o.shipping > 0 ? ', plus the ${qar(o.shipping)} delivery charge' : ''}.',
          color: AppColors.textPrimary,
        ),
        _line(
          quote.full
              ? 'Nothing is left with the customer: the order becomes '
                    'Returned and no longer counts as a sale.'
              : 'Order total: ${qar(o.netTotal)} → ${qar(newNet)}. The '
                    'customer keeps the rest; the order stays delivered.',
          color: AppColors.textPrimary,
        ),
        if (o.isCredit && (owedBefore > 0 || owedAfter > 0))
          _line(
            'Credit owed on this order: ${qar(owedBefore)} → '
            '${qar(owedAfter)}.',
            color: AppColors.textPrimary,
          ),
        if (quote.refund > 0)
          _line(
            'Refund ${qar(quote.refund)} to the customer: they paid '
            '${qar(o.netPaid)}, more than the ${qar(newNet)} they now owe. '
            'Pay it back to them.',
            color: AppColors.error,
            bold: true,
          )
        else
          _line(
            o.netPaid > 0
                ? 'Nothing to refund: what they paid does not exceed what '
                      'they keep.'
                : 'Nothing was paid, so nothing is refunded.',
          ),
        _line(
          'Purchases (spend) do not change: the goods are back in stock to '
          'sell again.',
        ),
      ],
    ]);

    return AlertDialog(
      title: Text('Return items from ${o.id}', style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, minWidth: 340),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${o.status.label} · ${o.keptItemCount} of ${o.itemCount} '
                'items with the customer · total ${qar(o.netTotal)} · '
                '${o.isCredit ? 'Credit' : o.paymentMethod} (${o.paymentLabel})',
                style: AppText.sans(13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'What is coming back?',
                      style: AppText.sans(14, weight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _all,
                    child: const Text('Return everything'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              for (final (i, _) in o.lines.indexed) _itemRow(i),
              const SizedBox(height: 12),
              _section(LucideIcons.user, 'Customer', [
                _line(_customerName(o), color: AppColors.textPrimary),
                _line(
                  quote.full
                      ? 'In their account the order shows as Returned.'
                      : 'In their account the order shows the returned '
                            'items and the new total.',
                ),
              ]),
              stock,
              money,
              _section(LucideIcons.fileText, 'Kept on record', [
                _line(
                  'The return is listed under Orders → Returns with the '
                  'items, your reason, your name and the time.',
                ),
              ]),
              TextField(
                controller: _reason,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason for the return *',
                  hintText: 'e.g. Damaged on delivery, wrong size',
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sure,
                onChanged: (v) => setState(() => _sure = v ?? false),
                title: Text(
                  'I have the items back, and I understand this can\'t be '
                  'undone',
                  style: AppText.sans(13.5),
                ),
              ),
              if (_error != null)
                Text(_error!, style: AppText.sans(13, color: AppColors.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Keep order'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: !_sure || _busy || _units == 0 ? null : _confirm,
          icon: const Icon(LucideIcons.undo2, size: 17),
          label: Text(
            _units == 0
                ? 'Return items'
                : 'Return $_units ${_units == 1 ? 'item' : 'items'}',
          ),
        ),
      ],
    );
  }
}
