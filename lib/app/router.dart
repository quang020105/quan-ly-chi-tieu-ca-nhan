import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_page.dart';
import '../features/categories/presentation/categories_page.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/profile/presentation/settings_page.dart';
import '../features/savings_goals/presentation/savings_goals_page.dart';
import '../features/savings_goals/presentation/savings_goal_detail_page.dart';
import '../features/transactions/presentation/transactions_page.dart';
import '../features/transactions/presentation/transaction_detail_page.dart';
import '../features/recurring_transactions/presentation/recurring_page.dart';
import '../features/budgets/presentation/budgets_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/reports/presentation/reports_page.dart';
import 'app_shell.dart';
import 'providers.dart';
import 'route_guard.dart';

// A test may start at its isolated feature; the production home is Dashboard.
final appHomePathProvider = Provider<String>((ref) => '/dashboard');

final routerProvider = Provider<GoRouter>((ref) {
  final home = ref.watch(appHomePathProvider);
  final refresh = _RouterRefresh();
  ref.listen(authStateProvider, (_, _) => refresh.refresh());
  final router = GoRouter(
    initialLocation: home,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      return authRedirect(
        path: state.uri.path,
        isLoading: auth.isLoading,
        hasError: auth.hasError,
        isSignedIn: auth.asData?.value != null,
        authenticatedLocation: home,
      );
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (_, _) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(
        path: '/session-error',
        builder: (_, _) => const _SessionErrorPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) =>
            const AuthPage(key: ValueKey('login'), mode: AuthFormMode.signIn),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const AuthPage(
          key: ValueKey('register'),
          mode: AuthFormMode.register,
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const AuthPage(
          key: ValueKey('reset'),
          mode: AuthFormMode.resetPassword,
        ),
      ),
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(path: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/reports', builder: (_, _) => const ReportsPage()),
          GoRoute(path: '/dashboard', builder: (_, _) => const DashboardPage()),
          GoRoute(path: '/budgets', builder: (_, _) => const BudgetsPage()),
          GoRoute(path: '/recurring', builder: (_, _) => const RecurringPage()),
          GoRoute(
            path: '/transactions',
            builder: (_, _) => const TransactionsPage(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    TransactionDetailPage(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/categories',
            builder: (_, _) => const CategoriesPage(),
          ),
          GoRoute(path: '/profile', builder: (_, _) => const ProfilePage()),
          GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
          GoRoute(
            path: '/savings-goals',
            builder: (_, _) => const SavingsGoalsPage(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    SavingsGoalDetailPage(id: state.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, _) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => context.go('/dashboard'),
          child: const Text('Về Dashboard'),
        ),
      ),
    ),
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _RouterRefresh extends ChangeNotifier {
  void refresh() => notifyListeners();
}

class _SessionErrorPage extends ConsumerWidget {
  const _SessionErrorPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Không thể xác định phiên đăng nhập.'),
          TextButton(
            onPressed: () => ref.invalidate(authStateProvider),
            child: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}
