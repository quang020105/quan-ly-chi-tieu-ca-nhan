import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_card.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_formatting.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import '../support/fakes.dart';
import '../support/fake_budget_repository.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_runner.dart';

const budget = Budget(
  id: 'b',
  ownerId: 'user-a',
  draft: BudgetDraft(
    period: BudgetPeriod(month: 10, year: 2026),
    selection: BudgetScopeSelection(scope: BudgetScope.allExpenses),
    limitAmount: 1000000,
  ),
);
void main() {
  for (final spent in [799999, 800000, 999999, 1000000, 1000001]) {
    testWidgets('card shows exact values, status and warning at spent $spent', (
      tester,
    ) async {
      final status = calculateBudgetStatus(1000000, spent);
      final progress = BudgetProgress(
        budget: budget,
        spent: spent,
        remaining: calculateRemaining(1000000, spent),
        usagePercentage: calculateUsagePercentage(1000000, spent),
        status: status,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BudgetCard(progress: progress, onEdit: null, onDelete: null),
          ),
        ),
      );
      expect(find.text('Đã chi: ${formatBudgetVnd(spent)}'), findsOneWidget);
      expect(
        find.text('Còn lại: ${formatBudgetVnd(1000000 - spent)}'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Sử dụng: ${formatBudgetPercentage(progress.usagePercentage)}',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Trạng thái: ${budgetStatusLabel(status)}'),
        findsOneWidget,
      );
      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, (spent / 1000000).clamp(0.0, 1.0));
      if (status == BudgetStatus.normal) {
        expect(
          find.textContaining('bạn vẫn có thể ghi thêm Chi'),
          findsNothing,
        );
      } else {
        expect(
          find.textContaining('bạn vẫn có thể ghi thêm Chi'),
          findsOneWidget,
        );
      }
    });
  }
  Future<
    ({
      ProviderContainer container,
      FakeAuthRepository auth,
      FakeCategoryRepository categories,
      FakeBudgetRepository budgets,
      FakeTransactionRepository financial,
      FixedClock clock,
    })
  >
  setup(WidgetTester tester, {bool seedBudget = false}) async {
    final auth = FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth)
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
          name: 'Salary',
          type: CategoryType.income,
        ),
      ]);
    final budgets = FakeBudgetRepository(auth, categories);
    if (seedBudget) budgets.seed(budget);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    final financial = FakeTransactionRepository(auth, categories, clock);
    financial.seed(
      'user-a',
      'e1',
      TransactionDraft(
        type: TransactionType.expense,
        amount: 800000,
        categoryId: 'e',
        categoryName: 'Điện',
        transactionDate: clock.today(),
        note: '',
      ),
    );
    financial.seed(
      'user-a',
      'i1',
      TransactionDraft(
        type: TransactionType.income,
        amount: 500000,
        categoryId: 'i',
        categoryName: 'Salary',
        transactionDate: clock.today(),
        note: '',
      ),
    );
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        budgetRepositoryProvider.overrideWithValue(budgets),
        transactionRepositoryProvider.overrideWithValue(financial),
        transactionClockProvider.overrideWithValue(clock),
        transactionRequestIdProvider.overrideWithValue(() => 'b'),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await categories.changes.close();
      await budgets.changes.close();
      await financial.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/budgets');
    await tester.pumpAndSettle();
    return (
      container: container,
      auth: auth,
      categories: categories,
      budgets: budgets,
      financial: financial,
      clock: clock,
    );
  }

  testWidgets(
    'form required validation, save failure/retry, edit, delete and budget card',
    (tester) async {
      final env = await setup(tester);
      expect(find.text('Chưa có ngân sách.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('budget-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng chọn phạm vi ngân sách.'), findsOneWidget);
      expect(find.text('Vui lòng nhập hạn mức ngân sách.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('budget-month')), '13');
      await tester.enterText(find.byKey(const Key('budget-year')), 'invalid');
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();
      expect(find.text('Tháng/năm ngân sách không hợp lệ.'), findsWidgets);
      await tester.enterText(find.byKey(const Key('budget-month')), '10');
      await tester.enterText(find.byKey(const Key('budget-year')), '2026');
      await tester.tap(find.byKey(const Key('budget-scope')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tất cả Chi').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('budget-limit')), '1000000');
      env.budgets.failure = DomainErrorCode.networkFailure;
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();
      expect(env.budgets.records, isEmpty);
      expect(find.text('Đã lưu ngân sách.'), findsNothing);
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsWidgets);
      env.budgets.failure = null;
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();
      expect(find.text('Trạng thái: Gần hạn mức'), findsOneWidget);
      expect(find.text('Sử dụng: 80%'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Sửa ngân sách'));
      await tester.pumpAndSettle();
      // The new floating feedback can cover actions at the bottom of a card.
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sửa ngân sách'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('budget-limit')), '500000');
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();
      expect(find.text('Sử dụng: 160%'), findsOneWidget);
      expect(find.text('Trạng thái: Vượt hạn mức'), findsOneWidget);
      expect(find.text('Còn lại: ${formatBudgetVnd(-300000)}'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Xóa ngân sách'));
      await tester.pumpAndSettle();
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Xóa ngân sách'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có ngân sách.'), findsOneWidget);
      expect(env.financial.documents.length, 2);
    },
  );
  testWidgets('category form lists expense only and requires category', (
    tester,
  ) async {
    final env = await setup(tester);
    await tester.tap(find.byKey(const Key('budget-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-scope')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Một danh mục Chi').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('budget-limit')), '1000000');
    await tester.ensureVisible(find.byKey(const Key('budget-save')));
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng chọn danh mục Chi.'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsNothing);
    await tester.tap(find.text('Điện').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('budget-save')));
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();
    expect(env.budgets.records.values.single.draft.selection.categoryId, 'e');
    expect(find.text('Sử dụng: 80%'), findsOneWidget);
  });
  testWidgets(
    'reload reflects transaction edit/delete and errors remain errors',
    (tester) async {
      final env = await setup(tester, seedBudget: true);
      expect(find.text('Sử dụng: 80%'), findsOneWidget);
      await UpdateTransactionUseCase(
        env.financial,
        env.categories,
        env.auth,
        env.clock,
      )(
        'e1',
        const TransactionInput(
          type: 'expense',
          amount: 1000000,
          categoryId: 'e',
          transactionDate: '2026-10-08',
        ),
      );
      await tester.tap(find.byTooltip('Làm mới ngân sách'));
      await tester.pumpAndSettle();
      expect(find.text('Sử dụng: 100%'), findsOneWidget);
      expect(find.text('Trạng thái: Đã dùng hết'), findsOneWidget);
      await DeleteTransactionUseCase(env.financial, env.auth)('e1');
      await tester.tap(find.byTooltip('Làm mới ngân sách'));
      await tester.pumpAndSettle();
      expect(find.text('Sử dụng: 0%'), findsOneWidget);
      env.financial.failure = DomainErrorCode.networkFailure;
      await tester.tap(find.byTooltip('Làm mới ngân sách'));
      await tester.pumpAndSettle();
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.text('Chưa có ngân sách.'), findsNothing);
      expect(find.text('Sử dụng: 0%'), findsNothing);
    },
  );
  testWidgets('session change clears previous budgets and spent values', (
    tester,
  ) async {
    final env = await setup(tester, seedBudget: true);
    expect(find.text('Sử dụng: 80%'), findsOneWidget);
    env.auth.setUser(userB);
    await tester.pumpAndSettle();
    expect(find.text('Sử dụng: 80%'), findsNothing);
    expect(find.text('Chưa có ngân sách.'), findsOneWidget);
    env.auth.setUser(null);
    await tester.pumpAndSettle();
    expect(
      env.container
          .read(routerProvider)
          .routeInformationProvider
          .value
          .uri
          .path,
      '/login',
    );
  });
}
