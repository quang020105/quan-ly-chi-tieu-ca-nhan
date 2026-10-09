import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fakes.dart';

const income = Category(
  id: 'i',
  ownerId: 'user-a',
  name: 'Salary',
  type: CategoryType.income,
);
const expense = Category(
  id: 'e',
  ownerId: 'user-a',
  name: 'Food',
  type: CategoryType.expense,
);
TransactionInput input({
  String? type = 'income',
  Object? amount = 1,
  String? category = 'i',
  String? date = '2026-10-08',
  String? note,
}) => TransactionInput(
  type: type,
  amount: amount,
  categoryId: category,
  transactionDate: date,
  note: note,
);

void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository repository;
  late CreateTransactionUseCase create;
  late UpdateTransactionUseCase update;
  late DeleteTransactionUseCase delete;
  late GetTransactionsUseCase get;
  setUp(() {
    auth = FakeAuthRepository(userA);
    categories = FakeCategoryRepository(auth)
      ..records.addAll([income, expense]);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    repository = FakeTransactionRepository(auth, categories, clock);
    create = CreateTransactionUseCase(repository, categories, auth, clock);
    update = UpdateTransactionUseCase(repository, categories, auth, clock);
    delete = DeleteTransactionUseCase(repository, auth);
    get = GetTransactionsUseCase(repository, auth);
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await repository.changes.close();
  });
  test('no login stops all operations before storage access', () async {
    auth.currentUser = null;
    for (final result in [
      await create('r', input()),
      await update('r', input()),
      await delete('r'),
      await get(),
    ]) {
      expect((result as Failure).code, DomainErrorCode.unauthenticated);
    }
    expect(repository.writes, 0);
    expect(categories.calls, 0);
  });
  final invalid = <String, TransactionInput>{
    'missing type': input(type: null),
    'bad type': input(type: 'other'),
    'missing amount': input(amount: null),
    'zero': input(amount: 0),
    'negative': input(amount: -1),
    'overflow': input(amount: 1000000001),
    'decimal': input(amount: '1.5'),
    'missing category': input(category: null),
    'missing date': input(date: null),
    'bad date': input(date: '2026-02-30'),
    'tomorrow': input(date: '2026-10-09'),
    'note 256': input(note: List.filled(256, 'n').join()),
  };
  for (final entry in invalid.entries) {
    test('${entry.key} rejects create/update without any writes', () async {
      expect(await create('r', entry.value), isA<Failure<void>>());
      expect(await update('r', entry.value), isA<Failure<void>>());
      expect(repository.writes, 0);
      expect(categories.calls, 0);
      expect(repository.receipts, isEmpty);
    });
  }
  test('missing/foreign/mismatched category cannot save', () async {
    expect(
      (await create('r', input(category: 'missing')) as Failure).code,
      DomainErrorCode.transactionCategoryNotFound,
    );
    categories.unsafeCategory = const Category(
      id: 'i',
      ownerId: 'user-b',
      name: 'Private',
      type: CategoryType.income,
    );
    expect(
      (await create('r', input()) as Failure).code,
      DomainErrorCode.permissionDenied,
    );
    categories.unsafeCategory = null;
    expect(
      (await create('r', input(category: 'e')) as Failure).code,
      DomainErrorCode.transactionCategoryTypeMismatch,
    );
    expect(
      (await create('r', input(type: 'expense', category: 'i')) as Failure)
          .code,
      DomainErrorCode.transactionCategoryTypeMismatch,
    );
    expect(repository.writes, 0);
  });
  test(
    'income/expense create, list/detail, update and delete persist integer VND and owner',
    () async {
      expect(
        await create(
          'income',
          input(amount: 1000000000, note: List.filled(255, 'n').join()),
        ),
        isA<Success<void>>(),
      );
      expect(
        await create(
          'expense',
          input(type: 'expense', category: 'e', amount: '1'),
        ),
        isA<Success<void>>(),
      );
      final records =
          (await get() as Success<List<FinancialTransaction>>).value;
      expect(records, hasLength(2));
      expect(records.every((item) => item.ownerId == userA.id), isTrue);
      expect(
        (await repository.get('income') as Success<FinancialTransaction>)
            .value
            .draft
            .amount,
        1000000000,
      );
      expect(
        await update(
          'income',
          input(type: 'expense', category: 'e', amount: 123),
        ),
        isA<Success<void>>(),
      );
      expect(
        (await repository.get('income') as Success<FinancialTransaction>)
            .value
            .draft
            .type,
        TransactionType.expense,
      );
      expect(await delete('income'), isA<Success<void>>());
      expect(
        (await get() as Success<List<FinancialTransaction>>).value,
        hasLength(1),
      );
    },
  );
  test(
    'database and category read failure cannot be reported as success or partial save',
    () async {
      categories.failure = DomainErrorCode.networkFailure;
      expect(
        (await create('r', input()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(repository.writes, 0);
      categories.failure = null;
      repository.failure = DomainErrorCode.networkFailure;
      expect(
        (await create('r', input()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(repository.documents, isEmpty);
      expect(repository.receipts, isEmpty);
      repository.failure = null;
      await create('r', input());
      final original = repository.documents['user-a/r'];
      repository.failure = DomainErrorCode.networkFailure;
      expect(await update('r', input(amount: 2)), isA<Failure<void>>());
      expect(await delete('r'), isA<Failure<void>>());
      expect(repository.documents['user-a/r'], same(original));
    },
  );
  test(
    'network response lost after commit: same request retry produces one transaction',
    () async {
      repository.failAfterCommitOnce = true;
      expect(
        (await create('same', input()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(repository.documents, hasLength(1));
      expect(repository.receipts, hasLength(1));
      expect(await create('same', input()), isA<Success<void>>());
      expect(repository.documents, hasLength(1));
      expect(repository.receipts, hasLength(1));
    },
  );
  test(
    'simultaneous same-key create calls commit once; distinct keys allow legitimate repeated input',
    () async {
      final results = await Future.wait([
        create('same', input()),
        create('same', input()),
      ]);
      expect(results.every((result) => result is Success<void>), isTrue);
      expect(repository.documents, hasLength(1));
      expect(await create('new', input()), isA<Success<void>>());
      expect(repository.documents, hasLength(2));
    },
  );
  test(
    'same key with different content fails; retry after edit/delete never overwrites or resurrects',
    () async {
      await create('same', input());
      expect(
        (await create('same', input(amount: 2)) as Failure).code,
        DomainErrorCode.idempotencyConflict,
      );
      await update('same', input(amount: 3));
      expect(await create('same', input()), isA<Success<void>>());
      expect(
        (await repository.get('same') as Success<FinancialTransaction>)
            .value
            .draft
            .amount,
        3,
      );
      await delete('same');
      expect(await create('same', input()), isA<Success<void>>());
      expect(repository.documents, isEmpty);
      expect(repository.receipts, hasLength(1));
    },
  );
  test('request id missing/path injection rejected before storage', () async {
    for (final id in ['', '/', '.', '..']) {
      expect(
        (await create(id, input()) as Failure).code,
        DomainErrorCode.invalidRequestId,
      );
    }
    expect(repository.writes, 0);
  });
  test(
    'cross-user CRUD is isolated and shared refresh returns new data after each mutation',
    () async {
      await create('r', input(amount: 100));
      expect(
        (await get() as Success<List<FinancialTransaction>>)
            .value
            .single
            .draft
            .amount,
        100,
      );
      await update('r', input(amount: 200));
      expect(
        (await get() as Success<List<FinancialTransaction>>)
            .value
            .single
            .draft
            .amount,
        200,
      );
      auth.currentUser = userB;
      expect(await repository.get('r'), isA<Failure<FinancialTransaction>>());
      expect(
        (await get() as Success<List<FinancialTransaction>>).value,
        isEmpty,
      );
      expect(await delete('r'), isA<Failure<void>>());
      expect(repository.documents, hasLength(1));
      auth.currentUser = userA;
      await delete('r');
      expect(
        (await get() as Success<List<FinancialTransaction>>).value,
        isEmpty,
      );
    },
  );
  test('list use case rejects improperly scoped data', () async {
    await create('r', input());
    final item =
        (await repository.get('r') as Success<FinancialTransaction>).value;
    repository.unsafeList = [
      FinancialTransaction(
        id: item.id,
        ownerId: 'user-b',
        requestId: item.requestId,
        draft: item.draft,
      ),
    ];
    expect((await get() as Failure).code, DomainErrorCode.permissionDenied);
  });
}
