import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import 'fake_budget_repository.dart';
import 'fake_recurring_repository.dart';
import 'fake_report_services.dart';
import 'fake_savings_contribution_repository.dart';
import 'fake_savings_goal_repository.dart';
import 'fake_transaction_repository.dart';
import 'fakes.dart';

/// Empty, test-only stores. All UI steps use real use cases and calculators,
/// including the recurring processor and the CSV/PDF generators.
class FullAppFixture {
  FullAppFixture({bool signedIn = false}) {
    auth = FakeAuthRepository(signedIn ? userA : null);
    categories = FakeCategoryRepository(auth);
    financial = FakeTransactionRepository(auth, categories, clock);
    recurring = FakeRecurringRepository(auth, categories, clock, financial);
    budgets = FakeBudgetRepository(auth, categories);
    goals = FakeSavingsGoalRepository(auth);
    contributions = FakeSavingsContributionRepository(goals);
  }
  final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
  late final FakeAuthRepository auth;
  late final FakeCategoryRepository categories;
  late final FakeTransactionRepository financial;
  late final FakeRecurringRepository recurring;
  late final FakeBudgetRepository budgets;
  late final FakeSavingsGoalRepository goals;
  late final FakeSavingsContributionRepository contributions;
  final artifacts = FakeReportArtifactRepository();
  final shares = FakeReportFileActions();
  int _request = 0;

  ProviderContainer createContainer() => ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository(auth)),
      categoryRepositoryProvider.overrideWithValue(categories),
      transactionRepositoryProvider.overrideWithValue(financial),
      transactionClockProvider.overrideWithValue(clock),
      transactionRequestIdProvider.overrideWithValue(
        () => 'demo-${_request++}',
      ),
      recurringScheduleRepositoryProvider.overrideWithValue(recurring),
      recurringOccurrenceRepositoryProvider.overrideWithValue(recurring),
      budgetRepositoryProvider.overrideWithValue(budgets),
      savingsGoalRepositoryProvider.overrideWithValue(goals),
      savingsContributionRepositoryProvider.overrideWithValue(contributions),
      savingsClockProvider.overrideWithValue(clock),
      reportArtifactRepositoryProvider.overrideWithValue(artifacts),
      reportFileActionsProvider.overrideWithValue(shares),
    ],
  );

  Future<void> close() => Future.wait([
    auth.changes.close(),
    categories.changes.close(),
    financial.changes.close(),
    recurring.changes.close(),
    budgets.changes.close(),
    goals.changes.close(),
  ]);
}
