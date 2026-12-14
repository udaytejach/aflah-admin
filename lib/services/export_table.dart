/// A tabular dataset that can be written to Excel or PDF.
class ExportTable {
  final String title;
  final List<String> headers;
  final List<List<Object?>> rows; // String, int, double (QAR), DateTime
  /// Columns holding money values (formatted as QAR).
  final Set<int> moneyColumns;

  /// Relative PDF column widths (defaults to equal), indexed like [headers].
  final List<double>? pdfFlex;

  /// Columns to include in PDFs (Excel always gets every column).
  final List<int>? pdfColumns;

  const ExportTable({
    required this.title,
    required this.headers,
    required this.rows,
    this.moneyColumns = const {},
    this.pdfFlex,
    this.pdfColumns,
  });
}

/// A headline figure shown in a box above a PDF report's tables, like the
/// KPI tiles on screen.
class SummaryTile {
  const SummaryTile(this.label, this.value, {this.note = '', this.color});
  final String label;
  final String value;
  final String note;

  /// Hex colour for the value, e.g. '#B91C1C'; dark when null.
  final String? color;
}

String fileStamp(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
