import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';
import '../domain/financial_transaction.dart';
import 'transaction_providers.dart';

abstract class TransactionMutationController extends OperationController {
  Future<DomainResult<void>> mutate(
    Future<DomainResult<void>> Function() action,
  ) => run(() async {
    final result = await action();
    if (ref.mounted && result is Success<void>) {
      ref.read(financialDataRevisionProvider.notifier).changed();
    }
    return result;
  });
}

final transactionEditorControllerProvider = NotifierProvider.autoDispose
    .family<TransactionEditorController, OperationState, String>(
      TransactionEditorController.new,
    );

final class TransactionEditorController extends TransactionMutationController {
  TransactionEditorController(this.requestId);
  final String requestId;
  Future<DomainResult<void>> create(TransactionInput input) => mutate(
    () => ref.read(createTransactionUseCaseProvider)(requestId, input),
  );
  Future<DomainResult<void>> update(String id, TransactionInput input) =>
      mutate(() => ref.read(updateTransactionUseCaseProvider)(id, input));
}

final transactionDeleteControllerProvider =
    NotifierProvider.autoDispose<TransactionDeleteController, OperationState>(
      TransactionDeleteController.new,
    );

final class TransactionDeleteController extends TransactionMutationController {
  Future<DomainResult<void>> delete(String id) =>
      mutate(() => ref.read(deleteTransactionUseCaseProvider)(id));
}
