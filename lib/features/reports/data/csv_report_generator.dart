import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/csv_cells.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';
import 'report_text.dart';

const csvReportHeaders = [
  'Ngày giao dịch',
  'Loại',
  'Danh mục',
  'Số tiền',
  'Ghi chú',
];

final class CsvReportGenerator implements ReportGenerator {
  const CsvReportGenerator();
  @override
  Future<DomainResult<GeneratedReport>> generate(ReportData data) async {
    try {
      final lines = <String>[
        const CsvEncoder().convert([csvReportHeaders]),
      ];
      for (final row in data.rows) {
        lines.add(
          [
            escapeCsvValue(reportDateLabel(row.date)),
            escapeCsvValue(reportTypeLabel(row.type)),
            escapeCsvValue(
              sanitizeCsvCell(row.categoryName),
              alwaysQuote: true,
            ),
            row.amount.toString(),
            escapeCsvValue(sanitizeCsvCell(row.note), alwaysQuote: true),
          ].join(','),
        );
      }
      final bytes = Uint8List.fromList(
        utf8.encode('\ufeff${lines.join('\r\n')}\r\n'),
      );
      return Success(GeneratedReport(format: ReportFormat.csv, bytes: bytes));
    } catch (_) {
      return const Failure(DomainErrorCode.reportGenerationFailure);
    }
  }
}
