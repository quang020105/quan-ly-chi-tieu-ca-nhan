import 'package:intl/intl.dart';
import '../../../core/time/calendar_date.dart';

String formatGoalVnd(int amount) => NumberFormat.currency(
  locale: 'vi_VN',
  name: 'VND',
  symbol: '₫',
  decimalDigits: 0,
).format(amount);

String formatGoalPercent(double progress) =>
    '${NumberFormat('0.##', 'vi_VN').format(progress)}%';

String deadlineInputValue(CalendarDate? date) {
  if (date == null) return '';
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

String formatGoalDeadline(CalendarDate? date) {
  if (date == null) return 'Không có thời hạn';
  return DateFormat(
    'dd/MM/yyyy',
  ).format(DateTime.utc(date.year, date.month, date.day));
}

/// UI-only clamp to satisfy ProgressIndicator's 0..1 API contract.
double indicatorValue(double progress) =>
    (progress / 100).clamp(0.0, 1.0).toDouble();
