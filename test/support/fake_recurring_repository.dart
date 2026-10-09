import 'dart:async';
import 'package:quan_ly_chi_tieu_ca_nhan/core/auth/auth_session.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_commit_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_date_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_occurrence_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'fake_transaction_repository.dart';

class FakeRecurringRepository
    implements RecurringScheduleRepository, RecurringOccurrenceRepository {
  FakeRecurringRepository(
    this.session,
    this.categories,
    this.clock,
    this.financial,
  );
  final AuthSession session;
  final CategoryRepository categories;
  final Clock clock;
  final FakeTransactionRepository financial;
  final records = <String, RecurringSchedule>{};
  final processed = <String>{};
  final changes = StreamController<void>.broadcast();
  DomainErrorCode? failure;
  DomainErrorCode? commitFailure;
  bool lostAckOnce = false;
  void Function()? beforeCommit;
  int commits = 0, occurrenceReads = 0;
  Future<void> _queue = Future.value();
  void seed(RecurringSchedule value) {
    records['${value.ownerId}/${value.id}'] = value;
  }

  RecurringSchedule _copy(
    RecurringSchedule current, {
    RecurringDraft? draft,
    RecurringStatus? status,
    String? key,
  }) => RecurringSchedule(
    id: current.id,
    ownerId: current.ownerId,
    draft: draft ?? current.draft,
    status: status ?? current.status,
    revision: current.revision + 1,
    lastOccurrenceKey: key ?? current.lastOccurrenceKey,
  );
  @override
  Future<DomainResult<RecurringSchedule>> get(String id) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    final value = records['$uid/$id'];
    if (value == null) return const Failure(DomainErrorCode.notFound);
    if (value.ownerId != uid) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    return Success(value);
  }

  @override
  Future<DomainResult<void>> create(String id, RecurringDraft draft) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    if (records.containsKey('$uid/$id')) {
      return const Failure(DomainErrorCode.idempotencyConflict);
    }
    seed(RecurringSchedule(id: id, ownerId: uid, draft: draft));
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> update(String id, RecurringDraft draft) async {
    final result = await get(id);
    if (result is Failure<RecurringSchedule>) return Failure(result.code);
    seed(_copy((result as Success<RecurringSchedule>).value, draft: draft));
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> setStatus(
    String id,
    RecurringStatus status,
  ) async {
    final result = await get(id);
    if (result is Failure<RecurringSchedule>) return Failure(result.code);
    seed(_copy((result as Success<RecurringSchedule>).value, status: status));
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> delete(String id) async {
    final result = await get(id);
    if (result is Failure<RecurringSchedule>) return Failure(result.code);
    final value = (result as Success<RecurringSchedule>).value;
    records.remove('${value.ownerId}/$id');
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<List<RecurringSchedule>>> getAll() async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    return Success(
      records.values.where((item) => item.ownerId == uid).toList(),
    );
  }

  @override
  Stream<DomainResult<List<RecurringSchedule>>> watchAll() async* {
    yield await getAll();
    yield* changes.stream.asyncMap((_) => getAll());
  }

  @override
  Future<DomainResult<bool>> isProcessed(
    String scheduleId,
    CalendarDate dueDate,
  ) async {
    occurrenceReads++;
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    return Success(
      processed.contains('$uid/${occurrenceKey(scheduleId, dueDate)}'),
    );
  }

  @override
  Future<DomainResult<OccurrenceOutcome>> commitOccurrence(
    RecurringSchedule expected,
    TransactionDraft transaction,
    CalendarDate nextDueDate,
  ) async {
    final before = _queue, done = Completer<void>();
    _queue = done.future;
    await before;
    try {
      beforeCommit?.call();
      final uid = session.currentUser?.id;
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      if (expected.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
      final key = occurrenceKey(expected.id, expected.nextDueDate);
      if (processed.contains('$uid/$key')) {
        return const Success(OccurrenceOutcome.alreadyProcessed);
      }
      final existing = await get(expected.id);
      if (existing is Failure<RecurringSchedule>) return Failure(existing.code);
      final current = (existing as Success<RecurringSchedule>).value;
      final checked = validateOccurrenceCommit(
        current,
        expected,
        clock.today(),
      );
      if (checked is Failure<void>) return Failure(checked.code);
      final calculated = calculateNextDueDate(
        current.nextDueDate,
        current.draft.frequency,
      );
      if (calculated is Failure<CalendarDate>) return Failure(calculated.code);
      if ((calculated as Success<CalendarDate>).value != nextDueDate) {
        return const Failure(DomainErrorCode.invalidData);
      }
      final category = await categories.get(transaction.categoryId);
      if (category is Failure<Category>) return Failure(category.code);
      final verified = validateRecurringCategory(
        (category as Success<Category>).value,
        uid,
        transaction.type,
      );
      if (verified is Failure<Category>) return Failure(verified.code);
      if (commitFailure != null) return Failure(commitFailure!);
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      // All validation succeeds before changing any of the four records.
      financial.seed(uid, key, transaction);
      financial.receipts['$uid/$key'] = financial.codec.receipt(
        uid,
        key,
        transaction,
      );
      processed.add('$uid/$key');
      seed(
        _copy(
          current,
          key: key,
          draft: RecurringDraft(
            frequency: current.draft.frequency,
            endDate: current.draft.endDate,
            transaction: TransactionDraft(
              type: transaction.type,
              amount: transaction.amount,
              categoryId: transaction.categoryId,
              categoryName: transaction.categoryName,
              transactionDate: nextDueDate,
              note: transaction.note,
            ),
          ),
        ),
      );
      commits++;
      changes.add(null);
      financial.notify();
      if (lostAckOnce) {
        lostAckOnce = false;
        return const Failure(DomainErrorCode.networkFailure);
      }
      return const Success(OccurrenceOutcome.created);
    } finally {
      done.complete();
    }
  }
}
