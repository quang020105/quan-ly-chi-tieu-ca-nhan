import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_date_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_occurrence_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_repository.dart';

CalendarDate date(int day, {int month = 10, int year = 2026}) =>
    (CalendarDate.create(year, month, day) as Success<CalendarDate>).value;
RecurringSchedule schedule({
  RecurringStatus status = RecurringStatus.active,
  CalendarDate? due,
  CalendarDate? end,
  RecurringFrequency frequency = RecurringFrequency.day,
  String owner = 'user-a',
  String category = 'e',
}) => RecurringSchedule(
  id: 's',
  ownerId: owner,
  status: status,
  draft: RecurringDraft(
    frequency: frequency,
    endDate: end,
    transaction: TransactionDraft(
      type: TransactionType.expense,
      amount: 100,
      categoryId: category,
      transactionDate: due ?? date(8),
      note: 'Định kỳ',
    ),
  ),
);
void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository financial;
  late FakeRecurringRepository repository;
  late RecurringTransactionProcessor processor;
  setUp(() {
    auth = FakeAuthRepository(userA);
    categories = FakeCategoryRepository(auth)
      ..records.addAll(const [
        Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
        Category(
          id: 'i',
          ownerId: 'user-a',
          name: 'Lương',
          type: CategoryType.income,
        ),
        Category(
          id: 'foreign',
          ownerId: 'user-b',
          name: 'Other',
          type: CategoryType.expense,
        ),
      ]);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    financial = FakeTransactionRepository(auth, categories, clock);
    repository = FakeRecurringRepository(auth, categories, clock, financial);
    processor = RecurringTransactionProcessor(
      repository,
      repository,
      categories,
      auth,
      clock,
    );
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await financial.changes.close();
    await repository.changes.close();
  });
  Future<DomainResult<OccurrenceOutcome>> process(RecurringSchedule item) {
    repository.seed(item);
    return processor.processOccurrence(item);
  }

  test('PAUSED skips occurrence reads and category reads', () async {
    expect(
      (await process(schedule(status: RecurringStatus.paused)) as Success)
          .value,
      OccurrenceOutcome.paused,
    );
    expect(repository.occurrenceReads, 0);
    expect(categories.calls, 0);
    expect(financial.documents, isEmpty);
  });
  test('ACTIVE not due skips without writes', () async {
    expect(
      (await process(schedule(due: date(9))) as Success).value,
      OccurrenceOutcome.notDue,
    );
    expect(repository.occurrenceReads, 0);
    expect(repository.commits, 0);
  });
  for (final due in [7, 8]) {
    test(
      'due ${due == 8 ? 'today' : 'overdue'} creates at dueDate, not today',
      () async {
        final item = schedule(due: date(due));
        expect(
          (await process(item) as Success).value,
          OccurrenceOutcome.created,
        );
        final saved =
            (await financial.get(occurrenceKey(item.id, item.nextDueDate))
                    as Success<FinancialTransaction>)
                .value;
        expect(saved.draft.transactionDate, date(due));
        expect(saved.ownerId, userA.id);
        expect(repository.records['user-a/s']!.nextDueDate, date(due + 1));
      },
    );
  }
  test(
    'already processed returns before category lookup; replay is a no-op',
    () async {
      final item = schedule();
      await process(item);
      final calls = categories.calls;
      expect(
        (await processor.processOccurrence(item) as Success).value,
        OccurrenceOutcome.alreadyProcessed,
      );
      expect(repository.commits, 1);
      expect(categories.calls, calls);
      expect(financial.documents.length, 1);
    },
  );
  for (final end in [7, 8, 9]) {
    test(
      'due ${end == 7
          ? 'after'
          : end == 8
          ? 'equal'
          : 'before'} endDate',
      () async {
        final result =
            await process(schedule(end: date(end)))
                as Success<OccurrenceOutcome>;
        expect(
          result.value,
          end == 7 ? OccurrenceOutcome.expired : OccurrenceOutcome.created,
        );
        expect(repository.commits, end == 7 ? 0 : 1);
      },
    );
  }
  test('DAY next due crosses year boundary', () {
    expect(
      (calculateNextDueDate(date(31, month: 12), RecurringFrequency.day)
              as Success)
          .value,
      date(1, month: 1, year: 2027),
    );
  });
  test('WEEK next due crosses month boundary', () {
    expect(
      (calculateNextDueDate(date(28), RecurringFrequency.week) as Success)
          .value,
      date(4, month: 11),
    );
  });
  test('MONTH keeps ordinary day and crosses December', () {
    expect(
      (calculateNextDueDate(date(8), RecurringFrequency.month) as Success)
          .value,
      date(8, month: 11),
    );
    expect(
      (calculateNextDueDate(date(8, month: 12), RecurringFrequency.month)
              as Success)
          .value,
      date(8, month: 1, year: 2027),
    );
  });
  test('isolated MONTH policy clamps invalid day and supports leap year', () {
    expect(
      (calculateNextDueDate(date(31, month: 1), RecurringFrequency.month)
              as Success)
          .value,
      date(28, month: 2),
    );
    expect(
      (calculateNextDueDate(
                date(31, month: 1, year: 2028),
                RecurringFrequency.month,
              )
              as Success)
          .value,
      date(29, month: 2, year: 2028),
    );
    expect(
      (calculateNextDueDate(date(31, month: 3), RecurringFrequency.month)
              as Success)
          .value,
      date(30, month: 4),
    );
  });
  for (final entry in {
    'missing': DomainErrorCode.transactionCategoryNotFound,
    'foreign': DomainErrorCode.transactionCategoryNotFound,
    'i': DomainErrorCode.transactionCategoryTypeMismatch,
  }.entries) {
    test('category ${entry.key} prevents every write', () async {
      expect(
        (await process(schedule(category: entry.key)) as Failure).code,
        entry.value,
      );
      expect(repository.processed, isEmpty);
      expect(financial.documents, isEmpty);
      expect(financial.receipts, isEmpty);
      expect(repository.records['user-a/s']!.nextDueDate, date(8));
    });
  }
  test('category returned by unsafe adapter still must be owned', () async {
    categories.unsafeCategory = const Category(
      id: 'e',
      ownerId: 'user-b',
      name: 'Private',
      type: CategoryType.expense,
    );
    expect(
      (await process(schedule()) as Failure).code,
      DomainErrorCode.permissionDenied,
    );
    expect(repository.commits, 0);
  });
  test(
    'save failure leaves transaction, receipt, occurrence and next date unchanged',
    () async {
      repository.commitFailure = DomainErrorCode.networkFailure;
      final item = schedule();
      expect(
        (await process(item) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(repository.processed, isEmpty);
      expect(financial.documents, isEmpty);
      expect(financial.receipts, isEmpty);
      expect(repository.records['user-a/s']!.revision, 0);
      expect(repository.records['user-a/s']!.nextDueDate, date(8));
      repository.commitFailure = null;
      expect(
        (await processor.processOccurrence(item) as Success).value,
        OccurrenceOutcome.created,
      );
    },
  );
  test('concurrent same occurrence creates at most one transaction', () async {
    final item = schedule();
    repository.seed(item);
    final results = await Future.wait([
      processor.processOccurrence(item),
      processor.processOccurrence(item),
    ]);
    expect(
      results
          .where(
            (result) => (result as Success).value == OccurrenceOutcome.created,
          )
          .length,
      1,
    );
    expect(repository.commits, 1);
    expect(financial.documents.length, 1);
    expect(repository.processed.length, 1);
  });
  test('lost network acknowledgement stays idempotent on retry', () async {
    repository.lostAckOnce = true;
    final item = schedule();
    expect(
      (await process(item) as Failure).code,
      DomainErrorCode.networkFailure,
    );
    expect(
      (await processor.processOccurrence(item) as Success).value,
      OccurrenceOutcome.alreadyProcessed,
    );
    expect(repository.commits, 1);
    expect(financial.documents.length, 1);
  });
  test('pause racing with processor prevents stale commit', () async {
    final item = schedule();
    repository.beforeCommit = () => repository.seed(
      RecurringSchedule(
        id: item.id,
        ownerId: item.ownerId,
        draft: item.draft,
        status: RecurringStatus.paused,
        revision: 1,
      ),
    );
    expect(
      (await process(item) as Failure).code,
      DomainErrorCode.recurringScheduleChanged,
    );
    expect(financial.documents, isEmpty);
    expect(repository.processed, isEmpty);
  });
  test('delete racing with processor prevents stale commit', () async {
    repository.beforeCommit = () => repository.records.clear();
    expect(
      (await process(schedule()) as Failure).code,
      DomainErrorCode.notFound,
    );
    expect(repository.commits, 0);
  });
  test('no login and other owner never access occurrences', () async {
    expect(
      (await processor.processOccurrence(schedule(owner: 'user-b')) as Failure)
          .code,
      DomainErrorCode.permissionDenied,
    );
    auth.currentUser = null;
    expect(
      (await processor.processOccurrence(schedule()) as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(
      (await processor.processDue() as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(repository.occurrenceReads, 0);
  });
  test(
    'catch up all overdue dates once; normal financial readers see them',
    () async {
      repository.seed(schedule(due: date(6), end: date(8)));
      final report =
          (await processor.processDue() as Success<RecurringProcessingReport>)
              .value;
      expect(report.createdCount, 3);
      expect(report.issues, isEmpty);
      final again =
          (await processor.processDue() as Success<RecurringProcessingReport>)
              .value;
      expect(again.createdCount, 0);
      final transactions =
          (await GetTransactionsUseCase(financial, auth)()
                  as Success<List<FinancialTransaction>>)
              .value;
      expect(
        transactions.map((item) => item.draft.transactionDate),
        unorderedEquals([date(6), date(7), date(8)]),
      );
      expect(
        transactions.fold<int>(0, (sum, item) => sum + item.draft.amount),
        300,
      );
    },
  );
  test(
    'failed catch up reports error and retries the same due date next run',
    () async {
      repository.seed(schedule());
      repository.commitFailure = DomainErrorCode.networkFailure;
      final report =
          (await processor.processDue() as Success<RecurringProcessingReport>)
              .value;
      expect(report.createdCount, 0);
      expect(report.issues.single.code, DomainErrorCode.networkFailure);
      repository.commitFailure = null;
      expect(
        (await processor.processDue() as Success<RecurringProcessingReport>)
            .value
            .createdCount,
        1,
      );
    },
  );
  test('pure occurrence predicates cover inclusive edges', () {
    expect(isScheduleActive(RecurringStatus.active), isTrue);
    expect(isScheduleActive(RecurringStatus.paused), isFalse);
    expect(isDue(date(8), date(8)), isTrue);
    expect(isDue(date(8), date(9)), isFalse);
    expect(isOccurrenceAlreadyProcessed(true), isTrue);
    expect(isOccurrenceAlreadyProcessed(false), isFalse);
    expect(isWithinSchedule(date(8), null), isTrue);
    expect(isWithinSchedule(date(8), date(8)), isTrue);
    expect(isWithinSchedule(date(8), date(7)), isFalse);
    expect(
      validateRecurringCategory(null, 'user-a', TransactionType.income),
      isA<Failure<Category>>(),
    );
  });
}
