import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/data/savings_contribution_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/add_contribution_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/contribution_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/get_goal_progress_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_contribution.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_progress.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_progress_calculator.dart';
import '../support/fake_savings_contribution_repository.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fakes.dart';

const goal = SavingsGoal(
  id: 'g',
  ownerId: 'user-a',
  name: 'Goal',
  targetAmount: 100,
  savedAmount: 0,
);

void main() {
  late FakeAuthRepository auth;
  late FakeSavingsGoalRepository goals;
  late FakeSavingsContributionRepository contributions;
  late FixedClock clock;
  late AddContributionUseCase add;
  late GetGoalProgressUseCase progress;

  setUp(() {
    auth = FakeAuthRepository(userA);
    goals = FakeSavingsGoalRepository(auth)..seed(goal);
    contributions = FakeSavingsContributionRepository(goals);
    clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    add = AddContributionUseCase(contributions, goals, auth, clock);
    progress = GetGoalProgressUseCase(
      contributions,
      goals,
      auth,
      const SavingsProgressCalculator(),
    );
  });
  tearDown(() async {
    await auth.changes.close();
    await goals.changes.close();
  });

  test('no login rejects add and progress without accessing storage', () async {
    auth.currentUser = null;
    expect(
      (await add(goalId: 'g', amount: 50) as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(
      (await progress('g') as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(contributions.writes, 0);
    expect(contributions.reads, 0);
    expect(goals.reads, 0);
  });
  test('missing goal never creates contribution data', () async {
    expect(
      (await add(goalId: 'missing', amount: 50) as Failure).code,
      DomainErrorCode.notFound,
    );
    expect(
      (await progress('missing') as Failure).code,
      DomainErrorCode.notFound,
    );
    expect(contributions.writes, 0);
    expect(goals.contributionDocuments, isEmpty);
  });
  test(
    'another owner rejects add and progress, including mis-scoped adapters',
    () async {
      goals.unsafeGoal = const SavingsGoal(
        id: 'g',
        ownerId: 'user-b',
        name: 'Private',
        targetAmount: 100,
        savedAmount: 0,
      );
      expect(
        (await add(goalId: 'g', amount: 50) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(
        (await progress('g') as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(contributions.writes, 0);
      expect(contributions.reads, 0);
      expect(canContributeToGoal('user-a', 'user-b'), isFalse);
      expect(canContributeToGoal('user-a', 'user-a'), isTrue);
    },
  );
  for (final input in <Object?>[
    null,
    '',
    ' ',
    'invalid',
    0,
    -1,
    0.5,
    '1.5',
    '1.0',
    1000000001,
  ]) {
    test('invalid amount $input never touches storage', () async {
      expect(await add(goalId: 'g', amount: input), isA<Failure<void>>());
      expect(contributions.writes, 0);
      expect(goals.reads, 0);
      expect(goals.documents['user-a/g']!['savedAmount'], 0);
    });
  }
  test(
    'validation accepts both inclusive money bounds and gives typed errors',
    () {
      expect((validateContributionAmount('1') as Success<int>).value, 1);
      expect(
        (validateContributionAmount(1000000000) as Success<int>).value,
        1000000000,
      );
      expect(
        (validateContributionAmount('') as Failure).code,
        DomainErrorCode.contributionAmountRequired,
      );
      expect(
        (validateContributionAmount('0.1') as Failure).code,
        DomainErrorCode.contributionAmountNotInteger,
      );
      expect(
        (validateContributionAmount(0) as Failure).code,
        DomainErrorCode.amountBelowMinimum,
      );
      expect(
        (validateContributionAmount(1000000001) as Failure).code,
        DomainErrorCode.amountAboveMaximum,
      );
    },
  );
  test(
    'empty, 50 percent and 100 percent are calculated from contribution records',
    () async {
      expect(
        (await progress('g') as Success<GoalProgress>).value.progressPercent,
        0,
      );
      expect(await add(goalId: 'g', amount: '50'), isA<Success<void>>());
      var result = (await progress('g') as Success<GoalProgress>).value;
      expect(result.savedAmount, 50);
      expect(result.progressPercent, 50);
      expect(result.contributions.single.ownerId, userA.id);
      expect(
        result.contributions.single.createdAt!.millisecondsSinceEpoch,
        clock.now().millisecondsSinceEpoch,
      );
      expect(await add(goalId: 'g', amount: 50), isA<Success<void>>());
      result = (await progress('g') as Success<GoalProgress>).value;
      expect(result.savedAmount, 100);
      expect(result.progressPercent, 100);
      expect(goals.documents['user-a/g']!['savedAmount'], 100);
      expect(
        goals.documents['user-a/g']!.containsKey('contributions'),
        isFalse,
      );
      expect(goals.contributionDocuments['user-a/g']!['entries'], hasLength(2));
    },
  );
  test(
    'repeated reads and replayed snapshots never append or accumulate contributions',
    () async {
      await add(goalId: 'g', amount: 50);
      for (var i = 0; i < 4; i++) {
        final result = (await progress('g') as Success<GoalProgress>).value;
        expect(result.savedAmount, 50);
        expect(result.progressPercent, 50);
        expect(result.contributions, hasLength(1));
      }
      expect(contributions.writes, 1);
      final results = <DomainResult<List<SavingsContribution>>>[];
      final subscription = contributions.watchForGoal('g').listen(results.add);
      await Future<void>.delayed(Duration.zero);
      goals.notify();
      goals.notify();
      await Future<void>.delayed(Duration.zero);
      expect(results, hasLength(3));
      for (final result in results) {
        final data = (result as Success<List<SavingsContribution>>).value;
        expect(
          progress.fromData(userA.id, goal, data),
          isA<Success<GoalProgress>>(),
        );
        expect(
          (progress.fromData(userA.id, goal, data) as Success<GoalProgress>)
              .value
              .savedAmount,
          50,
        );
      }
      await subscription.cancel();
    },
  );
  test('storage failure persists neither summary nor history', () async {
    contributions.failure = DomainErrorCode.networkFailure;
    final original = Map<String, dynamic>.from(goals.documents['user-a/g']!);
    expect(
      (await add(goalId: 'g', amount: 50) as Failure).code,
      DomainErrorCode.networkFailure,
    );
    expect(goals.documents['user-a/g'], original);
    expect(goals.contributionDocuments, isEmpty);
  });
  test(
    'legacy entries move once to separate storage without being counted twice',
    () async {
      goals.seed(
        const SavingsGoal(
          id: 'g',
          ownerId: 'user-a',
          name: 'Goal',
          targetAmount: 100,
          savedAmount: 25,
        ),
        contributions: {
          'old': {'amount': 25},
        },
      );
      expect(
        (await progress('g') as Success<GoalProgress>).value.savedAmount,
        25,
      );
      await add(goalId: 'g', amount: 25);
      final first = (await progress('g') as Success<GoalProgress>).value;
      expect(first.savedAmount, 50);
      expect(first.contributions, hasLength(2));
      expect(
        goals.documents['user-a/g']!.containsKey('contributions'),
        isFalse,
      );
      expect(
        (await progress('g') as Success<GoalProgress>).value.savedAmount,
        50,
      );
      expect(contributions.writes, 1);
    },
  );
  test('calculator ignores a stale goal summary and has no accumulator', () {
    const stale = SavingsGoal(
      id: 'g',
      ownerId: 'user-a',
      name: 'Goal',
      targetAmount: 100,
      savedAmount: 999,
    );
    const calculator = SavingsProgressCalculator();
    expect(calculator.calculate(stale, []).savedAmount, 0);
    final entries = [
      const SavingsContribution(
        id: '1',
        goalId: 'g',
        ownerId: 'user-a',
        amount: 50,
      ),
    ];
    expect(calculator.calculate(stale, entries).progressPercent, 50);
    expect(calculator.calculate(stale, entries).progressPercent, 50);
    expect(calculateSavedAmount([]), 0);
    expect(calculateSavedAmount([25, 25]), 50);
    expect(calculateSavingsProgress(savedAmount: 100, targetAmount: 100), 100);
  });
  test(
    'total savings can exceed a single contribution limit or the goal target',
    () async {
      await add(goalId: 'g', amount: 1000000000);
      await add(goalId: 'g', amount: 1000000000);
      expect(
        (await progress('g') as Success<GoalProgress>).value.savedAmount,
        2000000000,
      );
    },
  );
  test(
    'progress rejects foreign or wrong-goal contribution records and stale session',
    () {
      expect(
        (progress.fromData(userA.id, goal, [
                  const SavingsContribution(
                    id: 'x',
                    goalId: 'g',
                    ownerId: 'user-b',
                    amount: 1,
                  ),
                ])
                as Failure)
            .code,
        DomainErrorCode.permissionDenied,
      );
      expect(
        (progress.fromData(userA.id, goal, [
                  const SavingsContribution(
                    id: 'x',
                    goalId: 'other',
                    ownerId: 'user-a',
                    amount: 1,
                  ),
                ])
                as Failure)
            .code,
        DomainErrorCode.invalidData,
      );
      auth.currentUser = userB;
      expect(
        (progress.fromData(userA.id, goal, []) as Failure).code,
        DomainErrorCode.unauthenticated,
      );
    },
  );
  test(
    'ledger decoding rejects decimal data or a summary that disagrees with entries',
    () {
      const codec = SavingsContributionCodec();
      final data = {
        'ownerId': userA.id,
        'goalId': 'g',
        'entries': {
          'c': {'amount': 50},
        },
        'totalAmount': 50,
      };
      expect(
        codec.decode(userA.id, 'g', data),
        isA<Success<ContributionLedger>>(),
      );
      expect(
        codec.decode(userA.id, 'g', {...data, 'totalAmount': 100}),
        isA<Failure<ContributionLedger>>(),
      );
      expect(
        codec.decode(userA.id, 'g', {
          ...data,
          'entries': {
            'c': {'amount': 0.5},
          },
        }),
        isA<Failure<ContributionLedger>>(),
      );
    },
  );
}
