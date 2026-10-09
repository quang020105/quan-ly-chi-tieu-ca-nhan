import 'package:intl/intl.dart';
import '../../../core/time/calendar_date.dart';
import '../../transactions/domain/financial_transaction.dart';

String reportDateLabel(CalendarDate date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
String reportTypeLabel(TransactionType type) {
  if (type == TransactionType.income) return 'Thu';
  return 'Chi';
}

String reportVnd(int value) => NumberFormat.currency(
  locale: 'vi_VN',
  symbol: '₫',
  decimalDigits: 0,
).format(value);
