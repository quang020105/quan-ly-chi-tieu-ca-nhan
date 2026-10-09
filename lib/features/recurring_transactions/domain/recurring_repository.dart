import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../transactions/domain/financial_transaction.dart';
import 'recurring_schedule.dart';

abstract interface class RecurringScheduleRepository {
  Future<DomainResult<void>> create(String id, RecurringDraft draft);
  Future<DomainResult<void>> update(String id, RecurringDraft draft);
  Future<DomainResult<void>> setStatus(String id, RecurringStatus status);
  Future<DomainResult<void>> delete(String id);
  Future<DomainResult<RecurringSchedule>> get(String id);
  Future<DomainResult<List<RecurringSchedule>>> getAll();
  Stream<DomainResult<List<RecurringSchedule>>> watchAll();
}

abstract interface class RecurringOccurrenceRepository {
  Future<DomainResult<bool>> isProcessed(
    String scheduleId,
    CalendarDate dueDate,
  );

  /// Atomically creates the normal financial transaction + immutable receipts
  /// and advances the schedule. Rechecks the captured schedule revision/state.
  Future<DomainResult<OccurrenceOutcome>> commitOccurrence(
    RecurringSchedule expected,
    TransactionDraft transaction,
    CalendarDate nextDueDate,
  );
}
