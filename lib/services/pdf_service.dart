import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/company.dart';
import '../models/order.dart';
import '../state/sales_report.dart';
import '../theme/app_theme.dart';
import 'export_table.dart';

/// Builds branded PDF documents (A4) with the built-in Helvetica font.
class PdfService {
  PdfService._();

  static const mime = 'application/pdf';

  static final _maroon = PdfColor.fromHex('#7A1F24');
  static final _maroonSoft = PdfColor.fromHex('#F5E8E8');
  static final _grey = PdfColor.fromHex('#675B5C');
  static final _line = PdfColor.fromHex('#E6E2D8');
  static final _zebra = PdfColor.fromHex('#FAF8F5');

  static pw.MemoryImage? _logo;

  static Future<pw.MemoryImage?> _loadLogo() async {
    if (_logo != null) return _logo;
    try {
      final data = await rootBundle.load('assets/images/aflah_logo.png');
      _logo = pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      _logo = null; // PDFs still build without the logo
    }
    return _logo;
  }

  /// Helvetica only covers Latin-1, so map typographic characters to ASCII.
  static String _s(Object? v) {
    final t = switch (v) {
      null => '',
      double d => qar(d),
      DateTime d => formatDateTime(d),
      _ => v.toString(),
    };
    return t
        .replaceAll(RegExp('[–—]'), '-')
        .replaceAll('•', '|')
        .replaceAll(RegExp('[‘’]'), "'")
        .replaceAll(RegExp('[“”]'), '"')
        .replaceAll('…', '...')
        .replaceAll('×', 'x')
        .replaceAll(RegExp(r'[^\x00-\xFF]'), '');
  }

  static pw.Document _doc() => pw.Document(
    title: 'AFLAH',
    author: Company.name,
    theme: pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
      italic: pw.Font.helveticaOblique(),
    ),
  );

  static pw.TextStyle _t(double size, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color ?? PdfColors.black,
      );

  static pw.Widget _brandHeader(
    pw.MemoryImage? logo,
    String title,
    String subtitle,
  ) => pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 10),
    margin: const pw.EdgeInsets.only(bottom: 14),
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _maroon, width: 1.5)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null) pw.Image(logo, height: 40),
        if (logo != null) pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(_s(title), style: _t(16, bold: true, color: _maroon)),
              if (subtitle.isNotEmpty)
                pw.Text(_s(subtitle), style: _t(9, color: _grey)),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(Company.name, style: _t(8, bold: true)),
            pw.Text(
              '${Company.email}  |  ${Company.phone}',
              style: _t(8, color: _grey),
            ),
          ],
        ),
      ],
    ),
  );

  static pw.Widget _footer(pw.Context ctx, DateTime generated) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 10),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          _s('Generated ${formatDateTime(generated)} | AFLAH Admin'),
          style: _t(7.5, color: _grey),
        ),
        pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: _t(7.5, color: _grey),
        ),
      ],
    ),
  );

  /// Title + table as separate items so long tables can span pages.
  static List<pw.Widget> _table(ExportTable t, {bool showTitle = true}) {
    final cols = t.pdfColumns ?? [for (var i = 0; i < t.headers.length; i++) i];
    bool numeric(int c) =>
        t.moneyColumns.contains(c) ||
        (t.rows.isNotEmpty &&
            c < t.rows.first.length &&
            t.rows.first[c] is num);
    String cell(int c, Object? v) => t.moneyColumns.contains(c) && v is num
        ? qar(v).replaceFirst('QAR ', '')
        : _s(v);
    final align = <int, pw.Alignment>{
      for (var i = 0; i < cols.length; i++)
        i: numeric(cols[i])
            ? pw.Alignment.centerRight
            : pw.Alignment.centerLeft,
    };
    return [
      if (showTitle) ...[
        pw.Text(_s(t.title), style: _t(11.5, bold: true, color: _maroon)),
        pw.SizedBox(height: 6),
      ],
      if (t.rows.isEmpty)
        pw.Text('No records for this selection.', style: _t(9, color: _grey))
      else
        pw.TableHelper.fromTextArray(
          headers: [
            for (final c in cols)
              _s(
                t.moneyColumns.contains(c)
                    ? '${t.headers[c]} (QAR)'
                    : t.headers[c],
              ),
          ],
          data: [
            for (final r in t.rows)
              [for (final c in cols) cell(c, c < r.length ? r[c] : null)],
          ],
          headerStyle: _t(8.5, bold: true, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: _maroon),
          cellStyle: _t(8.5),
          cellAlignments: align,
          headerAlignments: align,
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 5,
            vertical: 4,
          ),
          oddRowDecoration: pw.BoxDecoration(color: _zebra),
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _line, width: 0.5),
            bottom: pw.BorderSide(color: _line, width: 0.5),
          ),
          columnWidths: t.pdfFlex == null
              ? null
              : {
                  for (var i = 0; i < cols.length; i++)
                    i: pw.FlexColumnWidth(t.pdfFlex![cols[i]]),
                },
        ),
    ];
  }

  /// One or more tables as a branded report.
  static Future<Uint8List> tables(
    List<ExportTable> tables, {
    required String title,
    String subtitle = '',
    bool? landscape,
  }) async {
    final logo = await _loadLogo();
    final generated = DateTime.now();
    final wide =
        landscape ??
        tables.any((t) => (t.pdfColumns?.length ?? t.headers.length) > 6);
    final doc = _doc();
    doc.addPage(
      pw.MultiPage(
        maxPages: 1000,
        pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => ctx.pageNumber == 1
            ? _brandHeader(logo, title, subtitle)
            : pw.SizedBox(),
        footer: (ctx) => _footer(ctx, generated),
        build: (ctx) => [
          for (final t in tables) ...[
            ..._table(t, showTitle: tables.length > 1),
            pw.SizedBox(height: 16),
          ],
        ],
      ),
    );
    return doc.save();
  }

  // ------------------------------------------------------------ Invoices ---

  static pw.Widget _kv(
    String k,
    String v, {
    bool bold = false,
    double size = 9.5,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          _s(k),
          style: _t(size, bold: bold, color: bold ? null : _grey),
        ),
        pw.Text(_s(v), style: _t(size, bold: bold)),
      ],
    ),
  );

  static List<pw.Widget> _invoiceBody(
    Order o,
    pw.MemoryImage? logo, {
    bool packingSlip = false,
  }) {
    final cancelled = o.status == OrderStatus.cancelled;
    final lineDisc = o.lineDiscountTotal > 0;
    pw.Widget block(String title, List<String> lines) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _s(title.toUpperCase()),
          style: _t(8, bold: true, color: _maroon),
        ),
        pw.SizedBox(height: 4),
        for (final l in lines) pw.Text(_s(l), style: _t(9.5)),
      ],
    );

    return [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (logo != null) pw.Image(logo, height: 64),
          pw.SizedBox(width: 14),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(Company.name, style: _t(11, bold: true)),
                pw.Text(Company.addressLine, style: _t(9, color: _grey)),
                pw.Text(
                  '${Company.email}  |  Tel ${Company.phone}',
                  style: _t(9, color: _grey),
                ),
                pw.Text('Mobile ${Company.mobile}', style: _t(9, color: _grey)),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                packingSlip
                    ? 'PACKING SLIP'
                    : (cancelled ? 'INVOICE (VOID)' : 'INVOICE'),
                style: _t(20, bold: true, color: _maroon),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                _s(packingSlip ? o.id : o.invoiceNo),
                style: _t(10, bold: true),
              ),
              pw.Text(
                _s('Date: ${formatShortDate(o.placedOn)}'),
                style: _t(9, color: _grey),
              ),
              pw.Text(_s('Order: ${o.id}'), style: _t(9, color: _grey)),
            ],
          ),
        ],
      ),
      pw.SizedBox(height: 18),
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: _maroonSoft,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: block('Bill to', [
                o.customer.name,
                o.customer.email,
                o.customer.phone,
              ]),
            ),
            pw.Expanded(
              child: block('Deliver to', [o.customer.name, ...o.address.lines]),
            ),
            pw.Expanded(
              child: block('Details', [
                o.deliveryMethod,
                if (!packingSlip) o.paymentMethod,
                if (!packingSlip) 'Payment: ${o.paymentStatus.label}',
                'Status: ${o.status.label}',
              ]),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 16),
      pw.TableHelper.fromTextArray(
        headers: packingSlip
            ? ['#', 'Item', 'Size', 'SKU', 'Qty', 'Packed']
            : [
                '#',
                'Item',
                'Size',
                'SKU',
                'Qty',
                'Unit price',
                if (lineDisc) 'Discount',
                'Amount',
              ],
        data: [
          for (var i = 0; i < o.lines.length; i++)
            packingSlip
                ? [
                    '${i + 1}',
                    _s(o.lines[i].name),
                    _s(o.lines[i].variant),
                    _s(o.lines[i].sku),
                    '${o.lines[i].quantity}',
                    '[  ]',
                  ]
                : [
                    '${i + 1}',
                    _s(o.lines[i].name),
                    _s(o.lines[i].variant),
                    _s(o.lines[i].sku),
                    '${o.lines[i].quantity}',
                    qar(o.lines[i].unitPrice),
                    if (lineDisc)
                      o.lineDiscounts[i] == null
                          ? '-'
                          : '-${qar(o.lineDiscountAmount(i))}'
                                '${o.lineDiscounts[i]!.isPercent ? ' (${o.lineDiscounts[i]!.label})' : ''}',
                    qar(o.lineNet(i)),
                  ],
        ],
        headerStyle: _t(8.5, bold: true, color: PdfColors.white),
        headerDecoration: pw.BoxDecoration(color: _maroon),
        cellStyle: _t(9),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        oddRowDecoration: pw.BoxDecoration(color: _zebra),
        border: pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _line, width: 0.5),
          bottom: pw.BorderSide(color: _line, width: 0.5),
        ),
        columnWidths: packingSlip
            ? {
                0: const pw.FixedColumnWidth(22),
                1: const pw.FlexColumnWidth(4),
                2: const pw.FlexColumnWidth(1.4),
                3: const pw.FlexColumnWidth(2.6),
                4: const pw.FixedColumnWidth(32),
                5: const pw.FixedColumnWidth(48),
              }
            : {
                0: const pw.FixedColumnWidth(22),
                1: pw.FlexColumnWidth(lineDisc ? 3.4 : 4),
                2: const pw.FlexColumnWidth(1.4),
                3: pw.FlexColumnWidth(lineDisc ? 2.2 : 2.6),
                4: const pw.FixedColumnWidth(30),
                5: const pw.FlexColumnWidth(1.6),
                6: pw.FlexColumnWidth(lineDisc ? 2.2 : 1.6),
                if (lineDisc) 7: const pw.FlexColumnWidth(1.6),
              },
        cellAlignments: packingSlip
            ? {4: pw.Alignment.center, 5: pw.Alignment.center}
            : {
                4: pw.Alignment.center,
                5: pw.Alignment.centerRight,
                6: pw.Alignment.centerRight,
                if (lineDisc) 7: pw.Alignment.centerRight,
              },
      ),
      pw.SizedBox(height: 12),
      if (!packingSlip)
        pw.Row(
          children: [
            pw.Spacer(flex: 3),
            pw.Expanded(
              flex: 2,
              child: pw.Column(
                children: [
                  _kv('Subtotal (${o.itemCount} items)', qar(o.subtotal)),
                  if (o.lineDiscountTotal > 0)
                    _kv('Item discounts', '-${qar(o.lineDiscountTotal)}'),
                  if (o.orderDiscount case final d?)
                    _kv(
                      'Order discount (${d.label})',
                      '-${qar(o.orderDiscountAmount)}',
                    ),
                  _kv(
                    o.deliveryMethod,
                    o.shipping == 0 ? 'FREE' : qar(o.shipping),
                  ),
                  pw.Divider(color: _line),
                  _kv('Total (QAR)', qar(o.total), bold: true, size: 12),
                  if (o.hasDiscount)
                    _kv(
                      'Total discount',
                      '-${qar(o.discountTotal)}',
                      bold: true,
                    ),
                  if (o.isCredit) ...[
                    pw.SizedBox(height: 4),
                    _kv(
                      'Payment terms',
                      'Credit ${o.credit!.describe(formatShortDate)}',
                    ),
                    if (o.creditDue case final due?)
                      _kv('Credit date', formatShortDate(due)),
                    if (o.paid > 0) _kv('Received', '-${qar(o.paid)}'),
                    _kv('Balance due', qar(o.balance), bold: true),
                  ],
                  pw.SizedBox(height: 4),
                  pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(
                      cancelled
                          ? 'This order was cancelled. No amount is due.'
                          : o.paymentStatus == PaymentStatus.paid
                          ? 'Paid in full - thank you.'
                          : o.isCredit
                          ? (o.creditDue == null
                                ? 'Payable ${o.credit!.days} days after delivery.'
                                : 'Payable by ${formatShortDate(o.creditDue!)}.')
                          : 'Amount due on delivery.',
                      style: _t(8.5, color: _grey),
                    ),
                  ),
                ],
              ),
            ),
          ],
        )
      else
        pw.Text(
          _s(
            'Total items: ${o.itemCount}   |   Packed by: ______________   |   Checked by: ______________',
          ),
          style: _t(9.5),
        ),
      pw.Spacer(),
      pw.Divider(color: _line),
      pw.Text(
        packingSlip
            ? 'Please check the items above before sealing the package.'
            : 'Thank you for shopping with AFLAH. Questions about this invoice? Write to ${Company.email}.',
        style: _t(8.5, color: _grey),
      ),
    ];
  }

  /// A single invoice, or several invoices (one per page).
  static Future<Uint8List> invoices(
    List<Order> orders, {
    bool packingSlip = false,
  }) async {
    final logo = await _loadLogo();
    final doc = _doc();
    for (final o in orders) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: _invoiceBody(o, logo, packingSlip: packingSlip),
          ),
        ),
      );
    }
    return doc.save();
  }

  // -------------------------------------------------------- Sales report ---

  static Future<Uint8List> salesReport(
    SalesReport r,
    List<ExportTable> sections,
  ) async {
    final logo = await _loadLogo();
    final generated = DateTime.now();
    final doc = _doc();

    pw.Widget kpi(String label, String value) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.all(3),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(_s(label), style: _t(7.5, color: _grey)),
            pw.SizedBox(height: 3),
            pw.Text(_s(value), style: _t(12, bold: true)),
          ],
        ),
      ),
    );

    final daily = r.daily;
    // Weekly buckets keep the chart readable for long ranges.
    final buckets = <(String, double)>[];
    final step = daily.length > 45 ? 7 : 1;
    for (var i = 0; i < daily.length; i += step) {
      final chunk = daily.skip(i).take(step);
      buckets.add((
        formatDayMonth(chunk.first.day),
        chunk.fold<double>(0, (s, p) => s + p.revenue),
      ));
    }
    final maxV = buckets.fold<double>(1, (m, b) => b.$2 > m ? b.$2 : m);

    doc.addPage(
      pw.MultiPage(
        maxPages: 1000,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => ctx.pageNumber == 1
            ? _brandHeader(
                logo,
                'Sales Report',
                '${formatShortDate(r.from)} - ${formatShortDate(r.to)}',
              )
            : pw.SizedBox(),
        footer: (ctx) => _footer(ctx, generated),
        build: (ctx) => [
          pw.Row(
            children: [
              kpi('Gross sales', qar(r.grossSales)),
              kpi('Net sales (excl. delivery)', qar(r.netSales)),
              kpi('Orders', '${r.orderCount}'),
            ],
          ),
          pw.Row(
            children: [
              kpi('Average order value', qar(r.averageOrderValue)),
              kpi('Units sold', '${r.unitsSold}'),
              kpi('Customers', '${r.uniqueCustomers}'),
              kpi('Cancelled', '${r.cancelledCount}'),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            step == 7 ? 'Revenue by week' : 'Revenue by day',
            style: _t(11.5, bold: true, color: _maroon),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            height: 120,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                for (final b in buckets)
                  pw.Expanded(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 1),
                      child: pw.Container(
                        height: 2 + 110 * b.$2 / maxV,
                        color: _maroon,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(_s(buckets.first.$1), style: _t(7, color: _grey)),
              pw.Text(_s('Peak ${qar(maxV)}'), style: _t(7, color: _grey)),
              pw.Text(_s(buckets.last.$1), style: _t(7, color: _grey)),
            ],
          ),
          pw.SizedBox(height: 16),
          for (final t in sections) ...[..._table(t), pw.SizedBox(height: 16)],
        ],
      ),
    );
    return doc.save();
  }
}
