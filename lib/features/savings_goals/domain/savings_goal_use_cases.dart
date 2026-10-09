import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/request_id.dart';
import '../../../core/time/calendar_date.dart';
import 'savings_goal.dart';
import 'savings_goal_repository.dart';
import 'savings_validation.dart';

final class CreateSavingsGoalUseCase {
  const CreateSavingsGoalUseCase(this.repository, this.session);
  final SavingsGoalRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call({
    required String name,
    required Object? targetAmount,
    String? deadline,
    String? requestId,
  }) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (requestId != null) {
      final key = validateDocumentRequestId(requestId);
      if (key is Failure<String>) return Failure(key.code);
    }
    final checkedName = validateGoalName(name);
    if (checkedName is Failure<String>) {
      return Failure(checkedName.code);
    }
    final checkedAmount = validateSavingsTarget(targetAmount);
    if (checkedAmount is Failure<int>) {
      return Failure(checkedAmount.code);
    }
    final checkedDeadline = validateGoalDeadline(deadline);
    if (checkedDeadline is Failure<CalendarDate?>) {
      return Failure(checkedDeadline.code);
    }
    return repository.create(
      SavingsGoalDraft(
        name: (checkedName as Success<String>).value,
        targetAmount: (checkedAmount as Success<int>).value,
        deadline: (checkedDeadline as Success<CalendarDate?>).value,
      ),
      requestId: requestId,
    );
  }
}

final class UpdateSavingsGoalUseCase {
  const UpdateSavingsGoalUseCase(this.repository, this.session);
  final SavingsGoalRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call({
    required String id,
    required String name,
    required Object? targetAmount,
    String? deadline,
  }) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final checkedName = validateGoalName(name);
    if (checkedName is Failure<String>) {
      return Failure(checkedName.code);
    }
    final checkedAmount = validateSavingsTarget(targetAmount);
    if (checkedAmount is Failure<int>) {
      return Failure(checkedAmount.code);
    }
    final checkedDeadline = validateGoalDeadline(deadline);
    if (checkedDeadline is Failure<CalendarDate?>) {
      return Failure(checkedDeadline.code);
    }
    return repository.update(
      id,
      SavingsGoalDraft(
        name: (checkedName as Success<String>).value,
        targetAmount: (checkedAmount as Success<int>).value,
        deadline: (checkedDeadline as Success<CalendarDate?>).value,
      ),
    );
  }
}

final class DeleteSavingsGoalUseCase {
  const DeleteSavingsGoalUseCase(this.repository, this.session);
  final SavingsGoalRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call(String id) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.delete(id);
  }
}

final class GetSavingsGoalsUseCase {
  const GetSavingsGoalsUseCase(this.repository, this.session);
  final SavingsGoalRepository repository;
  final AuthSession session;

  Stream<DomainResult<List<SavingsGoal>>> call() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.watchAll().map((result) {
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      if (result is Success<List<SavingsGoal>>) {
        for (final goal in result.value) {
          final ownership = validateGoalOwnership(
            currentUserId: uid,
            ownerId: goal.ownerId,
          );
          if (ownership is Failure<void>) {
            return Failure(ownership.code);
          }
        }
      }
      return result;
    });
  }
}

final class GetSavingsGoalUseCase {
  const GetSavingsGoalUseCase(this.repository, this.session);
  final SavingsGoalRepository repository;
  final AuthSession session;

  Stream<DomainResult<SavingsGoal>> call(String id) {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.watchGoal(id).map((result) {
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      if (result is Success<SavingsGoal>) {
        final ownership = validateGoalOwnership(
          currentUserId: uid,
          ownerId: result.value.ownerId,
        );
        if (ownership is Failure<void>) {
          return Failure(ownership.code);
        }
      }
      return result;
    });
  }
}
