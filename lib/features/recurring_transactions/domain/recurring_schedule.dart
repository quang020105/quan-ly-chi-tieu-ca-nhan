import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../transactions/domain/financial_transaction.dart';

enum RecurringFrequency { day, week, month }

enum RecurringStatus { active, paused }

enum OccurrenceOutcome { created, paused, notDue, alreadyProcessed, expired }

final class RecurringInput {
  const RecurringInput({
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.nextDueDate,
    required this.frequency,
    this.endDate,
    this.note,
  });
  final String? type;
  final Object? amount;
  final String? categoryId;
  final String? nextDueDate;
  final String? frequency;
  final String? endDate;
  final String? note;
}

final class RecurringDraft {
  const RecurringDraft({
    required this.transaction,
    required this.frequency,
    this.endDate,
  });

  /// transactionDate is the schedule's next occurrence, and may be in the future.
  final TransactionDraft transaction;
  final RecurringFrequency frequency;
  final CalendarDate? endDate;
  CalendarDate get nextDueDate => transaction.transactionDate;
}

final class RecurringSchedule {
  const RecurringSchedule({
    required this.id,
    required this.ownerId,
    required this.draft,
    this.status = RecurringStatus.active,
    this.revision = 0,
    this.lastOccurrenceKey,
  });
  final String id;
  final String ownerId;
  final RecurringDraft draft;
  final RecurringStatus status;
  final int revision;
  final String? lastOccurrenceKey;
  CalendarDate get nextDueDate => draft.nextDueDate;
}

final class RecurringProcessingIssue {
  const RecurringProcessingIssue(this.scheduleId, this.code);
  final String scheduleId;
  final DomainErrorCode code;
}

final class RecurringProcessingReport {
  const RecurringProcessingReport({
    required this.createdCount,
    required this.issues,
  });
  final int createdCount;
  final List<RecurringProcessingIssue> issues;
}

String occurrenceKey(String scheduleId, CalendarDate dueDate) =>
    'recurring_${scheduleId}_${dueDate.year * 10000 + dueDate.month * 100 + dueDate.day}';
