import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../../core/time/clock.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import 'recurring_date_calculator.dart';
import 'recurring_occurrence_validator.dart';
import 'recurring_repository.dart';
import 'recurring_schedule.dart';

final class RecurringTransactionProcessor {
  const RecurringTransactionProcessor(
    this.schedules,
    this.occurrences,
    this.categories,
    this.session,
    this.clock, {
    this.validator = const RecurringOccurrenceValidator(),
    this.dates = const RecurringDateCalculator(),
  });
  final RecurringScheduleRepository schedules;
  final RecurringOccurrenceRepository occurrences;
  final CategoryRepository categories;
  final AuthSession session;
  final Clock clock;
  final RecurringOccurrenceValidator validator;
  final RecurringDateCalculator dates;

  Future<DomainResult<OccurrenceOutcome>> processOccurrence(
    RecurringSchedule schedule,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (schedule.ownerId != uid) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    if (!validator.active(schedule.status)) {
      return const Success(OccurrenceOutcome.paused);
    }
    if (!validator.due(clock.today(), schedule.nextDueDate)) {
      return const Success(OccurrenceOutcome.notDue);
    }
    final processed = await occurrences.isProcessed(
      schedule.id,
      schedule.nextDueDate,
    );
    if (processed is Failure<bool>) {
      return Failure(processed.code);
    }
    if (validator.processed((processed as Success<bool>).value)) {
      return const Success(OccurrenceOutcome.alreadyProcessed);
    }
    if (!validator.within(schedule.nextDueDate, schedule.draft.endDate)) {
      return const Success(OccurrenceOutcome.expired);
    }
    final result = await categories.get(schedule.draft.transaction.categoryId);
    final checked = validateRecurringCategoryLookup(
      result: result,
      expectedCategoryId: schedule.draft.transaction.categoryId,
      ownerId: uid,
      type: schedule.draft.transaction.type,
      validator: validator,
    );
    if (checked is Failure<Category>) {
      return Failure(checked.code);
    }
    final next = dates.next(schedule.nextDueDate, schedule.draft.frequency);
    if (next is Failure<CalendarDate>) {
      return Failure(next.code);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final transaction = buildRecurringOccurrenceTransaction(
      schedule,
      (checked as Success<Category>).value,
    );
    return occurrences.commitOccurrence(
      schedule,
      transaction,
      (next as Success<CalendarDate>).value,
    );
  }

  /// Catch up in due-date order, one atomic occurrence at a time. A failing
  /// schedule stops for this run; independent schedules can still be processed.
  Future<DomainResult<RecurringProcessingReport>> processDue() async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final result = await schedules.getAll();
    if (result is Failure<List<RecurringSchedule>>) return Failure(result.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final items = (result as Success<List<RecurringSchedule>>).value;
    for (final item in items) {
      if (item.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    }
    var created = 0;
    final issues = <RecurringProcessingIssue>[];
    for (final initial in items) {
      var current = initial;
      while (true) {
        final outcome = await processOccurrence(current);
        if (outcome is Failure<OccurrenceOutcome>) {
          issues.add(RecurringProcessingIssue(current.id, outcome.code));
          break;
        }
        final value = (outcome as Success<OccurrenceOutcome>).value;
        if (value == OccurrenceOutcome.created) {
          created++;
        } else if (value != OccurrenceOutcome.alreadyProcessed) {
          break;
        }
        if (session.currentUser?.id != uid) {
          return const Failure(DomainErrorCode.unauthenticated);
        }
        final fresh = await schedules.get(current.id);
        if (fresh is Failure<RecurringSchedule>) {
          issues.add(RecurringProcessingIssue(current.id, fresh.code));
          break;
        }
        final next = (fresh as Success<RecurringSchedule>).value;
        if (next.ownerId != uid) {
          return const Failure(DomainErrorCode.permissionDenied);
        }
        if (next.nextDueDate == current.nextDueDate) {
          break;
        }
        current = next;
      }
    }
    return Success(
      RecurringProcessingReport(
        createdCount: created,
        issues: List.unmodifiable(issues),
      ),
    );
  }
}

/// Maps a schedule occurrence to financial input; no save or date advancement.
TransactionDraft buildRecurringOccurrenceTransaction(
  RecurringSchedule schedule,
  Category category,
) {
  final template = schedule.draft.transaction;
  return TransactionDraft(
    type: template.type,
    amount: template.amount,
    categoryId: template.categoryId,
    categoryName: category.name,
    transactionDate: schedule.nextDueDate,
    note: template.note,
  );
}
