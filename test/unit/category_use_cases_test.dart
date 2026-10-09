import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_validation.dart';
import '../support/fakes.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository repository;
  late CreateCategoryUseCase create;
  late UpdateCategoryUseCase update;
  late DeleteCategoryUseCase delete;
  late GetCategoriesUseCase get;

  setUp(() {
    auth = FakeAuthRepository(userA);
    repository = FakeCategoryRepository(auth);
    create = CreateCategoryUseCase(repository, auth);
    update = UpdateCategoryUseCase(repository, auth);
    delete = DeleteCategoryUseCase(repository, auth);
    get = GetCategoriesUseCase(repository, auth);
  });
  tearDown(() async {
    await auth.changes.close();
    await repository.changes.close();
  });

  test('name is required, trimmed, with no arbitrary length cap', () {
    expect(
      (validateCategoryName(' \n\t ') as Failure).code,
      DomainErrorCode.categoryNameRequired,
    );
    expect(
      (validateCategoryName('  Ăn uống  ') as Success<String>).value,
      'Ăn uống',
    );
    final longName = List.filled(5000, 'a').join();
    expect((validateCategoryName(longName) as Success<String>).value, longName);
  });
  test('type accepts only income and expense', () {
    expect(
      (validateCategoryType('income') as Success).value,
      CategoryType.income,
    );
    expect(
      (validateCategoryType('expense') as Success).value,
      CategoryType.expense,
    );
    for (final type in [null, '', 'Income', 'saving']) {
      expect(
        (validateCategoryType(type) as Failure).code,
        DomainErrorCode.invalidCategoryType,
      );
    }
  });
  test(
    'all use cases reject missing session without repository access',
    () async {
      auth.currentUser = null;
      final results = [
        await create('Food', 'expense'),
        await update('x', 'Food', 'expense'),
        await delete('x'),
        await get().first,
      ];
      for (final result in results) {
        expect((result as Failure).code, DomainErrorCode.unauthenticated);
      }
      expect(repository.calls, 0);
    },
  );
  test('create and update validate before any write', () async {
    expect(
      (await create('  ', 'income') as Failure).code,
      DomainErrorCode.categoryNameRequired,
    );
    expect(
      (await create('Food', null) as Failure).code,
      DomainErrorCode.invalidCategoryType,
    );
    expect(
      (await update('x', '', 'income') as Failure).code,
      DomainErrorCode.categoryNameRequired,
    );
    expect(
      (await update('x', 'Food', 'invalid') as Failure).code,
      DomainErrorCode.invalidCategoryType,
    );
    expect(repository.calls, 0);
  });
  test('create, list, update and delete use the session owner', () async {
    expect(await create('  Ăn uống  ', 'expense'), isA<Success<void>>());
    final first = repository.records.single;
    expect(first.ownerId, userA.id);
    expect(first.name, 'Ăn uống');
    expect(
      (await get().first as Success<List<Category>>).value.single.id,
      first.id,
    );
    expect(await update(first.id, ' Lương ', 'income'), isA<Success<void>>());
    expect(repository.records.single.name, 'Lương');
    expect(repository.records.single.type, CategoryType.income);
    expect(repository.records.single.ownerId, userA.id);
    expect(await delete(first.id), isA<Success<void>>());
    expect(repository.records, isEmpty);
  });
  test('repository failures propagate without partial changes', () async {
    await create('Food', 'expense');
    final original = repository.records.single;
    repository.failure = DomainErrorCode.networkFailure;
    for (final result in [
      await create('Salary', 'income'),
      await update(original.id, 'Edit', 'income'),
      await delete(original.id),
      await get().first,
    ]) {
      expect((result as Failure).code, DomainErrorCode.networkFailure);
    }
    expect(repository.records.single, same(original));
  });
  test(
    'unknown and foreign category IDs cannot change another user records',
    () async {
      repository.records.add(
        const Category(
          id: 'foreign',
          ownerId: 'user-b',
          name: 'Private',
          type: CategoryType.income,
        ),
      );
      expect((await get().first as Success<List<Category>>).value, isEmpty);
      expect(
        (await update('foreign', 'Changed', 'expense') as Failure).code,
        DomainErrorCode.notFound,
      );
      expect(
        (await delete('foreign') as Failure).code,
        DomainErrorCode.notFound,
      );
      expect(
        (await delete('missing') as Failure).code,
        DomainErrorCode.notFound,
      );
      expect(repository.records.single.name, 'Private');
    },
  );
  test(
    'read use case rejects incorrectly scoped repository data and stale sessions',
    () async {
      final events = <DomainResult<List<Category>>>[];
      final subscription = get().listen(events.add);
      await Future<void>.delayed(Duration.zero);
      repository.changes.add(
        const Success([
          Category(
            id: 'b',
            ownerId: 'user-b',
            name: 'Private',
            type: CategoryType.income,
          ),
        ]),
      );
      await Future<void>.delayed(Duration.zero);
      expect((events.last as Failure).code, DomainErrorCode.permissionDenied);
      auth.currentUser = userB;
      repository.changes.add(const Success([]));
      await Future<void>.delayed(Duration.zero);
      expect((events.last as Failure).code, DomainErrorCode.unauthenticated);
      await subscription.cancel();
    },
  );
}
