import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/category.dart';
import '../models/order.dart';
import '../models/purchase.dart';
import '../models/product.dart';
import '../state/catalog_store.dart';
import '../state/sales_report.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'download.dart';
import 'excel_service.dart';
import 'export_table.dart';
import 'pdf_service.dart';

/// Builds the datasets behind every "Export" button.
class Exports {
  Exports._();

  static ExportTable categories(List<Category> list, CatalogStore catalog) =>
      ExportTable(
        title: 'Categories',
        headers: const [
          '#',
          'ID',
          'Name',
          'Short name',
          'Products',
          'Status',
          'Description',
        ],
        pdfFlex: const [0.5, 1.6, 2.6, 1.6, 1, 1, 4],
        rows: [
          for (final c in list)
            [
              c.sortOrder,
              c.id,
              c.name,
              c.shortName,
              catalog.productCount(c.id),
              c.isActive ? 'Active' : 'Hidden',
              c.description,
            ],
        ],
      );

  static ExportTable products(List<Product> list, CatalogStore catalog) =>
      ExportTable(
        title: 'Products',
        headers: const [
          'ID',
          'Name',
          'Category',
          'Variants',
          'Min price',
          'Max price',
          'Stock',
          'Stock status',
          'Status',
          'Badge',
        ],
        moneyColumns: const {4, 5},
        pdfFlex: const [2, 3.4, 1.6, 0.9, 1.3, 1.3, 0.8, 1.3, 1, 1.2],
        rows: [
          for (final p in list)
            [
              p.id,
              p.name,
              catalog.categoryName(p.categoryId),
              p.variants.length,
              p.minPrice,
              p.maxPrice,
              p.totalStock,
              p.stockLabel,
              p.isActive ? 'Active' : 'Hidden',
              p.badge ?? '',
            ],
        ],
      );

  static ExportTable variants(List<Product> list, CatalogStore catalog) =>
      ExportTable(
        title: 'Stock by variant',
        headers: const [
          'SKU',
          'Product',
          'Category',
          'Size',
          'Price',
          'Stock',
          'Stock value',
        ],
        moneyColumns: const {4, 6},
        pdfFlex: const [2.6, 3.4, 1.6, 1, 1.3, 0.8, 1.4],
        rows: [
          for (final p in list)
            for (final v in p.variants)
              [
                v.sku,
                p.name,
                catalog.categoryName(p.categoryId),
                v.label,
                v.price,
                v.stock,
                v.price * v.stock,
              ],
        ],
      );

  static ExportTable orders(List<Order> list) => ExportTable(
    title: 'Orders',
    headers: const [
      'Order',
      'Invoice',
      'Date',
      'Customer',
      'Phone',
      'Area',
      'Items',
      'Subtotal',
      'Discount',
      'Delivery',
      'Total',
      'Payment',
      'Payment status',
      'Status',
    ],
    moneyColumns: const {7, 8, 9, 10},
    pdfFlex: const [
      1.5,
      1.6,
      1.9,
      2,
      1.5,
      1.3,
      0.7,
      1.2,
      1.1,
      1,
      1.2,
      2,
      1.2,
      1.8,
    ],
    pdfColumns: const [0, 2, 3, 5, 6, 8, 10, 11, 12, 13],
    rows: [
      for (final o in list)
        [
          o.id,
          o.invoiceNo,
          o.placedOn,
          o.customer.name,
          o.customer.phone,
          o.address.area,
          o.itemCount,
          o.subtotal,
          o.discountTotal,
          o.shipping,
          o.total,
          o.paymentMethod,
          o.paymentLabel,
          o.status.label,
        ],
    ],
  );

  static ExportTable orderLines(List<Order> list) => ExportTable(
    title: 'Order lines',
    headers: const [
      'Order',
      'Date',
      'SKU',
      'Product',
      'Size',
      'Qty',
      'Unit price',
      'Discount',
      'Amount',
      'Status',
    ],
    pdfFlex: const [1.5, 1.9, 2.6, 3, 1, 0.6, 1.2, 1.1, 1.2, 1.6],
    moneyColumns: const {6, 7, 8},
    rows: [
      for (final o in list)
        for (final (i, l) in o.lines.indexed)
          [
            o.id,
            o.placedOn,
            l.sku,
            l.name,
            l.variant,
            l.quantity,
            l.unitPrice,
            o.lineDiscountAmount(i),
            o.lineNet(i),
            o.status.label,
          ],
    ],
  );

  static ExportTable invoices(List<Order> list) => ExportTable(
    title: 'Invoice register',
    headers: const [
      'Invoice',
      'Date',
      'Order',
      'Customer',
      'Subtotal',
      'Discount',
      'Delivery',
      'Total',
      'Payment',
      'Payment status',
      'Invoice status',
    ],
    moneyColumns: const {4, 5, 6, 7},
    pdfFlex: const [1.7, 1.4, 1.5, 2.2, 1.2, 1.1, 1, 1.2, 2, 1.2, 1],
    pdfColumns: const [0, 1, 2, 3, 5, 7, 8, 9, 10],
    rows: [
      for (final o in list)
        [
          o.invoiceNo,
          formatShortDate(o.placedOn),
          o.id,
          o.customer.name,
          o.subtotal,
          o.discountTotal,
          o.shipping,
          o.total,
          o.paymentMethod,
          o.status.isVoid && o.paymentStatus == PaymentStatus.pending
              ? '-'
              : o.paymentLabel,
          o.status.isVoid ? 'Void' : 'Issued',
        ],
    ],
  );

  static List<ExportTable> report(SalesReport r) {
    ExportTable group(
      String title,
      String label,
      List<ReportRow> rows,
    ) => ExportTable(
      title: title,
      headers: [label, 'Orders', 'Units', 'Revenue', 'Share'],
      moneyColumns: const {3},
      pdfFlex: const [4, 1, 1, 1.6, 1],
      rows: () {
        final total = rows.fold<double>(0, (s, x) => s + x.revenue);
        return [
          for (final x in rows)
            [
              x.label,
              x.orders,
              x.units,
              x.revenue,
              '${total == 0 ? 0 : (x.revenue / total * 100).toStringAsFixed(1)}%',
            ],
        ];
      }(),
    );
    return [
      group('Sales by category', 'Category', r.byCategory),
      group('Top products', 'Product', r.byProduct.take(15).toList()),
      group('Payment methods', 'Method', r.byPayment),
      group('Delivery methods', 'Method', r.byDelivery),
      group('Sales by area', 'Area', r.byArea),
      group('Top customers', 'Customer', r.byCustomer.take(10).toList()),
    ];
  }

  static ExportTable reportSummary(SalesReport r) => ExportTable(
    title: 'Summary',
    headers: const ['Metric', 'Value'],
    rows: [
      ['Period', '${formatShortDate(r.from)} - ${formatShortDate(r.to)}'],
      ['Gross sales (QAR)', r.grossSales],
      ['Delivery fees (QAR)', r.deliveryFees],
      ['Net sales excl. delivery (QAR)', r.netSales],
      ['Orders', r.orderCount],
      ['Average order value (QAR)', r.averageOrderValue],
      ['Units sold', r.unitsSold],
      ['Unique customers', r.uniqueCustomers],
      ['Cancelled orders', r.cancelledCount],
      ['Awaiting payment collection (QAR)', r.pendingCollection],
    ],
  );

  static ExportTable reportDaily(SalesReport r) => ExportTable(
    title: 'Daily sales',
    headers: const ['Date', 'Orders', 'Revenue'],
    moneyColumns: const {2},
    rows: [
      for (final d in r.daily) [formatShortDate(d.day), d.orders, d.revenue],
    ],
  );

  // -------------------------------------------------------------- Saving ---

  static Future<void> excel(
    BuildContext context,
    List<ExportTable> tables,
    String baseName, {
    String subtitle = '',
    bool dated = true,
  }) async {
    final now = DateTime.now();
    final bytes = ExcelService.build(
      tables,
      subtitle: subtitle.isEmpty
          ? 'Generated ${formatDateTime(now)}'
          : subtitle,
    );
    final name = dated
        ? 'aflah_${baseName}_${fileStamp(now)}.xlsx'
        : 'aflah_$baseName.xlsx';
    saveFile(bytes, name, ExcelService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileSpreadsheet);
    }
  }

  static Future<void> pdf(
    BuildContext context,
    List<ExportTable> tables,
    String baseName, {
    required String title,
    String subtitle = '',
    List<SummaryTile> summary = const [],
    List<(String, String)> closing = const [],
  }) async {
    final now = DateTime.now();
    final bytes = await PdfService.tables(
      tables,
      title: title,
      subtitle: subtitle,
      summary: summary,
      closing: closing,
    );
    final name = 'aflah_${baseName}_${fileStamp(now)}.pdf';
    saveFile(bytes, name, PdfService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileText);
    }
  }

  static Future<void> invoicePdf(
    BuildContext context,
    List<Order> orders, {
    bool packingSlip = false,
  }) async {
    final bytes = await PdfService.invoices(orders, packingSlip: packingSlip);
    final kind = packingSlip ? 'packing_slip' : 'invoice';
    final name = orders.length == 1
        ? 'aflah_${kind}_${packingSlip ? orders.first.id : orders.first.invoiceNo}.pdf'
        : 'aflah_${kind}s_${orders.length}_${fileStamp(DateTime.now())}.pdf';
    saveFile(bytes, name, PdfService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileText);
    }
  }

  static Future<void> receiptPdf(
    BuildContext context,
    Order o,
    PaymentReceipt r,
  ) async {
    final bytes = await PdfService.receipt(o, r);
    final name = 'aflah_receipt_${r.number}.pdf';
    saveFile(bytes, name, PdfService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileText);
    }
  }

  static Future<void> purchasePdf(
    BuildContext context,
    Purchase p, {
    required String Function(String warehouseId) warehouseName,
  }) async {
    final bytes = await PdfService.purchaseOrder(
      p,
      warehouseName: warehouseName,
    );
    final name = 'aflah_purchase_order_${p.id}.pdf';
    saveFile(bytes, name, PdfService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileText);
    }
  }

  static Future<void> reportPdf(BuildContext context, SalesReport r) async {
    final bytes = await PdfService.salesReport(r, report(r));
    final name =
        'aflah_sales_report_${fileStamp(r.from)}-${fileStamp(r.to)}.pdf';
    saveFile(bytes, name, PdfService.mime);
    if (context.mounted) {
      showToast(context, 'Downloaded $name', icon: LucideIcons.fileText);
    }
  }

  static Future<void> reportExcel(
    BuildContext context,
    SalesReport r,
    List<Order> ordersInRange,
  ) => excel(
    context,
    [reportSummary(r), reportDaily(r), ...report(r), orders(ordersInRange)],
    'sales_report_${fileStamp(r.from)}-${fileStamp(r.to)}',
    dated: false,
    subtitle:
        'Sales report ${formatShortDate(r.from)} - ${formatShortDate(r.to)}',
  );
}
