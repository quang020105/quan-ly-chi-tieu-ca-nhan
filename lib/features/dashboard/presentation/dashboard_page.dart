import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../../transactions/presentation/transaction_load_error.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_providers.dart';
import 'dashboard_filter_panel.dart';
import 'dashboard_summary_view.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  DashboardFilterInput filter = const DashboardFilterInput();
  int resetVersion = 0;
  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.asData?.value?.id != next.asData?.value?.id) {
        setState(() {
          filter = const DashboardFilterInput();
          resetVersion++;
        });
      }
    });
    final provider = dashboardProvider(filter);
    final result = ref.watch(provider);
    final clock = ref.watch(transactionClockProvider);
    final today = clock.today();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            AppSectionHeader(
              title: 'Dashboard thống kê',
              subtitle: 'Theo dõi Thu, Chi và các khoản chênh lệch của bạn.',
              pageTitle: true,
              action: IconButton.filledTonal(
                tooltip: 'Làm mới Dashboard',
                onPressed: () => ref.invalidate(provider),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            AppCard(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final panel = DashboardFilterPanel(
                    key: ValueKey('$resetVersion-${today.year}-${today.month}'),
                    input: filter,
                    clock: clock,
                    onChanged: (value) => setState(() => filter = value),
                  );
                  final reset = TextButton(
                    onPressed: () => setState(() {
                      filter = const DashboardFilterInput();
                      resetVersion++;
                    }),
                    child: const Text('Tháng hiện tại'),
                  );
                  if (constraints.maxWidth >= 860) {
                    return Row(
                      children: [
                        Expanded(child: panel),
                        const SizedBox(width: AppSpacing.lg),
                        reset,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      panel,
                      Align(alignment: Alignment.centerLeft, child: reset),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            result.when(
              skipLoadingOnReload: false,
              skipLoadingOnRefresh: false,
              loading: () =>
                  const AppCard(child: Center(child: AppLoadingState())),
              error: (_, _) =>
                  TransactionLoadError(onRetry: () => ref.invalidate(provider)),
              data: (value) {
                if (value is Failure<DashboardSummary>) {
                  return TransactionLoadError(
                    error: value.code,
                    onRetry: () => ref.invalidate(provider),
                  );
                }
                return DashboardSummaryView(
                  summary: (value as Success<DashboardSummary>).value,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
