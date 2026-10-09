import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_validation.dart';

/// Goal fields and an atomic summary; history lives in a separate ledger.
final class SavingsGoalCodec {
  const SavingsGoalCodec();

  Map<String, dynamic> editableFields(SavingsGoalDraft draft) => {
    'name': draft.name,
    'targetAmount': draft.targetAmount,
    'deadline': _encodeDeadline(draft.deadline),
  };

  Map<String, dynamic> newDocument(String ownerId, SavingsGoalDraft draft) => {
    ...editableFields(draft),
    'ownerId': ownerId,
    'savedAmount': 0,
  };

  Map<String, int>? _encodeDeadline(CalendarDate? date) {
    if (date == null) return null;
    return {'year': date.year, 'month': date.month, 'day': date.day};
  }

  DomainResult<CalendarDate?> _decodeDeadline(Object? raw) {
    if (raw == null) return const Success(null);
    if (raw is! Map) return const Failure(DomainErrorCode.invalidData);
    final year = raw['year'];
    final month = raw['month'];
    final day = raw['day'];
    if (year is! int) return const Failure(DomainErrorCode.invalidData);
    if (month is! int) return const Failure(DomainErrorCode.invalidData);
    if (day is! int) return const Failure(DomainErrorCode.invalidData);
    final date = CalendarDate.create(year, month, day);
    if (date is Failure<CalendarDate>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    return date;
  }

  DomainResult<SavingsGoal> decode(String id, Map<String, dynamic>? data) {
    if (data == null) return const Failure(DomainErrorCode.notFound);
    final ownerId = data['ownerId'];
    final name = data['name'];
    final target = data['targetAmount'];
    final saved = data['savedAmount'];
    if (ownerId is! String) return const Failure(DomainErrorCode.invalidData);
    if (name is! String) return const Failure(DomainErrorCode.invalidData);
    if (target is! int) return const Failure(DomainErrorCode.invalidData);
    if (saved is! int) return const Failure(DomainErrorCode.invalidData);
    if (data.containsKey('contributions') && data['contributions'] is! Map) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (validateGoalName(name) is Failure<String>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (validateSavingsTarget(target) is Failure<int>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final deadline = _decodeDeadline(data['deadline']);
    if (deadline is Failure<CalendarDate?>) return Failure(deadline.code);
    return Success(
      SavingsGoal(
        id: id,
        ownerId: ownerId,
        name: name,
        targetAmount: target,
        savedAmount: saved,
        deadline: (deadline as Success<CalendarDate?>).value,
      ),
    );
  }
}
