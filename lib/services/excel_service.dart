import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

import '../theme/app_theme.dart';
import 'export_table.dart';

/// Builds .xlsx workbooks: one sheet per [ExportTable].
class ExcelService {
  ExcelService._();

  static const mime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static Uint8List build(List<ExportTable> tables, {String subtitle = ''}) {
    final book = xl.Excel.createExcel();
    final defaultSheet = book.getDefaultSheet() ?? 'Sheet1';
    final usedNames = <String>{};

    final titleStyle = xl.CellStyle(bold: true, fontSize: 14);
    final subStyle = xl.CellStyle(
      italic: true,
      fontColorHex: xl.ExcelColor.fromHexString('#675B5C'),
    );
    final headStyle = xl.CellStyle(
      bold: true,
      fontColorHex: xl.ExcelColor.white,
      backgroundColorHex: xl.ExcelColor.fromHexString('#7A1F24'),
    );
    final moneyStyle = xl.CellStyle(numberFormat: xl.NumFormat.standard_4);

    for (final t in tables) {
      var name = t.title.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ');
      if (name.length > 31) name = name.substring(0, 31);
      var unique = name;
      var n = 2;
      while (!usedNames.add(unique)) {
        unique = '${name.substring(0, name.length.clamp(0, 28))} ${n++}';
      }
      final sheet = book[unique];

      void put(int col, int row, Object? v, [xl.CellStyle? style]) {
        final value = v is xl.CellValue ? v : _cell(v);
        if (value == null && style == null) return;
        sheet.updateCell(
          xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
          value,
          cellStyle: style,
        );
      }

      put(0, 0, xl.TextCellValue('AFLAH — ${t.title}'), titleStyle);
      if (subtitle.isNotEmpty) put(0, 1, xl.TextCellValue(subtitle), subStyle);
      // Row 2 is left blank; headers on row 3, data from row 4.
      for (var c = 0; c < t.headers.length; c++) {
        put(c, 3, xl.TextCellValue(t.headers[c]), headStyle);
      }
      for (var r = 0; r < t.rows.length; r++) {
        final row = t.rows[r];
        for (var c = 0; c < row.length; c++) {
          put(c, 4 + r, row[c], t.moneyColumns.contains(c) ? moneyStyle : null);
        }
      }
      for (var c = 0; c < t.headers.length; c++) {
        var w = t.headers[c].length;
        for (final r in t.rows.take(200)) {
          if (c < r.length) w = w > _text(r[c]).length ? w : _text(r[c]).length;
        }
        sheet.setColumnWidth(c, (w + 3).clamp(8, 60).toDouble());
      }
    }
    if (tables.isNotEmpty) {
      final first = book.sheets.keys.firstWhere((k) => k != defaultSheet);
      book.setDefaultSheet(first);
      book.delete(defaultSheet);
    }
    return Uint8List.fromList(book.encode()!);
  }

  static xl.CellValue? _cell(Object? v) => switch (v) {
    null => null,
    int i => xl.IntCellValue(i),
    double d => xl.DoubleCellValue(double.parse(d.toStringAsFixed(2))),
    DateTime d => xl.TextCellValue(formatDateTime(d)),
    _ => xl.TextCellValue(v.toString()),
  };

  static String _text(Object? v) => switch (v) {
    null => '',
    double d => d.toStringAsFixed(2),
    DateTime d => formatDateTime(d),
    _ => v.toString(),
  };
}
