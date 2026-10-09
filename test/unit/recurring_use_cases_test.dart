import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/data/recurring_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_commit_validation.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_repository.dart';

RecurringInput input({
  String? frequency = 'day',
  Object? amount = 1,
  String? due = '2026-10-09',
  String? end,
  String? type = 'expense',
  String? category = 'e',
  String? note,
}) => RecurringInput(
  type: type,
  amount: amount,
  categoryId: category,
  nextDueDate: due,
  frequency: frequency,
  endDate: end,
  note: note,
);
void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository financial;
  late FakeRecurringRepository repository;
  late SaveRecurringScheduleUseCase save;
  setUp(() {
    auth = FakeAuthRepository(userA);
    categories = FakeCategoryRepository(auth)
      ..records.add(
        const Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
      );
    final clock = FixedClock(DateTime.utc(2026, 10, 8));
    financial = FakeTransactionRepository(auth, categories, clock);
    repository = FakeRecurringRepository(auth, categories, clock, financial);
    save = SaveRecurringScheduleUseCase(repository, categories, auth);
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await financial.changes.close();
    await repository.changes.close();
  });
  test('frequency exactly day/week/month, no fourth value', () {
    for (final frequency in ['day', 'week', 'month']) {
      expect(
        validateRecurringFrequency(frequency),
        isA<Success<RecurringFrequency>>(),
      );
    }
    for (final frequency in [null, '', 'year', 'MONTH']) {
      expect(
        validateRecurringFrequency(frequency),
        isA<Failure<RecurringFrequency>>(),
      );
    }
  });
  final invalid = <String, RecurringInput>{
    'zero': input(amount: 0),
    'negative': input(amount: -1),
    'too large': input(amount: 1000000001),
    'decimal': input(amount: '1.5'),
    'missing amount': input(amount: null),
    'bad frequency': input(frequency: 'year'),
    'missing type': input(type: null),
    'wrong type': input(type: 'other'),
    'no category': input(category: null),
    'missing due': input(due: null),
    'bad due': input(due: '2026-02-30'),
    'bad end': input(end: 'x'),
    'note 256': input(note: List.filled(256, 'n').join()),
  };
  for (final entry in invalid.entries) {
    test('${entry.key} prevents category reads and any save', () async {
      expect(await save('s', entry.value), isA<Failure<void>>());
      expect(categories.calls, 0);
      expect(repository.records, isEmpty);
    });
  }
  test(
    'future date, earlier end date and both money boundaries stay allowed',
    () async {
      expect(
        await save('s', input(amount: 1, end: '2026-10-01')),
        isA<Success<void>>(),
      );
      expect(
        await save(
          's',
          input(amount: 1000000000, due: '2026-10-08'),
          isUpdate: true,
        ),
        isA<Success<void>>(),
      );
      expect(
        repository.records['user-a/s']!.draft.transaction.amount,
        1000000000,
      );
      expect(
        financial.documents,
        isEmpty,
      ); // CRUD does not itself create financial data.
    },
  );
  test(
    'create, list, pause/resume, edit and delete stay user scoped',
    () async {
      await save('s', input());
      final status = ChangeRecurringStatusUseCase(repository, auth);
      final delete = DeleteRecurringScheduleUseCase(repository, auth);
      await status('s', RecurringStatus.paused);
      expect(repository.records['user-a/s']!.status, RecurringStatus.paused);
      await status('s', RecurringStatus.active);
      await save('s', input(frequency: 'month'), isUpdate: true);
      expect(
        repository.records['user-a/s']!.draft.frequency,
        RecurringFrequency.month,
      );
      auth.setUser(userB);
      expect(
        (await repository.getAll() as Success<List<RecurringSchedule>>).value,
        isEmpty,
      );
      expect(await status('s', RecurringStatus.paused), isA<Failure<void>>());
      expect(await delete('s'), isA<Failure<void>>());
      auth.setUser(userA);
      expect(await delete('s'), isA<Success<void>>());
      expect(repository.records, isEmpty);
    },
  );
  test('no session and storage failure are errors, not success', () async {
    repository.failure = DomainErrorCode.networkFailure;
    expect(
      (await save('s', input()) as Failure).code,
      DomainErrorCode.networkFailure,
    );
    expect(repository.records, isEmpty);
    auth.currentUser = null;
    expect(
      (await save('s', input()) as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(
      (await DeleteRecurringScheduleUseCase(repository, auth)('s') as Failure)
          .code,
      DomainErrorCode.unauthenticated,
    );
    expect(
      (await ChangeRecurringStatusUseCase(repository, auth)(
                's',
                RecurringStatus.active,
              )
              as Failure)
          .code,
      DomainErrorCode.unauthenticated,
    );
  });
  test(
    'codec round trip and invalid status/frequency/date/amount are rejected',
    () {
      final draft =
          (validateRecurringInput(input()) as Success<RecurringDraft>).value;
      const codec = RecurringCodec();
      final data = codec.document('user-a', draft);
      final decoded =
          (codec.decode('s', data) as Success<RecurringSchedule>).value;
      expect(decoded.nextDueDate, draft.nextDueDate);
      expect(decoded.status, RecurringStatus.active);
      final same =
          (validateRecurringInput(input()) as Success<RecurringDraft>).value;
      final otherFrequency =
          (validateRecurringInput(input(frequency: 'month'))
                  as Success<RecurringDraft>)
              .value;
      final otherEnd =
          (validateRecurringInput(input(end: '2026-10-31'))
                  as Success<RecurringDraft>)
              .value;
      final otherAmount =
          (validateRecurringInput(input(amount: 2)) as Success<RecurringDraft>)
              .value;
      expect(sameRecurringDraft(draft, same), isTrue);
      expect(sameRecurringDraft(draft, otherFrequency), isFalse);
      expect(sameRecurringDraft(draft, otherEnd), isFalse);
      expect(sameRecurringDraft(draft, otherAmount), isFalse);
      for (final change in <Map<String, dynamic>>[
        {'status': 'completed'},
        {'frequency': 'year'},
        {'amount': 0},
        {'revision': -1},
        {'nextDueKey': 0},
        {
          'nextDueDate': {'year': 2026, 'month': 2, 'day': 30},
        },
      ]) {
        expect(
          codec.decode('s', {...data, ...change}),
          isA<Failure<RecurringSchedule>>(),
        );
      }
    },
  );
}
