import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';
import 'savings_goal_providers.dart';

final contributionControllerProvider = NotifierProvider.autoDispose
    .family<ContributionController, OperationState, String>(
      ContributionController.new,
    );

final class ContributionController extends OperationController {
  ContributionController(this.goalId);
  final String goalId;

  Future<DomainResult<void>> add(String amount, {String? requestId}) => run(
    () => ref.read(addContributionUseCaseProvider)(
      goalId: goalId,
      amount: amount,
      requestId: requestId,
    ),
  );
}
