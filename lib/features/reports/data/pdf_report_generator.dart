import 'package:pdf/pdf.dart';
import 'package:characters/characters.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../core/errors/domain_result.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';
import 'report_font_loader.dart';
import 'report_text.dart';

const pdfReportTitle = 'BÁO CÁO THU CHI CÁ NHÂN';
const pdfReportHeaders = ['Ngày', 'Loại', 'Danh mục', 'Số tiền', 'Ghi chú'];
const pdfNoDataMessage = 'Không phát sinh giao dịch trong kỳ';

/// Layout chunks only: no truncation, input limit or new business rule.
/// Bounded characters AND explicit newlines keep a table row below page height.
List<String> splitPdfCell(String value) {
  final chunks = <String>[];
  var buffer = StringBuffer(), count = 0, lines = 0;
  for (final character in value.characters) {
    buffer.write(character);
    count += character.runes.length;
    if (character.contains('\n')) lines++;
    if (count >= 100 || lines >= 5) {
      final text = buffer.toString();
      var cut = text.length;
      if (lines < 5) {
        final boundaries = RegExp(r'\s+').allMatches(text).toList();
        if (boundaries.isNotEmpty) {
          final candidate = boundaries.last.end;
          if (candidate > text.length ~/ 2) cut = candidate;
        }
      }
      chunks.add(text.substring(0, cut));
      final remainder = text.substring(cut);
      buffer = StringBuffer(remainder);
      count = remainder.runes.length;
      lines = '\n'.allMatches(remainder).length;
    }
  }
  if (buffer.isNotEmpty) chunks.add(buffer.toString());
  if (chunks.isEmpty) chunks.add('');
  return chunks;
}

List<List<String>> buildPdfTableRows(List<ReportRow> rows) {
  final table = <List<String>>[];
  for (final row in rows) {
    final category = splitPdfCell(row.categoryName),
        note = splitPdfCell(row.note);
    var count = category.length;
    if (note.length > count) count = note.length;
    for (var index = 0; index < count; index++) {
      var date = '', type = '', amount = '', categoryPart = '', notePart = '';
      if (index == 0) {
        date = reportDateLabel(row.date);
        type = reportTypeLabel(row.type);
        amount = reportVnd(row.amount);
      }
      if (index < category.length) categoryPart = category[index];
      if (index < note.length) notePart = note[index];
      table.add([date, type, categoryPart, amount, notePart]);
    }
  }
  return table;
}

final class PdfReportGenerator implements ReportGenerator {
  const PdfReportGenerator(this.fonts);
  final ReportFontLoader fonts;
  @override
  Future<DomainResult<GeneratedReport>> generate(ReportData data) async {
    try {
      final loaded = await fonts.load();
      final font = pw.Font.ttf(loaded.regular), bold = pw.Font.ttf(loaded.bold);
      final document = pw.Document(
        title: pdfReportTitle,
        theme: pw.ThemeData.withFont(base: font, bold: bold),
      );
      final rows = buildPdfTableRows(data.rows);
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          maxPages: rows.length + 10,
          header: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                pdfReportTitle,
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Khoảng thời gian: ${reportDateLabel(data.fromDate)} - ${reportDateLabel(data.toDate)}',
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.SizedBox(height: 12),
            ],
          ),
          footer: (context) => pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Đơn vị: VND', style: const pw.TextStyle(fontSize: 8)),
                pw.Text(
                  'Trang ${context.pageNumber}/${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ],
            ),
          ),
          build: (context) => [
            pw.Row(
              children: [
                _summary('Tổng thu', data.summary.totalIncome),
                _summary('Tổng chi', data.summary.totalExpense),
                _summary('Chênh lệch', data.summary.difference),
              ],
            ),
            pw.SizedBox(height: 16),
            _table(rows),
            if (data.rows.isEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 12),
                child: pw.Text(
                  pdfNoDataMessage,
                  style: const pw.TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      );
      return Success(
        GeneratedReport(format: ReportFormat.pdf, bytes: await document.save()),
      );
    } catch (_) {
      return const Failure(DomainErrorCode.reportGenerationFailure);
    }
  }

  pw.Widget _table(List<List<String>> rows) => pw.Table(
    columnWidths: const {
      0: pw.FixedColumnWidth(65),
      1: pw.FixedColumnWidth(30),
      2: pw.FlexColumnWidth(1),
      3: pw.FixedColumnWidth(85),
      4: pw.FlexColumnWidth(1.8),
    },
    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    children: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: [
          for (final title in pdfReportHeaders) _cell(title, header: true),
        ],
      ),
      for (final row in rows)
        pw.TableRow(
          children: [
            for (var index = 0; index < row.length; index++)
              _cell(row[index], right: index == 3),
          ],
        ),
    ],
  );
  pw.Widget _summary(String label, int amount) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 4),
          pw.Text(
            reportVnd(amount),
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    ),
  );
  pw.Widget _cell(String value, {bool header = false, bool right = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.all(5),
        child: pw.Text(
          value,
          textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: 8.5,
            fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );
}
