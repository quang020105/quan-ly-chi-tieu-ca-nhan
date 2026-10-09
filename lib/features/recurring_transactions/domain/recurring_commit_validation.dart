import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import 'recurring_occurrence_validator.dart';
import 'recurring_schedule.dart';
import '../../transactions/domain/transaction_request_validation.dart';

bool sameRecurringDraft(RecurringDraft left, RecurringDraft right) {
  if (left.frequency != right.frequency) return false;
  if (left.endDate != right.endDate) return false;
  return sameTransactionRequest(left.transaction, right.transaction);
}

/// Rechecked on the fresh schedule inside the database transaction, so an edit,
/// pause or delete racing with the processor cannot commit a stale occurrence.
DomainResult<void> validateOccurrenceCommit(
  RecurringSchedule current,
  RecurringSchedule expected,
  CalendarDate today,
) {
  if (current.id != expected.id) {
    return const Failure(DomainErrorCode.invalidData);
  }
  if (current.ownerId != expected.ownerId) {
    return const Failure(DomainErrorCode.permissionDenied);
  }
  if (current.revision != expected.revision) {
    return const Failure(DomainErrorCode.recurringScheduleChanged);
  }
  if (current.nextDueDate != expected.nextDueDate) {
    return const Failure(DomainErrorCode.recurringScheduleChanged);
  }
  if (!isScheduleActive(current.status)) {
    return const Failure(DomainErrorCode.recurringScheduleChanged);
  }
  if (!isDue(today, current.nextDueDate)) {
    return const Failure(DomainErrorCode.recurringScheduleChanged);
  }
  if (!isWithinSchedule(current.nextDueDate, current.draft.endDate)) {
    return const Failure(DomainErrorCode.recurringScheduleChanged);
  }
  return const Success(null);
}
