import 'package:intl/intl.dart';
import '../../../core/time/calendar_date.dart';
import '../domain/financial_transaction.dart';

String formatTransactionVnd(int amount) => NumberFormat.currency(
  locale: 'vi_VN',
  symbol: '₫',
  decimalDigits: 0,
).format(amount);
String transactionDateInput(CalendarDate date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String formatTransactionDate(CalendarDate date) => DateFormat(
  'dd/MM/yyyy',
).format(DateTime.utc(date.year, date.month, date.day));
String transactionTypeLabel(TransactionType type) => switch (type) {
  TransactionType.income => 'Thu',
  TransactionType.expense => 'Chi',
};
