import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../errors/domain_result.dart';

final class OperationState {
  const OperationState({this.isRunning = false, this.error});
  final bool isRunning;
  final DomainErrorCode? error;
}

abstract class OperationController extends Notifier<OperationState> {
  int _sessionVersion = 0;
  @override
  OperationState build() {
    ref.listen(authStateProvider.select((value) => value.asData?.value?.id), (
      _,
      _,
    ) {
      _sessionVersion++;
      state = const OperationState();
    });
    return const OperationState();
  }

  void clearError() {
    if (!state.isRunning) state = const OperationState();
  }

  Future<DomainResult<void>> run(
    Future<DomainResult<void>> Function() action,
  ) async {
    if (state.isRunning) {
      return const Failure(DomainErrorCode.operationInProgress);
    }
    final sessionVersion = _sessionVersion;
    state = const OperationState(isRunning: true);
    DomainResult<void> result;
    try {
      result = await action();
    } catch (_) {
      result = const Failure(DomainErrorCode.unknown);
    }
    if (ref.mounted && sessionVersion == _sessionVersion) {
      if (result is Failure<void>) {
        state = OperationState(error: result.code);
      } else {
        state = const OperationState();
      }
    }
    return result;
  }
}
