import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_calculator.dart';
import '../../support/white_box_cases.dart';

void main() {
  for (final data in budgetStatusCases) {
    test('calculateBudgetStatus_${data.name}', () {
      final result = calculateBudgetStatus(1000000, data.spent);
      expect(result.name, data.status);
    });
  }
  for (final data in monthComparisonCases) {
    test('calculateMonthComparison_${data.name}', () {
      final result = calculateMonthComparison(
        currentExpense: data.current,
        previousExpense: data.previous,
      );
      expect(result.currentExpense, data.current);
      expect(result.previousExpense, data.previous);
      expect(result.difference, data.difference);
      expect(result.state, data.state);
      expect(result.percentageChange, data.percentage);
    });
  }
}
