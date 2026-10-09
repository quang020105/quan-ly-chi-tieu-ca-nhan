import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/csv_cells.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_filter_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import '../../support/white_box_cases.dart';

CalendarDate calendar(int day) =>
    (CalendarDate.create(2026, 10, day) as Success<CalendarDate>).value;
void main() {
  for (final data in reportFilterCases) {
    test('validateReportFilter_${data.name}', () {
      final result = validateReportFilter(data.input);
      if (data.error != null) {
        expect(result, isA<Failure<ReportFilter>>());
        expect((result as Failure<ReportFilter>).code, data.error);
      } else {
        expect(result, isA<Success<ReportFilter>>());
        final filter = (result as Success<ReportFilter>).value;
        expect(filter.fromDate, calendar(data.fromDay));
        expect(filter.toDate, calendar(data.toDay));
        expect(filter.format.name, data.input.format);
        expect(filter.transactionType?.name, data.input.transactionType);
        expect(filter.categoryId, data.input.categoryId);
      }
    });
  }
  for (final data in csvCases) {
    test('escapeCsvValue_${data.name}', () {
      final result = escapeCsvValue(data.value, alwaysQuote: data.alwaysQuote);
      expect(
        result,
        data.expected,
      ); // Literal expected bytes, not another encoder/mock.
    });
  }
}
