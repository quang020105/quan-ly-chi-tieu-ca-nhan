import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../../core/utils/money_validation.dart';

typedef GoalValidationResult = DomainResult<String>;
typedef MoneyValidationResult = DomainResult<int>;

GoalValidationResult validateGoalName(String value) {
  final name = value.trim();
  if (name.isEmpty) {
    return const Failure(DomainErrorCode.goalNameRequired);
  } else {
    return Success(name);
  }
}

/// Accepts an integer or a base-10 input string. Never rounds decimal input.
MoneyValidationResult validateSavingsTarget(Object? raw) {
  if (raw == null) {
    return const Failure(DomainErrorCode.amountRequired);
  }
  if (raw is int) {
    return validateVndAmount(raw);
  }
  if (raw is! String) {
    return const Failure(DomainErrorCode.amountNotInteger);
  }
  final value = raw.trim();
  if (value.isEmpty) {
    return const Failure(DomainErrorCode.amountRequired);
  }
  final amount = int.tryParse(value, radix: 10);
  if (amount == null) {
    return const Failure(DomainErrorCode.amountNotInteger);
  }
  return validateVndAmount(amount);
}

/// Calendar validity only: no deadline policy or comparison to today.
DomainResult<CalendarDate?> validateGoalDeadline(String? raw) {
  if (raw == null) {
    return const Success(null);
  }
  final value = raw.trim();
  if (value.isEmpty) {
    return const Success(null);
  }
  final parts = RegExp(r'^([+-]?\d+)-(\d{1,2})-(\d{1,2})$').firstMatch(value);
  if (parts == null) {
    return const Failure(DomainErrorCode.invalidDate);
  }
  final year = int.tryParse(parts.group(1)!);
  if (year == null) {
    return const Failure(DomainErrorCode.invalidDate);
  }
  // Regex guarantees one/two decimal digits, so parsing cannot overflow.
  final month = int.parse(parts.group(2)!);
  final day = int.parse(parts.group(3)!);
  return CalendarDate.create(year, month, day);
}

DomainResult<void> validateGoalOwnership({
  required String currentUserId,
  required String ownerId,
}) {
  if (ownerId != currentUserId) {
    return const Failure(DomainErrorCode.permissionDenied);
  } else {
    return const Success(null);
  }
}
