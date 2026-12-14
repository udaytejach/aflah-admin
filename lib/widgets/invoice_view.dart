import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/company.dart';
import '../models/order.dart';
import '../services/exports.dart';
import '../theme/app_theme.dart';
import 'discounts.dart';
import 'common.dart';

/// On-screen invoice preview with a PDF download button.
Future<void> showInvoicePreview(BuildContext context, Order order) {
  return showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 900),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Invoice ${order.invoiceNo}',
                      style: AppText.sans(16, weight: FontWeight.w700),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () => Exports.invoicePdf(context, [order]),
                    icon: const Icon(LucideIcons.download, size: 16),
                    label: const Text('PDF'),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(LucideIcons.x),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: InvoiceView(order: order),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class InvoiceView extends StatelessWidget {
  final Order order;
  const InvoiceView({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final cancelled = o.status.isVoid;
    final narrow = MediaQuery.sizeOf(context).width < 600;

    Widget block(String title, List<String> lines) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: AppText.eyebrow(color: AppColors.primary),
        ),
        const SizedBox(height: 6),
        for (final l in lines) Text(l, style: AppText.sans(13, height: 1.45)),
      ],
    );

    final header = Column(
      crossAxisAlignment: narrow
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          cancelled ? 'INVOICE (VOID)' : 'INVOICE',
          style: AppText.sans(
            24,
            weight: FontWeight.w800,
            color: AppColors.primary,
            letterSpacing: 1,
          ),
        ),
        Text(o.invoiceNo, style: AppText.sans(14, weight: FontWeight.w700)),
        Text(
          'Date: ${formatShortDate(o.placedOn)}',
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
        Text(
          'Order: ${o.id}',
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
      ],
    );

    final seller = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AflahLogo(height: 64),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Company.name,
                style: AppText.sans(13.5, weight: FontWeight.w700),
              ),
              Text(
                Company.addressLine,
                style: AppText.sans(12.5, color: AppColors.textSecondary),
              ),
              Text(
                '${Company.email} · Tel ${Company.phone}',
                style: AppText.sans(12.5, color: AppColors.textSecondary),
              ),
              Text(
                'Mobile ${Company.mobile}',
                style: AppText.sans(12.5, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );

    final parties = [
      block('Bill to', [o.customer.name, o.customer.email, o.customer.phone]),
      block('Deliver to', [o.customer.name, ...o.address.lines]),
      block('Details', [
        o.deliveryMethod,
        o.paymentMethod,
        'Payment: ${o.paymentLabel}',
      ]),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (narrow) ...[
          seller,
          const SizedBox(height: 16),
          header,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: seller),
              header,
            ],
          ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final p in parties)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: p,
                      ),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final p in parties) Expanded(child: p)],
                ),
        ),
        const SizedBox(height: 18),
        for (final (i, l) in o.lines.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.name,
                        style: AppText.sans(13.5, weight: FontWeight.w600),
                      ),
                      Text(
                        '${l.variant} · ${l.sku}',
                        style: AppText.sans(12, color: AppColors.textSecondary),
                      ),
                      if (o.lineDiscounts[i] case final d?)
                        Text(
                          'Discount ${d.label}'
                          '${d.perUnit ? ' × ${l.quantity}' : ''}: '
                          '-${qar(o.lineDiscountAmount(i))}',
                          style: AppText.sans(
                            12,
                            weight: FontWeight.w600,
                            color: savingsGreen,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  '${l.quantityText} × ${qar(l.unitPrice)}',
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 96,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (o.lineDiscounts.containsKey(i))
                        Text(
                          qar(l.total),
                          style: AppText.sans(
                            12,
                            color: AppColors.textSecondary,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        qar(o.lineNet(i)),
                        textAlign: TextAlign.right,
                        style: AppText.sans(13.5, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 320,
            child: OrderTotals(order: o, showPayment: true),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          cancelled
              ? (o.status == OrderStatus.returned
                    ? 'This order was returned. No amount is due.'
                    : 'This order was cancelled. No amount is due.')
              : [
                  if (o.isCredit && o.balance > 0)
                    creditNote(o, formatShortDate),
                  'Thank you for shopping with AFLAH. Questions? Write to ${Company.email}.',
                ].join('\n'),
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
