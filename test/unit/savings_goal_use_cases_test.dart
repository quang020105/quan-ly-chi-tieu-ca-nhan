import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal_use_cases.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fakes.dart';

const goalA = SavingsGoal(
  id: 'a',
  ownerId: 'user-a',
  name: 'Mua xe',
  targetAmount: 1000000,
  savedAmount: 250000,
);
const goalB = SavingsGoal(
  id: 'b',
  ownerId: 'user-b',
  name: 'Private B',
  targetAmount: 1000000,
  savedAmount: 0,
);

void main() {
  late FakeAuthRepository auth;
  late FakeSavingsGoalRepository repository;
  late CreateSavingsGoalUseCase create;
  late UpdateSavingsGoalUseCase update;
  late DeleteSavingsGoalUseCase delete;
  late GetSavingsGoalsUseCase list;
  late GetSavingsGoalUseCase detail;

  setUp(() {
    auth = FakeAuthRepository(userA);
    repository = FakeSavingsGoalRepository(auth);
    create = CreateSavingsGoalUseCase(repository, auth);
    update = UpdateSavingsGoalUseCase(repository, auth);
    delete = DeleteSavingsGoalUseCase(repository, auth);
    list = GetSavingsGoalsUseCase(repository, auth);
    detail = GetSavingsGoalUseCase(repository, auth);
  });
  tearDown(() async {
    await auth.changes.close();
    await repository.changes.close();
  });

  test('all operations reject signed-out user before storage access', () async {
    auth.currentUser = null;
    final results = [
      await create(name: 'Goal', targetAmount: 1),
      await update(id: 'a', name: 'Goal', targetAmount: 1),
      await delete('a'),
      await list().first,
      await detail('a').first,
    ];
    for (final result in results) {
      expect((result as Failure).code, DomainErrorCode.unauthenticated);
    }
    expect(repository.writes, 0);
    expect(repository.reads, 0);
  });
  for (final entry in <Object?, DomainErrorCode>{
    0: DomainErrorCode.amountBelowMinimum,
    -1: DomainErrorCode.amountBelowMinimum,
    1000000001: DomainErrorCode.amountAboveMaximum,
    '1.5': DomainErrorCode.amountNotInteger,
    2.5: DomainErrorCode.amountNotInteger,
    '': DomainErrorCode.amountRequired,
  }.entries) {
    test(
      'create and update reject target ${entry.key} before storage',
      () async {
        expect(
          (await create(name: 'Goal', targetAmount: entry.key) as Failure).code,
          entry.value,
        );
        expect(
          (await update(id: 'a', name: 'Goal', targetAmount: entry.key)
                  as Failure)
              .code,
          entry.value,
        );
        expect(repository.writes, 0);
      },
    );
  }
  test('missing name and invalid deadline prevent writes', () async {
    expect(
      (await create(name: ' ', targetAmount: 1) as Failure).code,
      DomainErrorCode.goalNameRequired,
    );
    expect(
      (await update(id: 'a', name: '', targetAmount: 1) as Failure).code,
      DomainErrorCode.goalNameRequired,
    );
    expect(
      (await create(name: 'Goal', targetAmount: 1, deadline: '2026-02-30')
              as Failure)
          .code,
      DomainErrorCode.invalidDate,
    );
    expect(
      (await update(id: 'a', name: 'Goal', targetAmount: 1, deadline: 'bad')
              as Failure)
          .code,
      DomainErrorCode.invalidDate,
    );
    expect(repository.writes, 0);
  });
  test(
    'create succeeds at both boundaries, uses owner from session and starts at zero',
    () async {
      for (final amount in [1, 1000000000]) {
        expect(
          await create(
            name: '  Mua xe  ',
            targetAmount: '$amount',
            deadline: '2000-01-01',
          ),
          isA<Success<void>>(),
        );
      }
      final goals = (await list().first as Success<List<SavingsGoal>>).value;
      expect(goals.map((goal) => goal.targetAmount), [1, 1000000000]);
      for (final goal in goals) {
        expect(goal.ownerId, userA.id);
        expect(goal.name, 'Mua xe');
        expect(goal.savedAmount, 0);
        expect(goal.deadline?.year, 2000);
      }
      expect(
        repository.documents.values.every(
          (doc) => !doc.containsKey('contributions'),
        ),
        isTrue,
      );
    },
  );
  test(
    'update preserves saved amount and contributions even when target becomes lower',
    () async {
      final contributions = {
        'c1': {'amount': 250000},
      };
      repository.seed(goalA, contributions: contributions);
      expect(
        await update(
          id: 'a',
          name: ' New ',
          targetAmount: 1,
          deadline: '2099-01-01',
        ),
        isA<Success<void>>(),
      );
      final goal = (await detail('a').first as Success<SavingsGoal>).value;
      expect(goal.name, 'New');
      expect(goal.targetAmount, 1);
      expect(goal.savedAmount, 250000);
      expect(goal.ownerId, userA.id);
      expect(repository.documents['user-a/a']!['contributions'], contributions);
      expect(
        await update(id: 'a', name: 'New', targetAmount: 1000000000),
        isA<Success<void>>(),
      );
      expect(
        (await detail('a').first as Success<SavingsGoal>).value.deadline,
        isNull,
      );
    },
  );
  test('foreign goals cannot be read, updated or deleted', () async {
    repository.seed(goalB);
    expect((await list().first as Success<List<SavingsGoal>>).value, isEmpty);
    expect(await detail('b').first, isA<Failure<SavingsGoal>>());
    expect(
      await update(id: 'b', name: 'Changed', targetAmount: 1),
      isA<Failure<void>>(),
    );
    expect(await delete('b'), isA<Failure<void>>());
    expect(repository.documents['user-b/b']!['name'], 'Private B');
    // A forged owner under the current user's path is also rejected.
    repository.documents['user-a/forged'] = repository.documents['user-b/b']!;
    expect(
      (await detail('forged').first as Failure).code,
      DomainErrorCode.permissionDenied,
    );
    expect(
      (await update(id: 'forged', name: 'Changed', targetAmount: 1) as Failure)
          .code,
      DomainErrorCode.permissionDenied,
    );
    expect(
      (await delete('forged') as Failure).code,
      DomainErrorCode.permissionDenied,
    );
  });
  test(
    'storage failure keeps goal and contributions intact for create/update/delete',
    () async {
      repository.seed(
        goalA,
        contributions: {
          'c1': {'amount': 250000},
        },
      );
      final original = repository.documents['user-a/a'];
      repository.failure = DomainErrorCode.networkFailure;
      for (final result in [
        await create(name: 'New', targetAmount: 1),
        await update(id: 'a', name: 'Changed', targetAmount: 1),
        await delete('a'),
        await list().first,
        await detail('a').first,
      ]) {
        expect((result as Failure).code, DomainErrorCode.networkFailure);
      }
      expect(repository.documents.length, 1);
      expect(repository.documents['user-a/a'], same(original));
    },
  );
  test(
    'delete removes embedded contributions and goal in the same storage operation',
    () async {
      repository.seed(
        goalA,
        contributions: {
          'c1': {'amount': 250000},
          'c2': {'amount': 0},
        },
      );
      repository.seed(goalB);
      expect(await delete('a'), isA<Success<void>>());
      expect(repository.documents.containsKey('user-a/a'), isFalse);
      expect(repository.documents.keys, ['user-b/b']);
      expect(
        (await detail('a').first as Failure).code,
        DomainErrorCode.notFound,
      );
    },
  );
  test(
    'read use cases reject foreign data from an incorrectly scoped adapter',
    () async {
      repository.unsafeList = [goalA, goalB];
      repository.unsafeGoal = goalB;
      expect(
        (await list().first as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(
        (await detail('b').first as Failure).code,
        DomainErrorCode.permissionDenied,
      );
    },
  );
  test(
    'list and detail streams reject results after session identity changes',
    () async {
      repository.seed(goalA);
      final listEvents = <DomainResult<List<SavingsGoal>>>[];
      final detailEvents = <DomainResult<SavingsGoal>>[];
      final listSubscription = list().listen(listEvents.add);
      final detailSubscription = detail('a').listen(detailEvents.add);
      await Future<void>.delayed(Duration.zero);
      auth.currentUser = userB;
      repository.notify();
      await Future<void>.delayed(Duration.zero);
      expect(
        (listEvents.last as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      expect(
        (detailEvents.last as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      await listSubscription.cancel();
      await detailSubscription.cancel();
    },
  );
}
