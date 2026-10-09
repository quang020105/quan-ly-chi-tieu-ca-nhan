import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/recurring_schedule.dart';
import 'recurring_providers.dart';

final recurringMutationControllerProvider =
    NotifierProvider.autoDispose<RecurringMutationController, OperationState>(
      RecurringMutationController.new,
    );

final class RecurringMutationController extends OperationController {
  Future<DomainResult<void>> save(
    String id,
    RecurringInput input, {
    bool isUpdate = false,
  }) => run(
    () => ref.read(saveRecurringUseCaseProvider)(id, input, isUpdate: isUpdate),
  );
  Future<DomainResult<void>> status(String id, RecurringStatus value) =>
      run(() => ref.read(changeRecurringStatusUseCaseProvider)(id, value));
  Future<DomainResult<void>> delete(String id) =>
      run(() => ref.read(deleteRecurringUseCaseProvider)(id));
}

final recurringProcessingControllerProvider =
    NotifierProvider<RecurringProcessingController, OperationState>(
      RecurringProcessingController.new,
    );

final class RecurringProcessingController extends Notifier<OperationState> {
  Future<DomainResult<RecurringProcessingReport>>? _pending;
  String? _pendingUid;
  int _version = 0;
  @override
  OperationState build() {
    ref.listen(authStateProvider.select((value) => value.asData?.value?.id), (
      _,
      _,
    ) {
      _version++;
      _pending = null;
      _pendingUid = null;
      state = const OperationState();
    });
    return const OperationState();
  }

  Future<DomainResult<RecurringProcessingReport>> run() {
    final uid = ref.read(authRepositoryProvider).currentUser?.id;
    if (uid == null) {
      return Future.value(const Failure(DomainErrorCode.unauthenticated));
    }
    if (_pendingUid == uid) {
      if (_pending != null) return _pending!;
    }
    final version = ++_version;
    _pendingUid = uid;
    state = const OperationState(isRunning: true);
    final future = _execute(uid, version);
    _pending = future;
    return future;
  }

  Future<DomainResult<RecurringProcessingReport>> _execute(
    String uid,
    int version,
  ) async {
    DomainResult<RecurringProcessingReport> result;
    try {
      result = await ref.read(recurringRunProvider)();
    } catch (_) {
      result = const Failure(DomainErrorCode.unknown);
    }
    if (!ref.mounted) return result;
    if (_version != version) return result;
    if (ref.read(authRepositoryProvider).currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    DomainErrorCode? error;
    if (result is Failure<RecurringProcessingReport>) {
      error = result.code;
    } else {
      final report = (result as Success<RecurringProcessingReport>).value;
      if (report.issues.isNotEmpty) error = report.issues.first.code;
    }
    state = OperationState(error: error);
    _pending = null;
    _pendingUid = null;
    // Refresh even after an ambiguous network acknowledgement: the atomic
    // commit may have reached the server, but the run must still show its error.
    ref.read(financialDataRevisionProvider.notifier).changed();
    return result;
  }
}
