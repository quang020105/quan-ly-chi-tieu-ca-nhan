import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/errors/domain_result.dart';
import '../core/errors/error_message.dart';
import '../core/presentation/app_ui.dart';
import '../features/auth/presentation/auth_controller.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, required this.path});
  final Widget child;
  final String path;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(authControllerProvider.notifier).signOut();
    if (context.mounted && result is Failure<void>) {
      ScaffoldMessenger.of(context).showSnackBar(
        appSnackBar(errorMessage(result.code), tone: AppNoticeTone.error),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operation = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(
        leading: _parentPath != null
            ? BackButton(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(_parentPath!);
                  }
                },
              )
            : null,
        title: Row(
          children: [
            if (MediaQuery.sizeOf(context).width >= 600) ...[
              const AppIconTile(
                Icons.account_balance_wallet_outlined,
                size: 36,
              ),
              const SizedBox(width: AppSpacing.md),
            ],
            Expanded(
              child: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Xuất báo cáo',
            onPressed: () => context.push('/reports'),
            icon: const Icon(Icons.file_download_outlined),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: operation.isRunning
                ? null
                : () => _signOut(context, ref),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(child: child),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) => context.go(
            const [
              '/dashboard',
              '/transactions',
              '/budgets',
              '/savings-goals',
              '/settings',
            ][index],
          ),
          destinations: const [
            NavigationDestination(
              key: Key('nav-dashboard'),
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            NavigationDestination(
              key: Key('nav-transactions'),
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Giao dịch',
            ),
            NavigationDestination(
              key: Key('nav-budgets'),
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Ngân sách',
            ),
            NavigationDestination(
              key: Key('nav-savings'),
              icon: Icon(Icons.savings_outlined),
              selectedIcon: Icon(Icons.savings),
              label: 'Tiết kiệm',
            ),
            NavigationDestination(
              key: Key('nav-settings'),
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Cài đặt',
            ),
          ],
        ),
      ),
    );
  }

  int get _selectedIndex {
    if (path.startsWith('/dashboard')) return 0;
    if (path.startsWith('/budgets')) return 2;
    if (path.startsWith('/transactions') || path.startsWith('/recurring')) {
      return 1;
    }
    if (path.startsWith('/savings-goals')) return 3;
    return 4;
  }

  String get _title {
    if (path.startsWith('/dashboard')) return 'Dashboard';
    if (path.startsWith('/transactions')) return 'Giao dịch';
    if (path.startsWith('/recurring')) return 'Giao dịch định kỳ';
    if (path.startsWith('/budgets')) return 'Ngân sách';
    if (path.startsWith('/savings-goals')) return 'Tiết kiệm';
    if (path.startsWith('/categories')) return 'Danh mục';
    if (path.startsWith('/profile')) return 'Hồ sơ';
    if (path.startsWith('/reports')) return 'Báo cáo';
    return 'Cài đặt';
  }

  String? get _parentPath {
    if (path == '/categories' || path == '/profile' || path == '/reports') {
      return '/settings';
    }
    if (path == '/recurring' || path.startsWith('/transactions/')) {
      return '/transactions';
    }
    if (path.startsWith('/savings-goals/')) return '/savings-goals';
    return null;
  }
}
