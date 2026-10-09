import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';
import '../domain/budget.dart';
import 'budget_providers.dart';

final budgetMutationControllerProvider =
    NotifierProvider.autoDispose<BudgetMutationController, OperationState>(
      BudgetMutationController.new,
    );

final class BudgetMutationController extends OperationController {
  Future<DomainResult<void>> save(
    String id,
    BudgetInput input, {
    bool isUpdate = false,
  }) => run(
    () => ref.read(saveBudgetUseCaseProvider)(id, input, isUpdate: isUpdate),
  );
  Future<DomainResult<void>> delete(String id) =>
      run(() => ref.read(deleteBudgetUseCaseProvider)(id));
}
