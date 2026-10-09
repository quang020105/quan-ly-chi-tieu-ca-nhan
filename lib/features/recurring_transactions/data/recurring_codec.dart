import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../transactions/data/transaction_codec.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/recurring_schedule.dart';
import '../domain/recurring_use_cases.dart';

Map<String, dynamic> recurringDateMap(CalendarDate date) => {
  'year': date.year,
  'month': date.month,
  'day': date.day,
};
int recurringDateKey(CalendarDate date) =>
    date.year * 10000 + date.month * 100 + date.day;
DomainResult<CalendarDate> decodeRecurringDate(Object? raw) {
  if (raw is! Map) return const Failure(DomainErrorCode.invalidData);
  final year = raw['year'], month = raw['month'], day = raw['day'];
  if (year is! int) return const Failure(DomainErrorCode.invalidData);
  if (month is! int) return const Failure(DomainErrorCode.invalidData);
  if (day is! int) return const Failure(DomainErrorCode.invalidData);
  return CalendarDate.create(year, month, day);
}

final class RecurringCodec {
  const RecurringCodec();
  Map<String, dynamic> draft(RecurringDraft value) => {
    'type': value.transaction.type.name,
    'amount': value.transaction.amount,
    'categoryId': value.transaction.categoryId,
    'categoryName': value.transaction.categoryName,
    'note': value.transaction.note,
    'frequency': value.frequency.name,
    'nextDueDate': recurringDateMap(value.nextDueDate),
    'nextDueKey': recurringDateKey(value.nextDueDate),
    'endDate': value.endDate == null ? null : recurringDateMap(value.endDate!),
  };
  Map<String, dynamic> document(String uid, RecurringDraft value) => {
    ...draft(value),
    'ownerId': uid,
    'status': 'active',
    'revision': 0,
    'lastOccurrenceKey': null,
  };
  DomainResult<RecurringSchedule> decode(
    String id,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return const Failure(DomainErrorCode.notFound);
    final uid = data['ownerId'],
        revision = data['revision'],
        status = data['status'];
    if (uid is! String) return const Failure(DomainErrorCode.invalidData);
    if (revision is! int) return const Failure(DomainErrorCode.invalidData);
    if (revision < 0) return const Failure(DomainErrorCode.invalidData);
    RecurringStatus parsedStatus;
    if (status == 'active') {
      parsedStatus = RecurringStatus.active;
    } else if (status == 'paused') {
      parsedStatus = RecurringStatus.paused;
    } else {
      return const Failure(DomainErrorCode.invalidData);
    }
    final frequency = data['frequency'];
    if (frequency is! String) return const Failure(DomainErrorCode.invalidData);
    final parsedFrequency = validateRecurringFrequency(frequency);
    if (parsedFrequency is Failure<RecurringFrequency>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final date = decodeRecurringDate(data['nextDueDate']);
    if (date is Failure<CalendarDate>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final next = (date as Success<CalendarDate>).value;
    if (data['nextDueKey'] != recurringDateKey(next)) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final template = const TransactionCodec().decodeDraft({
      ...data,
      'transactionDate': recurringDateMap(next),
      'dateKey': recurringDateKey(next),
    });
    if (template is Failure<TransactionDraft>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    CalendarDate? end;
    if (data['endDate'] != null) {
      final checked = decodeRecurringDate(data['endDate']);
      if (checked is Failure<CalendarDate>) {
        return const Failure(DomainErrorCode.invalidData);
      }
      end = (checked as Success<CalendarDate>).value;
    }
    final last = data['lastOccurrenceKey'];
    if (last != null) {
      if (last is! String) return const Failure(DomainErrorCode.invalidData);
    }
    return Success(
      RecurringSchedule(
        id: id,
        ownerId: uid,
        status: parsedStatus,
        revision: revision,
        lastOccurrenceKey: last as String?,
        draft: RecurringDraft(
          transaction: (template as Success<TransactionDraft>).value,
          frequency: (parsedFrequency as Success<RecurringFrequency>).value,
          endDate: end,
        ),
      ),
    );
  }
}
