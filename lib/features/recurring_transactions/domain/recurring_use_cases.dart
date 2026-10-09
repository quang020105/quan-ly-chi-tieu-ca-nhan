import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../categories/domain/category_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_category_validator.dart';
import '../../transactions/domain/transaction_date_validator.dart';
import '../../transactions/domain/transaction_note_validator.dart';
import '../../transactions/domain/transaction_request_validation.dart';
import '../../transactions/domain/transaction_type_validator.dart';
import '../../transactions/domain/transaction_validation.dart';
import '../../transactions/domain/transaction_use_cases.dart';
import 'recurring_repository.dart';
import 'recurring_schedule.dart';

DomainResult<RecurringFrequency> validateRecurringFrequency(String? value) {
  switch (value) {
    case 'day':
      return const Success(RecurringFrequency.day);
    case 'week':
      return const Success(RecurringFrequency.week);
    case 'month':
      return const Success(RecurringFrequency.month);
    default:
      return const Failure(DomainErrorCode.invalidRecurringFrequency);
  }
}

DomainResult<RecurringDraft> validateRecurringInput(RecurringInput input) {
  final type = validateTransactionType(input.type);
  if (type is Failure<TransactionType>) return Failure(type.code);
  final amount = validateTransactionAmount(input.amount);
  if (amount is Failure<int>) return Failure(amount.code);
  final category = validateTransactionCategorySelection(input.categoryId);
  if (category is Failure<String>) return Failure(category.code);
  final date = parseTransactionDate(input.nextDueDate);
  if (date is Failure<CalendarDate>) return Failure(date.code);
  final note = validateTransactionNote(input.note);
  if (note is Failure<String>) return Failure(note.code);
  final frequency = validateRecurringFrequency(input.frequency);
  if (frequency is Failure<RecurringFrequency>) return Failure(frequency.code);
  CalendarDate? end;
  if (input.endDate != null) {
    if (input.endDate!.trim().isNotEmpty) {
      final parsed = parseTransactionDate(input.endDate);
      if (parsed is Failure<CalendarDate>) return Failure(parsed.code);
      end = (parsed as Success<CalendarDate>).value;
    }
  }
  return Success(
    RecurringDraft(
      transaction: TransactionDraft(
        type: (type as Success<TransactionType>).value,
        amount: (amount as Success<int>).value,
        categoryId: (category as Success<String>).value,
        transactionDate: (date as Success<CalendarDate>).value,
        note: (note as Success<String>).value,
      ),
      frequency: (frequency as Success<RecurringFrequency>).value,
      endDate: end,
    ),
  );
}

final class SaveRecurringScheduleUseCase {
  const SaveRecurringScheduleUseCase(
    this.repository,
    this.categories,
    this.session,
  );
  final RecurringScheduleRepository repository;
  final CategoryRepository categories;
  final AuthSession session;
  Future<DomainResult<void>> call(
    String id,
    RecurringInput input, {
    bool isUpdate = false,
  }) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final key = validateTransactionRequestId(id);
    if (key is Failure<String>) return Failure(key.code);
    final checked = validateRecurringInput(input);
    if (checked is Failure<RecurringDraft>) return Failure(checked.code);
    final draft = (checked as Success<RecurringDraft>).value;
    final resolved = await TransactionCategoryResolver(
      categories,
      const TransactionCategoryValidator(),
    ).resolve(draft.transaction, uid);
    if (resolved is Failure<TransactionDraft>) return Failure(resolved.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final ready = RecurringDraft(
      transaction: (resolved as Success<TransactionDraft>).value,
      frequency: draft.frequency,
      endDate: draft.endDate,
    );
    if (isUpdate) return repository.update(id, ready);
    return repository.create(id, ready);
  }
}

final class ChangeRecurringStatusUseCase {
  const ChangeRecurringStatusUseCase(this.repository, this.session);
  final RecurringScheduleRepository repository;
  final AuthSession session;
  Future<DomainResult<void>> call(String id, RecurringStatus status) {
    if (session.currentUser == null) {
      return Future.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.setStatus(id, status);
  }
}

final class DeleteRecurringScheduleUseCase {
  const DeleteRecurringScheduleUseCase(this.repository, this.session);
  final RecurringScheduleRepository repository;
  final AuthSession session;
  Future<DomainResult<void>> call(String id) {
    if (session.currentUser == null) {
      return Future.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.delete(id);
  }
}
