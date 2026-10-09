import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_data_builder.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/pdf_report_generator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/report_font_loader.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';

class FileFonts implements ReportFontLoader {
  @override
  Future<ReportFonts> load() async => ReportFonts(
    ByteData.sublistView(
      await File('assets/fonts/NotoSans-Regular.ttf').readAsBytes(),
    ),
    ByteData.sublistView(
      await File('assets/fonts/NotoSans-Bold.ttf').readAsBytes(),
    ),
  );
}

class FailingFonts implements ReportFontLoader {
  @override
  Future<ReportFonts> load() =>
      Future.error(const FileSystemException('Font unavailable'));
}

void main() {
  test(
    'layout splitting preserves combining Vietnamese marks and complete words',
    () {
      final decomposed =
          '${List.filled(99, 'a').join()}e\u0301${List.filled(20, 'b').join()}';
      final parts = splitPdfCell(decomposed);
      expect(parts.join(), decomposed);
      expect(parts.any((part) => part.startsWith('\u0301')), isFalse);
      final words = List.filled(20, 'Thanh toán tiền điện ').join();
      expect(splitPdfCell(words).join(), words);
      expect(splitPdfCell(words).first.endsWith(' '), isTrue);
    },
  );
  final date =
      (CalendarDate.create(2026, 10, 8) as Success<CalendarDate>).value;
  ReportData data(List<ReportRow> rows) => ReportData(
    fromDate: date,
    toDate: date,
    rows: rows,
    summary: buildReportSummary(rows),
  );
  Future<void> fixture(String name, GeneratedReport report) async {
    final folder = Directory('.dart_tool/tmp/pdfs');
    await folder.create(recursive: true);
    await File(
      '${folder.path}/$name.pdf',
    ).writeAsBytes(report.bytes, flush: true);
  }

  test(
    'PDF no-data is generated; fixture text/render verified by QA script',
    () async {
      final result = await PdfReportGenerator(FileFonts()).generate(data([]));
      expect(result, isA<Success<GeneratedReport>>());
      final report = (result as Success<GeneratedReport>).value;
      expect(report.bytes.take(4), [37, 80, 68, 70]);
      await fixture('empty', report);
      expect(buildPdfTableRows([]), isEmpty);
      expect(pdfNoDataMessage, 'Không phát sinh giao dịch trong kỳ');
    },
  );
  test(
    '2000 records generate many-page PDF without fixed 20-page limit',
    () async {
      final rows = List.generate(
        2000,
        (index) => ReportRow(
          date: date,
          type: index.isEven ? TransactionType.income : TransactionType.expense,
          categoryName: 'Tiền điện',
          amount: 1,
          note:
              'REC${index.toString().padLeft(5, '0')} Thanh toán chi phí tháng mười',
        ),
      );
      final physicalRows = buildPdfTableRows(rows);
      expect(physicalRows.length, 2000);
      final result = await PdfReportGenerator(FileFonts()).generate(data(rows));
      expect(result, isA<Success<GeneratedReport>>());
      await fixture('many', (result as Success<GeneratedReport>).value);
    },
  );
  test(
    'very long category and newline note are split without truncation/duplicate amount',
    () async {
      final category = List.filled(250, 'Danh mục tiếng Việt rất dài\n').join();
      final note =
          '${List.filled(120, '\n').join()}LONG_RECORD Thanh toán tiền điện';
      expect(splitPdfCell(category).join(), category);
      expect(splitPdfCell(note).join(), note);
      final rows = [
        ReportRow(
          date: date,
          type: TransactionType.expense,
          categoryName: category,
          amount: 123,
          note: note,
        ),
      ];
      final table = buildPdfTableRows(rows);
      expect(table.where((row) => row[3].isNotEmpty).length, 1);
      expect(table.map((row) => row[2]).join(), category);
      expect(table.map((row) => row[4]).join(), note);
      final result = await PdfReportGenerator(FileFonts()).generate(data(rows));
      expect(result, isA<Success<GeneratedReport>>());
      await fixture('long', (result as Success<GeneratedReport>).value);
    },
  );
  test(
    'font/load generation failure remains typed failure, retry is possible',
    () async {
      final result = await PdfReportGenerator(
        FailingFonts(),
      ).generate(data([]));
      expect((result as Failure).code, DomainErrorCode.reportGenerationFailure);
      expect(
        await PdfReportGenerator(FileFonts()).generate(data([])),
        isA<Success<GeneratedReport>>(),
      );
    },
  );
}
