import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/utils/request_id.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal_use_cases.dart';
import '../support/business_integration_fixture.dart';

void main() {
  for (final value in ['', '/', 'a/b', '.', '..']) {
    test('request ID $value is rejected before any storage write', () async {
      final f = BusinessIntegrationFixture();
      addTearDown(f.close);
      expect(
        (validateDocumentRequestId(value) as Failure).code,
        DomainErrorCode.invalidRequestId,
      );
      expect(
        await CreateCategoryUseCase(f.categories, f.auth)(
          'Tên',
          'expense',
          requestId: value,
        ),
        isA<Failure<void>>(),
      );
      expect(
        await CreateSavingsGoalUseCase(f.goals, f.auth)(
          name: 'Tên',
          targetAmount: 1,
          requestId: value,
        ),
        isA<Failure<void>>(),
      );
      expect(
        await f.contribute(goalId: 'goal', amount: 1, requestId: value),
        isA<Failure<void>>(),
      );
      expect(f.categories.calls, 0);
      expect(f.goals.writes, 0);
      expect(f.contributions.writes, 0);
    });
  }
  test('valid IDs pass unchanged without arbitrary length restriction', () {
    for (final value in ['uuid', 'recurring_123_20261008', 'id-1']) {
      expect(
        (validateDocumentRequestId(value) as Success<String>).value,
        value,
      );
    }
  });
}
