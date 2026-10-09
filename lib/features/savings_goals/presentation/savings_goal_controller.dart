import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';
import 'savings_goal_providers.dart';

final savingsGoalControllerProvider =
    NotifierProvider.autoDispose<SavingsGoalController, OperationState>(
      SavingsGoalController.new,
    );

final class SavingsGoalController extends OperationController {
  Future<DomainResult<void>> create({
    required String name,
    required String targetAmount,
    String? deadline,
    String? requestId,
  }) => run(
    () => ref.read(createSavingsGoalUseCaseProvider)(
      name: name,
      targetAmount: targetAmount,
      deadline: deadline,
      requestId: requestId,
    ),
  );
  Future<DomainResult<void>> update({
    required String id,
    required String name,
    required String targetAmount,
    String? deadline,
  }) => run(
    () => ref.read(updateSavingsGoalUseCaseProvider)(
      id: id,
      name: name,
      targetAmount: targetAmount,
      deadline: deadline,
    ),
  );
  Future<DomainResult<void>> delete(String id) =>
      run(() => ref.read(deleteSavingsGoalUseCaseProvider)(id));
}
