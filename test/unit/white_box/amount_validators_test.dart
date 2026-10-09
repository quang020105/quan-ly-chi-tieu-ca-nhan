import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/contribution_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_validation.dart';
import '../../support/white_box_cases.dart';

typedef AmountValidator = DomainResult<int> Function(Object?);
void main() {
  final validators = <String, AmountValidator>{
    'validateSavingsTarget': validateSavingsTarget,
    'validateContributionAmount': validateContributionAmount,
    'validateTransactionAmount': validateTransactionAmount,
    'validateBudgetLimit': validateBudgetLimit,
  };
  for (final name in amountFunctions) {
    for (final data in amountCases) {
      test('${name}_${data.suffix}', () {
        // Act: invoke the actual pure function, including its real bound helper.
        final result = validators[name]!(data.raw);
        final error = expectedAmountError(name, data.expected);
        if (error != null) {
          expect(result, isA<Failure<int>>());
          expect((result as Failure<int>).code, error);
        } else {
          expect(result, isA<Success<int>>());
          expect((result as Success<int>).value, data.amount);
        }
      });
    }
  }
}
