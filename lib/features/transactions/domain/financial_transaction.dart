import '../../../core/time/calendar_date.dart';

enum TransactionType { income, expense }

final class TransactionInput {
  const TransactionInput({
    this.type,
    this.amount,
    this.categoryId,
    this.transactionDate,
    this.note,
  });
  final String? type;
  final Object? amount;
  final String? categoryId;
  final String? transactionDate;
  final String? note;
}

final class TransactionDraft {
  const TransactionDraft({
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.transactionDate,
    required this.note,
    this.categoryName = '',
  });
  final TransactionType type;
  final int amount;
  final String categoryId;
  final String categoryName;
  final CalendarDate transactionDate;
  final String note;
}

final class FinancialTransaction {
  const FinancialTransaction({
    required this.id,
    required this.ownerId,
    required this.requestId,
    required this.draft,
  });
  final String id;
  final String ownerId;
  final String requestId;
  final TransactionDraft draft;
}
