import '../../../core/errors/domain_result.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_filter_predicates.dart';
import '../../transactions/domain/transaction_validation.dart';
import 'report_models.dart';

List<FinancialTransaction> filterReportTransactions(
  Iterable<FinancialTransaction> transactions,
  String ownerId,
  ReportFilter filter,
) {
  final selected = <FinancialTransaction>[], seen = <String>{};
  for (final item in transactions) {
    if (item.ownerId != ownerId) continue;
    if (!matchesDate(
      item.draft.transactionDate,
      filter.fromDate,
      filter.toDate,
    )) {
      continue;
    }
    if (!matchesType(item.draft.type, filter.transactionType)) continue;
    if (!matchesCategory(item.draft.categoryId, filter.categoryId)) continue;
    if (validateTransactionAmount(item.draft.amount) is Failure<int>) continue;
    if (seen.contains(item.id)) continue;
    seen.add(item.id);
    selected.add(item);
  }
  selected.sort((left, right) {
    final date = left.draft.transactionDate.compareTo(
      right.draft.transactionDate,
    );
    if (date != 0) return date;
    return left.id.compareTo(right.id);
  });
  return List.unmodifiable(selected);
}

ReportSummary buildReportSummary(Iterable<ReportRow> rows) {
  var income = 0, expense = 0;
  for (final row in rows) {
    if (row.type == TransactionType.income) {
      income += row.amount;
    } else {
      expense += row.amount;
    }
  }
  return ReportSummary(
    totalIncome: income,
    totalExpense: expense,
    difference: income - expense,
  );
}

final class ReportDataBuilder {
  const ReportDataBuilder();
  ReportData build(
    Iterable<FinancialTransaction> transactions,
    String ownerId,
    ReportFilter filter,
  ) {
    final rows = filterReportTransactions(transactions, ownerId, filter)
        .map(
          (item) => ReportRow(
            date: item.draft.transactionDate,
            type: item.draft.type,
            categoryName: item.draft.categoryName,
            amount: item.draft.amount,
            note: item.draft.note,
          ),
        )
        .toList();
    return ReportData(
      fromDate: filter.fromDate,
      toDate: filter.toDate,
      rows: List.unmodifiable(rows),
      summary: buildReportSummary(rows),
    );
  }
}
