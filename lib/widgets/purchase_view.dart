import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/company.dart';
import '../models/purchase.dart';
import '../services/exports.dart';
import '../state/content_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// A purchase laid out as a purchase order document, with PDF download,
/// delete ([onDelete]) and close.
Future<void> showPurchaseDocument(
  BuildContext context,
  Purchase p, {
  Future<void> Function(BuildContext dialogContext)? onDelete,
}) {
  final names = context.read<ContentStore>();
  return showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 920),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Purchase order ${p.id}',
                      style: AppText.sans(16, weight: FontWeight.w700),
                    ),
                  ),
                  if (onDelete != null)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                      ),
                      onPressed: () => onDelete(ctx),
                      icon: const Icon(LucideIcons.trash2, size: 16),
                      label: const Text('Delete'),
                    ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: () => Exports.purchasePdf(
                      context,
                      p,
                      warehouseName: names.warehouseName,
                    ),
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
                child: PurchaseView(purchase: p),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PurchaseView extends StatelessWidget {
  const PurchaseView({super.key, required this.purchase});
  final Purchase purchase;

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    final names = context.watch<ContentStore>();
    final narrow = MediaQuery.sizeOf(context).width < 700;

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

    final company = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AflahLogo(height: 56),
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
            ],
          ),
        ),
      ],
    );
    final title = Column(
      crossAxisAlignment: narrow
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          'PURCHASE ORDER',
          style: AppText.sans(
            22,
            weight: FontWeight.w800,
            color: AppColors.primary,
            letterSpacing: 1,
          ),
        ),
        Text(p.id, style: AppText.sans(14, weight: FontWeight.w700)),
        Text(
          'Date: ${formatShortDate(p.date)}',
          style: AppText.sans(12.5, color: AppColors.textSecondary),
        ),
      ],
    );

    final blocks = [
      block('Supplier', [p.supplier]),
      block('References', [
        'Supplier invoice: ${p.reference.isEmpty ? '—' : p.reference}',
        'Delivery note: ${p.deliveryNote.isEmpty ? '—' : p.deliveryNote}',
      ]),
      block('Received by', [
        p.createdBy.isEmpty ? '—' : p.createdBy,
        if (p.createdAt != null) formatDateTime(p.createdAt!),
      ]),
    ];

    TextStyle head = AppText.sans(
      12,
      weight: FontWeight.w700,
      color: Colors.white,
    );
    Widget cell(String t, {bool end = false, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Text(
        t,
        textAlign: end ? TextAlign.right : TextAlign.left,
        style: AppText.sans(
          12.5,
          weight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
    Widget hcell(String t, {bool end = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Text(
        t,
        textAlign: end ? TextAlign.right : TextAlign.left,
        style: head,
      ),
    );

    final items = p.items.isEmpty
        ? const SizedBox.shrink()
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 820),
              child: Table(
                columnWidths: const {
                  0: FixedColumnWidth(34),
                  1: FlexColumnWidth(2.6),
                  2: FlexColumnWidth(1),
                  3: FlexColumnWidth(1.1),
                  4: FlexColumnWidth(1.1),
                  5: FlexColumnWidth(1.3),
                  6: FlexColumnWidth(0.6),
                  7: FlexColumnWidth(1.1),
                  8: FlexColumnWidth(1.2),
                },
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: AppColors.primary),
                    children: [
                      hcell('#'),
                      hcell('Product'),
                      hcell('Size'),
                      hcell('Batch'),
                      hcell('Expiry'),
                      hcell('Warehouse'),
                      hcell('Qty', end: true),
                      hcell('Unit cost', end: true),
                      hcell('Amount', end: true),
                    ],
                  ),
                  for (final (n, i) in p.items.indexed)
                    TableRow(
                      decoration: BoxDecoration(
                        color: n.isOdd ? AppColors.background : null,
                        border: const Border(
                          bottom: BorderSide(color: AppColors.border),
                        ),
                      ),
                      children: [
                        cell('${n + 1}'),
                        cell(i.name, bold: true),
                        cell(i.variant),
                        cell(i.batchNumber.isEmpty ? '—' : i.batchNumber),
                        cell(
                          i.expiry == null ? '—' : formatShortDate(i.expiry!),
                        ),
                        cell(
                          i.warehouseId.isEmpty
                              ? '—'
                              : names.warehouseName(i.warehouseId),
                        ),
                        cell('${i.quantity}', end: true),
                        cell(qar(i.unitCost), end: true),
                        cell(qar(i.amount), end: true, bold: true),
                      ],
                    ),
                ],
              ),
            ),
          );

    Widget total(String k, String v, {bool big = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              style: AppText.sans(
                big ? 15 : 13.5,
                weight: big ? FontWeight.w800 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            v,
            style: AppText.sans(
              big ? 15 : 13.5,
              weight: big ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (narrow) ...[
          company,
          const SizedBox(height: 16),
          title,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: company),
              title,
            ],
          ),
        const SizedBox(height: 12),
        const Divider(color: AppColors.primary, thickness: 1.5),
        const SizedBox(height: 12),
        if (narrow)
          for (final b in blocks)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: b)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final b in blocks) Expanded(child: b)],
          ),
        const SizedBox(height: 20),
        items,
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 320,
            child: Column(
              children: [
                if (p.items.isNotEmpty)
                  total(
                    'Products (${p.units} units)',
                    qar(itemsTotal(p.items)),
                  ),
                for (final l in p.lines) total(l.label, qar(l.amount)),
                const Divider(height: 18),
                total('Total (verified)', qar(p.total), big: true),
              ],
            ),
          ),
        ),
        if (p.notes.isNotEmpty) ...[
          const SizedBox(height: 18),
          block('Notes', [p.notes]),
        ],
      ],
    );
  }
}
