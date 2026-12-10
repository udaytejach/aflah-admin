import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../services/exports.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/credit_widgets.dart';
import '../widgets/discounts.dart';
import '../widgets/invoice_view.dart';
import 'not_found_screen.dart';

class OrderDetailScreen extends StatelessWidget {
  final String orderId;
  const OrderDetailScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OrderStore>();
    final o = store.byId(orderId);
    if (o == null) return const NotFoundScreen();

    final main = Column(
      children: [
        _ItemsPanel(order: o),
        const SizedBox(height: 16),
        _TimelinePanel(order: o),
      ],
    );
    final side = Column(
      children: [
        if (o.shouldDeductStock && !o.stockDeducted) ...[
          Panel(
            title: 'Stock not updated',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'This order was packed before stock tracking. Subtract '
                  'its quantities from product stock?',
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => store.deductStock(o),
                  icon: const Icon(LucideIcons.packageMinus, size: 17),
                  label: const Text('Deduct stock now'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _StatusPanel(key: ValueKey('${o.id}-${o.status}'), order: o),
        const SizedBox(height: 16),
        _CustomerPanel(order: o),
        const SizedBox(height: 16),
        _PaymentPanel(order: o),
        const SizedBox(height: 16),
        _NotePanel(key: ValueKey('note-${o.id}'), order: o),
      ],
    );

    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/orders'),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('All orders'),
          ),
        ),
        const SizedBox(height: 6),
        PageHeader(
          title: 'Order ${o.id}',
          subtitle:
              'Placed ${formatDateTime(o.placedOn)} · Invoice ${o.invoiceNo}',
          actions: [
            OutlinedButton.icon(
              onPressed: () => showInvoicePreview(context, o),
              icon: const Icon(LucideIcons.eye, size: 17),
              label: const Text('View invoice'),
            ),
            OutlinedButton.icon(
              onPressed: () => Exports.invoicePdf(context, [o]),
              icon: const Icon(LucideIcons.download, size: 17),
              label: const Text('Invoice PDF'),
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  Exports.invoicePdf(context, [o], packingSlip: true),
              icon: const Icon(LucideIcons.packageCheck, size: 17),
              label: const Text('Packing slip'),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, c) => c.maxWidth < 960
              ? Column(children: [side, const SizedBox(height: 16), main])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: main),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: side),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ItemsPanel extends StatelessWidget {
  final Order order;
  const _ItemsPanel({required this.order});

  Future<void> _editLine(BuildContext context, int i) async {
    final o = order;
    final l = o.lines[i];
    final choice = await showDiscountDialog(
      context,
      title: 'Discount on ${l.name}',
      subtitle:
          '${l.variant} · ${l.quantity} × ${qar(l.unitPrice)}. '
          'Taken off this line.',
      base: l.total,
      current: o.lineDiscounts[i],
    );
    if (choice == null || !context.mounted) return;
    final lines = Map<int, Discount>.of(o.lineDiscounts);
    switch (choice) {
      case DiscountSet(:final discount):
        lines[i] = discount;
      case DiscountRemoved():
        lines.remove(i);
    }
    _save(context, lines, o.orderDiscount);
  }

  Future<void> _editOrder(BuildContext context) async {
    final o = order;
    final choice = await showDiscountDialog(
      context,
      title: 'Order discount',
      subtitle: o.lineDiscountTotal > 0
          ? 'Taken off the items after their own discounts. Delivery is not '
                'discounted.'
          : 'Taken off the items. Delivery is not discounted.',
      base: o.itemsAfterLineDiscounts,
      current: o.orderDiscount,
    );
    if (choice == null || !context.mounted) return;
    _save(context, o.lineDiscounts, switch (choice) {
      DiscountSet(:final discount) => discount,
      DiscountRemoved() => null,
    });
  }

  void _save(BuildContext context, Map<int, Discount> lines, Discount? d) {
    final ok = context.read<OrderStore>().setDiscounts(
      order,
      lines: lines,
      order: d,
    );
    showToast(
      context,
      ok ? 'Discount saved · new total ${qar(order.total)}' : 'Discounts are locked once an order is paid, delivered or cancelled',
      icon: ok ? LucideIcons.tag : LucideIcons.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    final editable = o.discountEditable;
    return Panel(
      title: 'Items (${o.itemCount})',
      trailing: StatusChip(o.status.label, o.status.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, l) in o.lines.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => context.go('/products/${l.productId}'),
                    child: NetThumb(l.imageUrl, size: 52),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.name,
                          style: AppText.sans(14, weight: FontWeight.w600),
                        ),
                        Text(
                          '${l.variant} · SKU ${l.sku}',
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${l.quantity} × ${qar(l.unitPrice)}',
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (o.lineDiscounts[i] case final d?)
                          Text(
                            'Discount ${d.label}: '
                            '-${qar(o.lineDiscountAmount(i))}',
                            style: AppText.sans(
                              12.5,
                              weight: FontWeight.w600,
                              color: savingsGreen,
                            ),
                          ),
                        if (editable)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _editLine(context, i),
                            icon: const Icon(LucideIcons.tag, size: 14),
                            label: Text(
                              o.lineDiscounts.containsKey(i)
                                  ? 'Edit discount'
                                  : 'Add discount',
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (o.lineDiscounts.containsKey(i))
                        Text(
                          qar(l.total),
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        qar(o.lineNet(i)),
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const Divider(height: 24),
          OrderTotals(
            order: o,
            onEditOrderDiscount: editable ? () => _editOrder(context) : null,
          ),
          if (!editable && o.status.isOpen && !o.hasDiscount) ...[
            const SizedBox(height: 8),
            Text(
              'Discounts can be added only before the order is paid.',
              style: AppText.sans(12, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimelinePanel extends StatelessWidget {
  final Order order;
  const _TimelinePanel({required this.order});

  @override
  Widget build(BuildContext context) {
    final events = order.history.reversed.toList();
    return Panel(
      title: 'Status history',
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: events[i].status.color.withValues(
                            alpha: i == 0 ? 1 : 0.15,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          events[i].status == OrderStatus.cancelled
                              ? LucideIcons.x
                              : LucideIcons.check,
                          size: 14,
                          color: i == 0 ? Colors.white : events[i].status.color,
                        ),
                      ),
                      if (i < events.length - 1)
                        Expanded(
                          child: Container(width: 2, color: AppColors.border),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 18, top: 3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            events[i].status.label,
                            style: AppText.sans(14, weight: FontWeight.w700),
                          ),
                          Text(
                            formatDateTime(events[i].at),
                            style: AppText.sans(
                              12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (events[i].note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '“${events[i].note}”',
                                style: AppText.sans(
                                  13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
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

class _StatusPanel extends StatefulWidget {
  final Order order;
  const _StatusPanel({super.key, required this.order});

  @override
  State<_StatusPanel> createState() => _StatusPanelState();
}

class _StatusPanelState extends State<_StatusPanel> {
  late OrderStatus _status = widget.order.status;
  final _note = TextEditingController();
  bool _paymentReceived = false;

  /// Delivering is held until the payment is confirmed.
  bool _blocked(OrderStatus s) =>
      OrderStore.needsPayment(widget.order, s) && !_paymentReceived;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  OrderStatus? get _next {
    final o = widget.order;
    if (!o.status.isOpen) return null;
    final i = OrderStatus.pipeline.indexOf(o.status);
    return OrderStatus.pipeline[i + 1];
  }

  Future<void> _apply(OrderStatus s) async {
    final o = widget.order;
    if (s == o.status) {
      showToast(
        context,
        'Order is already "${s.label}"',
        icon: LucideIcons.info,
      );
      return;
    }
    if (s == OrderStatus.cancelled) {
      final ok = await confirmDialog(
        context,
        title: 'Cancel order ${o.id}?',
        message: o.paymentStatus == PaymentStatus.paid
            ? 'The customer paid online, so the payment will be marked as refunded.'
            : 'The order will be cancelled and its invoice voided.',
        confirmLabel: 'Cancel order',
      );
      if (!ok || !mounted) return;
    }
    final ok = context.read<OrderStore>().updateStatus(
      o,
      s,
      note: _note.text.trim(),
      paymentReceived: _paymentReceived,
    );
    showToast(
      context,
      ok
          ? '${o.id} marked as ${s.label}'
          : 'Tick "Payment received" before marking it delivered',
      icon: ok ? null : LucideIcons.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = _next;
    final o = widget.order;
    final askPayment =
        OrderStore.needsPayment(o, OrderStatus.delivered) &&
        (next == OrderStatus.delivered || _status == OrderStatus.delivered);
    return Panel(
      title: 'Update status',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (askPayment) ...[
            CheckboxListTile(
              value: _paymentReceived,
              onChanged: (v) => setState(() => _paymentReceived = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('Payment received'),
              subtitle: Text(
                '${o.paymentMethod.isEmpty ? 'Payment' : o.paymentMethod} · '
                '${qar(o.total)}. Needed before delivery.',
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (next != null) ...[
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _blocked(next) ? null : () => _apply(next),
                icon: const Icon(LucideIcons.arrowRight, size: 17),
                label: Text('Mark as ${next.label}'),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Or set any status',
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
          ],
          DropdownButtonFormField<OrderStatus>(
            isExpanded: true,
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              for (final s in OrderStatus.values)
                DropdownMenuItem(
                  value: s,
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 10, color: s.color),
                      const SizedBox(width: 8),
                      Text(s.label),
                    ],
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'e.g. Driver Ahmed, slot 4–6 PM',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _blocked(_status) ? null : () => _apply(_status),
            child: const Text('Save status'),
          ),
        ],
      ),
    );
  }
}

class _CustomerPanel extends StatelessWidget {
  final Order order;
  const _CustomerPanel({required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    Widget line(IconData i, String t) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(t, style: AppText.sans(13.5, height: 1.4)),
          ),
        ],
      ),
    );
    return Panel(
      title: 'Customer & delivery',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(LucideIcons.user, o.customer.name),
          if (o.customer.isBusiness)
            line(
              LucideIcons.building2,
              o.customer.businessName.isEmpty
                  ? 'Business account'
                  : '${o.customer.businessName} (business account)',
            ),
          line(LucideIcons.mail, o.customer.email),
          line(LucideIcons.phone, o.customer.phone),
          line(LucideIcons.mapPin, o.address.lines.join('\n')),
          line(LucideIcons.truck, o.deliveryMethod),
        ],
      ),
    );
  }
}

class _PaymentPanel extends StatelessWidget {
  final Order order;
  const _PaymentPanel({required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final store = context.read<OrderStore>();
    final now = context.watch<OrderStore>().today;
    final canChange =
        o.status != OrderStatus.cancelled &&
        o.paymentStatus == PaymentStatus.pending &&
        o.settlements.isEmpty &&
        (o.status != OrderStatus.delivered || o.isCredit);
    Widget row(String l, String v, {bool bold = false, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l,
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
              ),
              Text(
                v,
                style: AppText.sans(
                  bold ? 14.5 : 13.5,
                  weight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: color ?? AppColors.textPrimary,
                ),
              ),
            ],
          ),
        );
    return Panel(
      title: 'Payment',
      trailing: StatusChip(o.paymentLabel, o.paymentStatus.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                o.isCredit ? LucideIcons.calendarClock : LucideIcons.wallet,
                size: 17,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  o.isCredit ? creditLabel(o.credit!) : o.paymentMethod,
                  style: AppText.sans(14, weight: FontWeight.w600),
                ),
              ),
              if (canChange)
                TextButton(
                  onPressed: () => showPaymentTermsDialog(context, o),
                  child: const Text('Change'),
                ),
            ],
          ),
          if (o.isCredit) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: CreditDueChip(order: o, now: now),
            ),
            if (o.creditDue case final due?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Credit date ${formatDate(due)}',
                  style: AppText.sans(12.5, color: AppColors.textSecondary),
                ),
              ),
            const SizedBox(height: 10),
            row('Order total', qar(o.total)),
            row('Received', qar(o.paid)),
            row(
              o.status == OrderStatus.delivered
                  ? 'Outstanding'
                  : 'Due after delivery',
              qar(o.balance),
              bold: true,
              color: o.isOverdue(now) ? overdueRed : null,
            ),
            if (o.settlements.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                'Settlements',
                style: AppText.sans(13, weight: FontWeight.w700),
              ),
              SettlementList(
                order: o,
                onRemove: o.status == OrderStatus.cancelled
                    ? null
                    : (x) async {
                        final ok = await confirmDialog(
                          context,
                          title: 'Remove ${qar(x.amount)} payment?',
                          message:
                              'Use this only for a payment recorded by '
                              'mistake. The amount becomes due again.',
                          confirmLabel: 'Remove',
                        );
                        if (ok && context.mounted) {
                          store.removeSettlement(o, x.id);
                          showToast(context, 'Payment removed');
                        }
                      },
              ),
            ],
            if (o.balance > 0 && o.status != OrderStatus.cancelled) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => showSettlementDialog(context, o),
                icon: const Icon(LucideIcons.handCoins, size: 17),
                label: const Text('Record payment'),
              ),
            ],
          ] else ...[
            Text(
              'Amount ${qar(o.total)}',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            if (o.paymentStatus == PaymentStatus.pending &&
                o.status != OrderStatus.cancelled)
              OutlinedButton.icon(
                onPressed: () {
                  store.setPaymentStatus(o, PaymentStatus.paid);
                  showToast(context, 'Payment recorded for ${o.id}');
                },
                icon: const Icon(LucideIcons.badgeCheck, size: 17),
                label: const Text('Mark as paid'),
              ),
            if (o.paymentStatus == PaymentStatus.paid)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                onPressed: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Refund ${qar(o.total)}?',
                    message: 'Marks this payment as refunded. No real money moves in the prototype.',
                    confirmLabel: 'Refund',
                  );
                  if (ok && context.mounted) {
                    store.setPaymentStatus(o, PaymentStatus.refunded);
                    showToast(context, 'Refund recorded for ${o.id}');
                  }
                },
                icon: const Icon(LucideIcons.undo2, size: 17),
                label: const Text('Refund'),
              ),
          ],
        ],
      ),
    );
  }
}

class _NotePanel extends StatefulWidget {
  final Order order;
  const _NotePanel({super.key, required this.order});

  @override
  State<_NotePanel> createState() => _NotePanelState();
}

class _NotePanelState extends State<_NotePanel> {
  late final _c = TextEditingController(text: widget.order.internalNote);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Internal note',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _c,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Visible to admins only',
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                context.read<OrderStore>().setNote(
                  widget.order,
                  _c.text.trim(),
                );
                showToast(context, 'Note saved');
              },
              child: const Text('Save note'),
            ),
          ),
        ],
      ),
    );
  }
}
