import '../../../core/time/calendar_date.dart';
import 'financial_transaction.dart';

/// Raw form input; optional dates are parsed before reading transactions.
final class TransactionFilterInput {
  const TransactionFilterInput({
    this.keyword = '',
    this.fromDate,
    this.toDate,
    this.transactionType,
    this.categoryId,
  });
  final String keyword;
  final String? fromDate;
  final String? toDate;
  final String? transactionType;
  final String? categoryId;

  @override
  bool operator ==(Object other) {
    if (other is! TransactionFilterInput) return false;
    return keyword == other.keyword &&
        fromDate == other.fromDate &&
        toDate == other.toDate &&
        transactionType == other.transactionType &&
        categoryId == other.categoryId;
  }

  @override
  int get hashCode =>
      Object.hash(keyword, fromDate, toDate, transactionType, categoryId);
}

final class TransactionFilter {
  const TransactionFilter({
    this.keyword = '',
    this.fromDate,
    this.toDate,
    this.transactionType,
    this.categoryId,
  });
  final String keyword;
  final CalendarDate? fromDate;
  final CalendarDate? toDate;
  final TransactionType? transactionType;
  final String? categoryId;
}
