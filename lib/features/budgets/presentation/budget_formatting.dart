import 'package:intl/intl.dart';
import '../domain/budget.dart';

String formatBudgetVnd(int value) => NumberFormat.currency(
  locale: 'vi_VN',
  symbol: '₫',
  decimalDigits: 0,
).format(value);
String formatBudgetPercentage(double value) =>
    '${NumberFormat('0.####', 'vi_VN').format(value)}%';
String budgetStatusLabel(BudgetStatus status) {
  switch (status) {
    case BudgetStatus.normal:
      return 'Bình thường';
    case BudgetStatus.nearLimit:
      return 'Gần hạn mức';
    case BudgetStatus.exhausted:
      return 'Đã dùng hết';
    case BudgetStatus.exceeded:
      return 'Vượt hạn mức';
  }
}

String? budgetWarning(BudgetStatus status) {
  switch (status) {
    case BudgetStatus.normal:
      return null;
    case BudgetStatus.nearLimit:
      return 'Ngân sách đã sử dụng từ 80% đến dưới 100%.';
    case BudgetStatus.exhausted:
      return 'Ngân sách đã sử dụng 100%.';
    case BudgetStatus.exceeded:
      return 'Chi tiêu đã vượt ngân sách.';
  }
}
