import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_date_calculator.dart';
import '../../support/white_box_cases.dart';

void main() {
  for (final data in nextDateCases) {
    test('calculateNextDueDate_${data.name}', () {
      final current =
          (CalendarDate.create(data.year, data.month, data.day)
                  as Success<CalendarDate>)
              .value;
      // Real default policy and DateTime arithmetic; no fake pure calculator.
      final result = calculateNextDueDate(current, data.frequency);
      if (data.error != null) {
        expect(result, isA<Failure<CalendarDate>>());
        expect((result as Failure<CalendarDate>).code, data.error);
      } else {
        expect(result, isA<Success<CalendarDate>>());
        final next = (result as Success<CalendarDate>).value;
        expect(next.year, data.nextYear);
        expect(next.month, data.nextMonth);
        expect(next.day, data.nextDay);
      }
    });
  }
}
