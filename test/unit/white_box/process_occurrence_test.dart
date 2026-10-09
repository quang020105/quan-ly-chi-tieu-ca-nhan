import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import '../../support/fake_recurring_repository.dart';
import '../../support/fake_transaction_repository.dart';
import '../../support/fakes.dart';
import '../../support/white_box_cases.dart';

CalendarDate calendar(int day, {int year = 2026, int month = 10}) =>
    (CalendarDate.create(year, month, day) as Success<CalendarDate>).value;

// Repository fakes are instrumented at their API boundary. Every pure validator,
// calculator, policy and draft mapper remains the real production implementation.
class RecordingCategories extends FakeCategoryRepository {
  RecordingCategories(super.session, this.trace);
  final List<String> trace;
  void Function()? afterGet;
  @override
  Future<DomainResult<Category>> get(String id) async {
    trace.add('category');
    final result = await super.get(id);
    afterGet?.call();
    return result;
  }
}

class RecordingOccurrences extends FakeRecurringRepository {
  RecordingOccurrences(
    super.session,
    super.categories,
    super.clock,
    super.financial,
    this.trace,
  );
  final List<String> trace;
  int commitAttempts = 0;
  TransactionDraft? committedDraft;
  CalendarDate? committedNext;
  @override
  Future<DomainResult<bool>> isProcessed(
    String scheduleId,
    CalendarDate dueDate,
  ) {
    trace.add('occurrence');
    return super.isProcessed(scheduleId, dueDate);
  }

  @override
  Future<DomainResult<OccurrenceOutcome>> commitOccurrence(
    RecurringSchedule expected,
    TransactionDraft transaction,
    CalendarDate nextDueDate,
  ) {
    trace.add('commit');
    commitAttempts++;
    committedDraft = transaction;
    committedNext = nextDueDate;
    return super.commitOccurrence(expected, transaction, nextDueDate);
  }
}

/// Calendar-only Clock dependency for the real DateTime representability edge.
/// Avoids shifting the maximum instant beyond range during timezone conversion.
class BoundaryClock implements Clock {
  BoundaryClock(this.date);
  final CalendarDate date;
  @override
  CalendarDate today() => date;
  @override
  DateTime now() => DateTime.utc(date.year, date.month, date.day);
}

class ProcessorFixture {
  ProcessorFixture({Clock? clock})
    : clock = clock ?? FixedClock(DateTime.utc(2026, 10, 8, 2)) {
    categories = RecordingCategories(auth, trace)
      ..records.add(
        const Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
      );
    financial = FakeTransactionRepository(auth, categories, this.clock);
    repository = RecordingOccurrences(
      auth,
      categories,
      this.clock,
      financial,
      trace,
    );
    processor = RecurringTransactionProcessor(
      repository,
      repository,
      categories,
      auth,
      this.clock,
    );
  }
  final auth = FakeAuthRepository(userA);
  final trace = <String>[];
  final Clock clock;
  late final RecordingCategories categories;
  late final FakeTransactionRepository financial;
  late final RecordingOccurrences repository;
  late final RecurringTransactionProcessor processor;

  RecurringSchedule arrange(ProcessorScenario scenario) {
    var due = calendar(8);
    CalendarDate? end;
    var owner = userA.id;
    var status = RecurringStatus.active;
    switch (scenario) {
      case ProcessorScenario.noLogin:
        auth.currentUser = null;
      case ProcessorScenario.foreignOwner:
        owner = userB.id;
      case ProcessorScenario.paused:
        status = RecurringStatus.paused;
      case ProcessorScenario.notDue:
        due = calendar(9);
      case ProcessorScenario.readFailure:
        repository.failure = DomainErrorCode.networkFailure;
      case ProcessorScenario.expired:
        end = calendar(7);
      case ProcessorScenario.missingCategory:
        categories.records.clear();
      case ProcessorScenario.categoryFailure:
        categories.failure = DomainErrorCode.networkFailure;
      case ProcessorScenario.wrongId:
        categories.unsafeCategory = const Category(
          id: 'wrong',
          ownerId: 'user-a',
          name: 'Wrong',
          type: CategoryType.expense,
        );
      case ProcessorScenario.foreignCategory:
        categories.unsafeCategory = const Category(
          id: 'e',
          ownerId: 'user-b',
          name: 'Private',
          type: CategoryType.expense,
        );
      case ProcessorScenario.wrongType:
        categories.unsafeCategory = const Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Income',
          type: CategoryType.income,
        );
      case ProcessorScenario.nextDateFailure:
        due = calendar(13, year: 275760, month: 9);
      case ProcessorScenario.sessionChanged:
        categories.afterGet = () => auth.setUser(userB);
      case ProcessorScenario.sessionLoggedOut:
        categories.afterGet = () => auth.setUser(null);
      case ProcessorScenario.saveFailure:
        repository.commitFailure = DomainErrorCode.networkFailure;
      case ProcessorScenario.overdue:
        due = calendar(7);
      case ProcessorScenario.processedOverdue:
        due = calendar(7);
      case ProcessorScenario.beforeEnd:
        end = calendar(9);
      case ProcessorScenario.onEnd:
        end = calendar(8);
      case ProcessorScenario.processed:
      case ProcessorScenario.today:
      case ProcessorScenario.noEnd:
      case ProcessorScenario.replay:
      case ProcessorScenario.concurrent:
        break;
    }
    final schedule = RecurringSchedule(
      id: 's',
      ownerId: owner,
      status: status,
      draft: RecurringDraft(
        frequency: RecurringFrequency.day,
        endDate: end,
        transaction: TransactionDraft(
          type: TransactionType.expense,
          amount: 100,
          categoryId: 'e',
          categoryName: 'Old name',
          transactionDate: due,
          note: '  Tiền điện\n ',
        ),
      ),
    );
    repository.seed(schedule);
    if (scenario == ProcessorScenario.processed ||
        scenario == ProcessorScenario.processedOverdue) {
      repository.processed.add(
        '${userA.id}/${occurrenceKey(schedule.id, due)}',
      );
    }
    return schedule;
  }

  void expectUnchanged(RecurringSchedule schedule, {bool hadMarker = false}) {
    expect(financial.documents, isEmpty);
    expect(financial.receipts, isEmpty);
    expect(repository.processed, hadMarker ? hasLength(1) : isEmpty);
    final saved = repository.records['${schedule.ownerId}/${schedule.id}']!;
    expect(saved.nextDueDate, schedule.nextDueDate);
    expect(saved.revision, 0);
    expect(saved.lastOccurrenceKey, isNull);
  }

  void expectOneCommit(RecurringSchedule schedule) {
    final key = occurrenceKey(schedule.id, schedule.nextDueDate);
    expect(repository.commits, 1);
    expect(repository.processed, {'user-a/$key'});
    expect(financial.documents.keys, ['user-a/$key']);
    expect(financial.receipts.keys, ['user-a/$key']);
    final item =
        (financial.codec.decode(key, financial.documents['user-a/$key'])
                as Success<FinancialTransaction>)
            .value;
    expect(item.ownerId, userA.id);
    expect(item.requestId, key);
    expect(item.draft.amount, 100);
    expect(item.draft.type, TransactionType.expense);
    expect(item.draft.categoryId, 'e');
    expect(item.draft.categoryName, 'Điện');
    expect(item.draft.transactionDate, schedule.nextDueDate);
    expect(item.draft.note, '  Tiền điện\n ');
    final next = calendar(schedule.nextDueDate.day + 1);
    expect(repository.committedDraft?.transactionDate, schedule.nextDueDate);
    expect(repository.committedNext, next);
    final advanced = repository.records['user-a/s']!;
    expect(advanced.nextDueDate, next);
    expect(advanced.revision, 1);
    expect(advanced.lastOccurrenceKey, key);
  }

  Future<void> close() async {
    await auth.changes.close();
    await categories.changes.close();
    await financial.changes.close();
    await repository.changes.close();
  }
}

void main() {
  for (final data in processorCases) {
    test('processOccurrence_${data.name}', () async {
      final boundary = calendar(13, year: 275760, month: 9);
      final fixture = ProcessorFixture(
        clock: data.scenario == ProcessorScenario.nextDateFailure
            ? BoundaryClock(boundary)
            : null,
      );
      addTearDown(fixture.close);
      final schedule = fixture.arrange(data.scenario);

      if (data.scenario == ProcessorScenario.concurrent) {
        final results = await Future.wait([
          fixture.processor.processOccurrence(schedule),
          fixture.processor.processOccurrence(schedule),
        ]);
        expect(
          results.every((result) => result is Success<OccurrenceOutcome>),
          isTrue,
        );
        expect(
          results.map((result) => (result as Success<OccurrenceOutcome>).value),
          unorderedEquals([
            OccurrenceOutcome.created,
            OccurrenceOutcome.alreadyProcessed,
          ]),
        );
        expect(fixture.repository.commitAttempts, 2);
        fixture.expectOneCommit(schedule);
        return;
      }
      var result = await fixture.processor.processOccurrence(schedule);
      if (data.scenario == ProcessorScenario.replay) {
        expect(
          (result as Success<OccurrenceOutcome>).value,
          OccurrenceOutcome.created,
        );
        result = await fixture.processor.processOccurrence(schedule);
      }
      if (data.error != null) {
        expect(result, isA<Failure<OccurrenceOutcome>>());
        expect((result as Failure<OccurrenceOutcome>).code, data.error);
      } else {
        expect(result, isA<Success<OccurrenceOutcome>>());
        expect((result as Success<OccurrenceOutcome>).value, data.outcome);
      }

      final didCreate =
          data.outcome == OccurrenceOutcome.created ||
          data.scenario == ProcessorScenario.replay;
      if (didCreate) {
        expect(fixture.trace.take(3), ['occurrence', 'category', 'commit']);
        expect(fixture.repository.commitAttempts, 1);
        fixture.expectOneCommit(schedule);
      } else {
        fixture.expectUnchanged(
          schedule,
          hadMarker:
              data.scenario == ProcessorScenario.processed ||
              data.scenario == ProcessorScenario.processedOverdue,
        );
        expect(
          fixture.repository.commitAttempts,
          data.scenario == ProcessorScenario.saveFailure ? 1 : 0,
        );
      }
      // Observe early-return gates through repository calls, not only the enum.
      if ([
        ProcessorScenario.noLogin,
        ProcessorScenario.foreignOwner,
        ProcessorScenario.paused,
        ProcessorScenario.notDue,
      ].contains(data.scenario)) {
        expect(fixture.trace, isEmpty);
        expect(fixture.repository.occurrenceReads, 0);
      } else if ([
        ProcessorScenario.readFailure,
        ProcessorScenario.processed,
        ProcessorScenario.processedOverdue,
        ProcessorScenario.expired,
      ].contains(data.scenario)) {
        expect(fixture.trace, ['occurrence']);
        expect(fixture.repository.occurrenceReads, 1);
      }
    });
  }
}
