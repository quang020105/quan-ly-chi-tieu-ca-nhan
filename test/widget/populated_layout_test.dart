import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_card.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_progress.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import '../support/full_app_fixture.dart';

void main() {
  for (final size in [const Size(320, 740), const Size(1280, 900)]) {
    testWidgets(
      'populated financial cards fit ${size.width.toInt()}px with large text and long names',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final fixture = FullAppFixture(signedIn: true);
        final container = fixture.createContainer();
        addTearDown(() async {
          container.dispose();
          await fixture.close();
        });
        const category = Category(
          id: 'family',
          ownerId: 'user-a',
          name: 'Chi phí sinh hoạt và chăm sóc gia đình trong tháng',
          type: CategoryType.expense,
        );
        fixture.categories.records.add(category);
        fixture.financial.seed(
          'user-a',
          'large-expense',
          TransactionDraft(
            type: TransactionType.expense,
            amount: 1000000000,
            categoryId: category.id,
            categoryName: category.name,
            transactionDate: fixture.clock.today(),
            note: 'Khoản chi có số tiền lớn để kiểm tra bố cục và cỡ chữ.',
          ),
        );
        fixture.budgets.seed(
          Budget(
            id: 'family-budget',
            ownerId: 'user-a',
            draft: BudgetDraft(
              period: const BudgetPeriod(month: 10, year: 2026),
              selection: const BudgetScopeSelection(
                scope: BudgetScope.category,
                categoryId: 'family',
              ),
              categoryName: category.name,
              limitAmount: 1000000000,
            ),
          ),
        );
        fixture.goals.seed(
          const SavingsGoal(
            id: 'family-goal',
            ownerId: 'user-a',
            name:
                'Quỹ tiết kiệm dài hạn cho gia đình và những kế hoạch sắp tới',
            targetAmount: 1000000000,
            savedAmount: 500000000,
          ),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const PersonalExpenseApp(),
          ),
        );
        await tester.pumpAndSettle();
        for (final route in [
          '/dashboard',
          '/transactions',
          '/budgets',
          '/savings-goals',
          '/settings',
        ]) {
          container.read(routerProvider).go(route);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: route);
          expect(find.byType(NavigationDestination), findsNWidgets(5));
          if (route == '/budgets') {
            final card = tester.widget<BudgetCard>(find.byType(BudgetCard));
            expect(card.progress.spent, 1000000000);
            expect(card.progress.status, BudgetStatus.exhausted);
            expect(card.progress.usagePercentage, 100);
          }
          if (route == '/savings-goals') {
            final view = tester.widget<SavingsGoalProgress>(
              find.byType(SavingsGoalProgress),
            );
            expect(view.goal.savedAmount, 500000000);
            expect(find.text('50%'), findsOneWidget);
          }
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -500),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$route after scrolling',
          );
        }
      },
    );
  }
}
