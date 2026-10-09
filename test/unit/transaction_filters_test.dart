import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_filter.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_filter_predicates.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/search_transactions_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/validate_transaction_filter_use_case.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';

CalendarDate day(int d) =>
    (CalendarDate.create(2026, 9, d) as Success<CalendarDate>).value;
TransactionDraft draft(
  int d, {
  TransactionType type = TransactionType.expense,
  String category = 'e',
  String note = 'Thanh toán tiền điện tháng 9',
}) => TransactionDraft(
  type: type,
  amount: 100,
  categoryId: category,
  transactionDate: day(d),
  note: note,
);

void main() {
  test('keyword empty, partial, lowercase, uppercase and miss', () {
    for (final keyword in ['', 'điện', 'Điện', 'ĐIỆN', 'tiền điện']) {
      expect(matchesKeyword('Thanh toán tiền điện tháng 9', keyword), isTrue);
    }
    expect(matchesKeyword('', 'điện'), isFalse);
    expect(matchesKeyword('tiền điện', 'dien'), isFalse);
    expect(matchesKeyword('abc', 'z'), isFalse);
  });
  test('date range branches and inclusive endpoints', () {
    expect(validateDateRange(null, null), isA<Success<void>>());
    expect(validateDateRange(day(9), null), isA<Success<void>>());
    expect(validateDateRange(null, day(9)), isA<Success<void>>());
    expect(validateDateRange(day(9), day(9)), isA<Success<void>>());
    expect(validateDateRange(day(8), day(9)), isA<Success<void>>());
    expect(
      (validateDateRange(day(10), day(9)) as Failure).code,
      DomainErrorCode.reversedDateRange,
    );
    expect(matchesDate(day(9), null, null), isTrue);
    expect(matchesDate(day(9), day(9), day(9)), isTrue);
    expect(matchesDate(day(8), day(9), null), isFalse);
    expect(matchesDate(day(9), day(9), null), isTrue);
    expect(matchesDate(day(10), day(9), null), isTrue);
    expect(matchesDate(day(8), null, day(9)), isTrue);
    expect(matchesDate(day(9), null, day(9)), isTrue);
    expect(matchesDate(day(10), null, day(9)), isFalse);
  });
  test('type and category predicate branches', () {
    expect(matchesType(TransactionType.income, null), isTrue);
    expect(matchesType(TransactionType.income, TransactionType.income), isTrue);
    expect(
      matchesType(TransactionType.income, TransactionType.expense),
      isFalse,
    );
    expect(matchesCategory('a', null), isTrue);
    expect(matchesCategory('a', 'a'), isTrue);
    expect(matchesCategory('a', 'b'), isFalse);
  });
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository repository;
  late SearchTransactionsUseCase search;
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
    repository = FakeTransactionRepository(
      auth,
      categories,
      FixedClock(DateTime.utc(2026, 10, 8)),
    );
    repository.seed('user-a', 'a', draft(8));
    repository.seed('user-a', 'b', draft(9));
    repository.seed(
      'user-a',
      'c',
      draft(10, type: TransactionType.income, category: 'i', note: 'Lương'),
    );
    repository.seed('user-b', 'private', draft(9));
    search = SearchTransactionsUseCase(
      repository,
      ValidateTransactionFilterUseCase(categories, auth),
      auth,
    );
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await repository.changes.close();
  });
  Future<List<String>> ids(TransactionFilterInput input) async =>
      ((await search(input)) as Success<List<FinancialTransaction>>).value
          .map((e) => e.id)
          .toList();
  final filters = <String, (TransactionFilterInput, List<String>)>{
    'no filter': (const TransactionFilterInput(), ['c', 'b', 'a']),
    'partial keyword': (
      const TransactionFilterInput(keyword: 'điện'),
      ['b', 'a'],
    ),
    'uppercase keyword': (
      const TransactionFilterInput(keyword: 'Điện'),
      ['b', 'a'],
    ),
    'from equals to': (
      const TransactionFilterInput(
        fromDate: '2026-09-09',
        toDate: '2026-09-09',
      ),
      ['b'],
    ),
    'only from': (
      const TransactionFilterInput(fromDate: '2026-09-09'),
      ['c', 'b'],
    ),
    'only to': (const TransactionFilterInput(toDate: '2026-09-09'), ['b', 'a']),
    'type': (const TransactionFilterInput(transactionType: 'income'), ['c']),
    'own category': (const TransactionFilterInput(categoryId: 'e'), ['b', 'a']),
    'AND': (
      const TransactionFilterInput(
        keyword: 'Điện',
        fromDate: '2026-09-09',
        toDate: '2026-09-10',
        transactionType: 'expense',
        categoryId: 'e',
      ),
      ['b'],
    ),
    'opposite category and type is valid but empty': (
      const TransactionFilterInput(transactionType: 'income', categoryId: 'e'),
      [],
    ),
    'no result': (const TransactionFilterInput(keyword: 'not found'), []),
    'empty dates and keyword': (
      const TransactionFilterInput(fromDate: '', toDate: ''),
      ['c', 'b', 'a'],
    ),
    'future filter accepted': (
      const TransactionFilterInput(toDate: '2027-01-01'),
      ['c', 'b', 'a'],
    ),
  };
  for (final entry in filters.entries) {
    test(entry.key, () async {
      expect(await ids(entry.value.$1), unorderedEquals(entry.value.$2));
    });
  }
  final invalid = <TransactionFilterInput, DomainErrorCode>{
    const TransactionFilterInput(fromDate: '2026-02-30'):
        DomainErrorCode.invalidDate,
    const TransactionFilterInput(toDate: 'bad'): DomainErrorCode.invalidDate,
    const TransactionFilterInput(fromDate: '2026-09-10', toDate: '2026-09-09'):
        DomainErrorCode.reversedDateRange,
    const TransactionFilterInput(transactionType: 'other'):
        DomainErrorCode.invalidTransactionType,
    const TransactionFilterInput(categoryId: 'missing'):
        DomainErrorCode.transactionCategoryNotFound,
    const TransactionFilterInput(categoryId: 'foreign'):
        DomainErrorCode.transactionCategoryNotFound,
  };
  for (final entry in invalid.entries) {
    test('invalid ${entry.key.hashCode} does not query transactions', () async {
      expect((await search(entry.key) as Failure).code, entry.value);
      expect(repository.reads, 0);
    });
  }
  test('no login does not query categories or transactions', () async {
    auth.currentUser = null;
    expect(
      (await search(const TransactionFilterInput(categoryId: 'e')) as Failure)
          .code,
      DomainErrorCode.unauthenticated,
    );
    expect(repository.reads, 0);
    expect(categories.calls, 0);
  });
  test('category storage failure stops transaction query', () async {
    categories.failure = DomainErrorCode.networkFailure;
    expect(
      (await search(const TransactionFilterInput(categoryId: 'e')) as Failure)
          .code,
      DomainErrorCode.networkFailure,
    );
    expect(repository.reads, 0);
  });
  test('transaction load failure is an error, not an empty success', () async {
    repository.failure = DomainErrorCode.networkFailure;
    expect(
      (await search(const TransactionFilterInput()) as Failure).code,
      DomainErrorCode.networkFailure,
    );
  });
  test(
    'reject unsafe foreign transactions even when keyword would hide them',
    () async {
      repository.unsafeList = [
        FinancialTransaction(
          id: 'private',
          ownerId: 'user-b',
          requestId: 'private',
          draft: draft(9),
        ),
      ];
      expect(
        (await search(const TransactionFilterInput(keyword: 'none')) as Failure)
            .code,
        DomainErrorCode.permissionDenied,
      );
    },
  );
  test('reject unsafe foreign category', () async {
    categories.unsafeCategory = const Category(
      id: 'e',
      ownerId: 'user-b',
      name: 'Other',
      type: CategoryType.expense,
    );
    expect(
      (await search(const TransactionFilterInput(categoryId: 'e')) as Failure)
          .code,
      DomainErrorCode.permissionDenied,
    );
    expect(repository.reads, 0);
  });
  test('reject a category adapter returning a different id', () async {
    categories.unsafeCategory = const Category(
      id: 'wrong',
      ownerId: 'user-a',
      name: 'Wrong',
      type: CategoryType.expense,
    );
    expect(
      (await search(const TransactionFilterInput(categoryId: 'e')) as Failure)
          .code,
      DomainErrorCode.invalidData,
    );
    expect(repository.reads, 0);
  });
}
