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
import '../widgets/delivery_payment.dart';
import '../widgets/discounts.dart';
import '../widgets/invoice_view.dart';
import '../widgets/order_void_dialogs.dart';
import '../widgets/quantity_dialog.dart';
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
        if (o.status != OrderStatus.returned)
          _StatusPanel(key: ValueKey('${o.id}-${o.status}'), order: o),
        if (o.hasReturns) ...[
          if (o.status != OrderStatus.returned) const SizedBox(height: 16),
          _ReturnsPanel(order: o),
        ],
        // Until delivery, how it is paid is chosen in the status panel.
        if (o.status == OrderStatus.delivered ||
            o.status.isVoid ||
            o.paymentStatus != PaymentStatus.pending ||
            o.settlements.isNotEmpty) ...[
          const SizedBox(height: 16),
          _PaymentPanel(order: o),
        ],
        const SizedBox(height: 16),
        _CustomerPanel(order: o),
        const SizedBox(height: 16),
        _NotePanel(key: ValueKey('note-${o.id}'), order: o),
      ],
    );

    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go(
              o.status == OrderStatus.returned ? '/returns' : '/orders',
            ),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: Text(
              o.status == OrderStatus.returned ? 'All returns' : 'All orders',
            ),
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
            if (OrderStore.returnBlocked(o) == null)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                onPressed: () => showReturnOrderDialog(context, o),
                icon: const Icon(LucideIcons.undo2, size: 17),
                label: const Text('Return items'),
              ),
            if (OrderStore.deleteBlocked(o) == null)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                onPressed: () async {
                  final router = GoRouter.of(context);
                  if (await showDeleteOrderDialog(context, o)) {
                    router.go('/orders');
                  }
                },
                icon: const Icon(LucideIcons.trash2, size: 17),
                label: const Text('Delete order'),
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
          '${l.variant} · ${l.quantityText} × ${qar(l.unitPrice)}. '
          'A percentage comes off the line; an amount comes off each item.',
      base: l.total,
      units: l.quantity,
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

  Future<void> _editQuantities(BuildContext context) async {
    final changes = await showQuantityDialog(context, order);
    if (changes == null || !context.mounted) return;
    final err = context.read<OrderStore>().setQuantities(order, changes);
    showToast(
      context,
      err ?? 'Quantities saved · new total ${qar(order.total)}',
      icon: err == null ? LucideIcons.check : LucideIcons.circleAlert,
    );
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
                          '${l.quantityText} × ${qar(l.unitPrice)}',
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (o.returnedQty(i) > 0)
                          Text(
                            '${l.unit.count(o.returnedQty(i))} returned'
                            '${o.keptQty(i) > 0 ? ' · ${o.keptQty(i)} kept' : ''}',
                            style: AppText.sans(
                              12.5,
                              weight: FontWeight.w600,
                              color: AppColors.error,
                            ),
                          ),
                        if (o.lineDiscounts[i] case final d?)
                          Text(
                            'Discount ${d.label}'
                            '${d.perUnit ? ' × ${l.quantity}' : ''}: '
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
          if (o.quantitiesEditable)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _editQuantities(context),
                icon: const Icon(LucideIcons.listOrdered, size: 16),
                label: const Text('Change quantities'),
              ),
            ),
          if (o.quantityChanges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Quantity changes',
              style: AppText.sans(13, weight: FontWeight.w700),
            ),
            for (final c in o.quantityChanges)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${formatDateTime(c.at)}'
                  '${c.by.isEmpty ? '' : ' · ${c.by}'}: ${c.text}',
                  style: AppText.sans(12.5, color: AppColors.textSecondary),
                ),
              ),
          ],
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
  final _note = TextEditingController();
  late final _payment = DeliveryPaymentDraft(widget.order);

  /// Delivering straight away, skipping the steps in between.
  bool _deliverNow = false;

  /// How it is paid is chosen as it is delivered, unless that is settled.
  bool get _asksPayment {
    final o = widget.order;
    return o.status != OrderStatus.delivered &&
        !o.status.isVoid &&
        o.paymentStatus == PaymentStatus.pending &&
        o.settlements.isEmpty;
  }

  @override
  void initState() {
    super.initState();
    _payment.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _payment.removeListener(_rebuild);
    _payment.dispose();
    _note.dispose();
    super.dispose();
  }

  OrderStatus? get _next {
    final o = widget.order;
    if (!o.status.isOpen) return null;
    return OrderStatus.pipeline[OrderStatus.pipeline.indexOf(o.status) + 1];
  }

  OrderStatus? get _previous {
    final o = widget.order;
    if (!o.status.isOpen) return null;
    final i = OrderStatus.pipeline.indexOf(o.status);
    return i > 0 ? OrderStatus.pipeline[i - 1] : null;
  }

  Future<void> _cancel() async {
    final o = widget.order;
    final ok = await confirmDialog(
      context,
      title: 'Cancel order ${o.id}?',
      message: o.paymentStatus == PaymentStatus.paid
          ? 'The payment will be marked as refunded, and the invoice voided.'
          : 'The order will be cancelled and its invoice voided.',
      confirmLabel: 'Cancel order',
    );
    if (!ok || !mounted) return;
    context.read<OrderStore>().updateStatus(
      o,
      OrderStatus.cancelled,
      note: _note.text.trim(),
    );
    showToast(context, '${o.id} cancelled');
  }

  void _move(OrderStatus s) {
    final o = widget.order;
    final ok = context.read<OrderStore>().updateStatus(
      o,
      s,
      note: _note.text.trim(),
    );
    _note.clear();
    showToast(
      context,
      ok ? '${o.id} marked as ${s.label}' : 'Could not change the status',
      icon: ok ? null : LucideIcons.info,
    );
  }

  void _deliver() {
    final o = widget.order;
    final store = context.read<OrderStore>();
    if (!_asksPayment) {
      _move(OrderStatus.delivered);
      return;
    }
    final p = _payment;
    final String? err;
    try {
      err = store.deliver(
        o,
        pay: p.pay,
        paidNow: p.amount,
        mode: p.mode,
        terms: p.pay == DeliveryPay.full ? null : p.terms,
        reference: p.reference.text,
        note: _note.text,
      );
    } catch (e) {
      // Never leave the button doing nothing: say what went wrong.
      showToast(
        context,
        'Could not deliver ${o.id}: $e',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    showToast(
      context,
      err ??
          switch (p.pay) {
            DeliveryPay.full => '${o.id} delivered and paid in full',
            DeliveryPay.part =>
              '${o.id} delivered · ${qar(o.paid)} paid, ${qar(o.balance)} '
                  'on credit until ${formatShortDate(o.creditDue!)}',
            DeliveryPay.credit =>
              '${o.id} delivered · ${qar(o.balance)} on credit until '
                  '${formatShortDate(o.creditDue!)}',
          },
      icon: err == null ? null : LucideIcons.info,
    );
  }

  /// The delivery button says what will happen.
  String _deliverLabel() {
    if (!_asksPayment) return 'Mark as Delivered';
    final (now, credit) = _payment.split(widget.order.netTotal);
    return switch (_payment.pay) {
      DeliveryPay.full => 'Mark as Delivered · ${qar(now)} paid',
      DeliveryPay.part =>
        now <= 0 || credit <= 0
            ? 'Mark as Delivered'
            : 'Mark as Delivered · ${qar(now)} paid + ${qar(credit)} credit',
      DeliveryPay.credit => 'Mark as Delivered · ${qar(credit)} on credit',
    };
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final next = _next;
    final previous = _previous;
    final delivering = next == OrderStatus.delivered || _deliverNow;
    final blocked =
        (delivering && _asksPayment && _payment.problem(o.netTotal) != null);

    final note = TextField(
      controller: _note,
      decoration: const InputDecoration(
        labelText: 'Note (optional)',
        hintText: 'e.g. Driver Ahmed, slot 4–6 PM',
      ),
    );

    return Panel(
      title: 'Order progress',
      trailing: StatusChip(o.status.label, o.status.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ProgressSteps(
            order: o,
            target: delivering ? OrderStatus.delivered : next,
          ),
          const SizedBox(height: 16),
          if (next == null)
            Text(switch (o.status) {
              OrderStatus.delivered =>
                'Delivered${o.deliveredAt == null ? '' : ' on ${formatDateTime(o.deliveredAt!)}'}. '
                    'Payments are below; use Return items if goods come back.',
              OrderStatus.cancelled => 'This order was cancelled.',
              _ => 'This order was returned.',
            }, style: AppText.sans(13, color: AppColors.textSecondary))
          else ...[
            if (delivering && _asksPayment) ...[
              DeliveryPaymentForm(
                order: o,
                draft: _payment,
                today: context.read<OrderStore>().today,
              ),
              const SizedBox(height: 12),
            ],
            note,
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: blocked
                    ? null
                    : delivering
                    ? _deliver
                    : () => _move(next),
                icon: Icon(
                  delivering
                      ? LucideIcons.packageCheck
                      : LucideIcons.arrowRight,
                  size: 18,
                ),
                label: Text(
                  delivering ? _deliverLabel() : 'Mark as ${next.label}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                if (next != OrderStatus.delivered)
                  TextButton.icon(
                    onPressed: () => setState(() => _deliverNow = !_deliverNow),
                    icon: Icon(
                      _deliverNow ? LucideIcons.undo2 : LucideIcons.fastForward,
                      size: 15,
                    ),
                    label: Text(
                      _deliverNow
                          ? 'Not yet: mark as ${next.label}'
                          : 'Deliver now',
                    ),
                  ),
                if (previous != null)
                  TextButton.icon(
                    onPressed: () => _move(previous),
                    icon: const Icon(LucideIcons.arrowLeft, size: 15),
                    label: Text('Move back to ${previous.label}'),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  onPressed: _cancel,
                  icon: const Icon(LucideIcons.circleX, size: 15),
                  label: const Text('Cancel order'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Placed → Packed → Out for delivery → Delivered, ticked off as it goes.
class _ProgressSteps extends StatelessWidget {
  const _ProgressSteps({required this.order, required this.target});
  final Order order;

  /// The step the main button moves to, highlighted.
  final OrderStatus? target;

  @override
  Widget build(BuildContext context) {
    const steps = OrderStatus.pipeline;
    final voided = order.status.isVoid;
    final at = voided ? -1 : steps.indexOf(order.status);
    return Row(
      children: [
        for (final (i, s) in steps.indexed) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 18),
                color: i <= at ? AppColors.primary : AppColors.border,
              ),
            ),
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= at ? AppColors.primary : Colors.white,
                  border: Border.all(
                    color: i <= at || s == target
                        ? AppColors.primary
                        : AppColors.border,
                    width: s == target ? 2 : 1,
                  ),
                ),
                child: i <= at
                    ? const Icon(
                        LucideIcons.check,
                        size: 14,
                        color: Colors.white,
                      )
                    : Text(
                        '${i + 1}',
                        style: AppText.sans(
                          11.5,
                          weight: FontWeight.w700,
                          color: s == target
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                switch (s) {
                  OrderStatus.placed => 'Placed',
                  OrderStatus.packed => 'Packed',
                  OrderStatus.outForDelivery => 'On the way',
                  _ => 'Delivered',
                },
                style: AppText.sans(
                  11,
                  weight: i == at || s == target
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: i <= at || s == target
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Every return on the order: what came back, why, and the money.
class _ReturnsPanel extends StatelessWidget {
  const _ReturnsPanel({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final returned = o.status == OrderStatus.returned;
    return Panel(
      title: returned ? 'Returned' : 'Returns',
      trailing: returned
          ? StatusChip(o.status.label, o.status.color)
          : StatusChip('Partly returned', OrderStatus.returned.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in o.returns.reversed) ...[
            Text(
              '${formatDateTime(r.at)}${r.by.isEmpty ? '' : ' · ${r.by}'}',
              style: AppText.sans(12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            for (final item in r.items)
              Text(
                '${o.lines[item.line].unit.count(item.qty)} · '
                '${o.lines[item.line].name} (${o.lines[item.line].variant})',
                style: AppText.sans(13.5, weight: FontWeight.w600),
              ),
            const SizedBox(height: 4),
            Text('Reason: ${r.reason}', style: AppText.sans(13, height: 1.4)),
            Text(
              'Worth ${qar(r.value)}'
              '${r.refund > 0 ? ' · refund ${qar(r.refund)}' : ' · nothing refunded'}',
              style: AppText.sans(
                13,
                weight: FontWeight.w600,
                color: r.refund > 0 ? AppColors.error : AppColors.textPrimary,
              ),
            ),
            const Divider(height: 22),
          ],
          Text(
            returned
                ? 'Everything is back in stock, and the order no longer '
                      'counts in sales, profit or what the customer owes.'
                : 'Returned items are back in stock and no longer count in '
                      'sales, profit or what the customer owes. The rest '
                      'stays a sale.',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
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
        !o.status.isVoid &&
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
          ],
          if (o.creditRequested case final asked?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Customer proposed paying by ${formatDate(asked)}',
                style: AppText.sans(12.5, color: AppColors.textSecondary),
              ),
            ),
          if (o.isCredit) ...[
            const SizedBox(height: 10),
            row('Order total', qar(o.netTotal)),
            if (o.refunded > 0) row('Refunded', '-${qar(o.refunded)}'),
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
                onRemove: o.status.isVoid
                    ? null
                    : (x) async {
                        final others = x.isLumpSumPart
                            ? store
                                  .lumpSumParts(x.batchId)
                                  .map((p) => p.$1.id)
                                  .where((id) => id != o.id)
                                  .toList()
                            : const <String>[];
                        final ok = await confirmDialog(
                          context,
                          title: others.isEmpty
                              ? 'Remove ${qar(x.amount)} payment?'
                              : 'Remove the ${qar(x.batchTotal)} payment?',
                          message: others.isEmpty
                              ? 'Use this only for a payment recorded by '
                                    'mistake. The amount becomes due again.'
                              : 'This ${qar(x.amount)} is part of one '
                                    '${qar(x.batchTotal)} payment also '
                                    'applied to ${others.join(', ')}. It '
                                    'is removed from every order, and '
                                    'those amounts become due again.',
                          confirmLabel: 'Remove',
                        );
                        if (ok && context.mounted) {
                          store.removeSettlement(o, x.id);
                          showToast(context, 'Payment removed');
                        }
                      },
              ),
            ],
            if (o.balance > 0 && !o.status.isVoid) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => showSettlementDialog(context, o),
                icon: const Icon(LucideIcons.handCoins, size: 17),
                label: const Text('Record payment'),
              ),
            ],
          ] else ...[
            Text(
              o.hasReturns
                  ? 'Amount ${qar(o.total)} · after returns ${qar(o.netTotal)}'
                  : 'Amount ${qar(o.total)}',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            if (o.paymentStatus == PaymentStatus.pending && !o.status.isVoid)
              OutlinedButton.icon(
                onPressed: () {
                  store.setPaymentStatus(o, PaymentStatus.paid);
                  showToast(context, 'Payment recorded for ${o.id}');
                },
                icon: const Icon(LucideIcons.badgeCheck, size: 17),
                label: const Text('Mark as paid'),
              ),
            // With returns, refunds are worked out per return instead.
            if (o.paymentStatus == PaymentStatus.paid && !o.hasReturns)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                onPressed: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Refund ${qar(o.total)}?',
                    message: 'Records this payment as refunded. Pay the customer back the usual way; no money moves through the system.',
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
          if (o.receipts.isNotEmpty) ...[
            const Divider(height: 24),
            Text('Receipts', style: AppText.sans(13, weight: FontWeight.w700)),
            for (final r in o.receipts)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.receiptText,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${r.number} · ${qar(r.amount)} · ${r.mode}'
                        '${r.atDelivery ? ' at delivery' : ''}'
                        '${r.balanceAfter > 0 ? ' · ${qar(r.balanceAfter)} left' : ''}',
                        style: AppText.sans(12.5),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => Exports.receiptPdf(context, o, r),
                      icon: const Icon(LucideIcons.download, size: 15),
                      label: const Text('Receipt'),
                    ),
                  ],
                ),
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
