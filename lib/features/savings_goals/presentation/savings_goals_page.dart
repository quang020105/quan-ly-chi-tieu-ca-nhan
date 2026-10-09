import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/savings_goal.dart';
import 'savings_goal_controller.dart';
import 'savings_goal_dialogs.dart';
import 'savings_goal_formatting.dart';
import 'savings_goal_load_error.dart';
import 'savings_goal_progress.dart';
import 'savings_goal_providers.dart';

class SavingsGoalsPage extends ConsumerWidget {
  const SavingsGoalsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(savingsGoalsProvider);
    final operation = ref.watch(savingsGoalControllerProvider);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppSectionHeader(
                        title: 'Mục tiêu tiết kiệm',
                        subtitle:
                            'Theo dõi số tiền đã đạt và tiến độ của từng mục tiêu.',
                        pageTitle: true,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('goal-add'),
                        onPressed: operation.isRunning
                            ? null
                            : () => showGoalEditor(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Tạo mục tiêu'),
                      ),
                      if (operation.error != null)
                        ErrorNotice(operation.error!),
                    ],
                  ),
                ),
              ),
              if (operation.isRunning)
                const SliverToBoxAdapter(child: LinearProgressIndicator()),
              goals.when(
                skipLoadingOnReload: false,
                skipLoadingOnRefresh: false,
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: AppLoadingState()),
                ),
                error: (_, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: SavingsGoalLoadError(
                    onRetry: () => ref.invalidate(savingsGoalsProvider),
                  ),
                ),
                data: (result) {
                  if (result is Failure<List<SavingsGoal>>) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: SavingsGoalLoadError(
                        error: result.code,
                        onRetry: () => ref.invalidate(savingsGoalsProvider),
                      ),
                    );
                  }
                  return _GoalList(
                    goals: (result as Success<List<SavingsGoal>>).value,
                    isBusy: operation.isRunning,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalList extends ConsumerWidget {
  const _GoalList({required this.goals, required this.isBusy});
  final List<SavingsGoal> goals;
  final bool isBusy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (goals.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: AppEmptyState(
            message: 'Chưa có mục tiêu tiết kiệm.',
            icon: Icons.savings_outlined,
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
      sliver: SliverList.builder(
        itemCount: goals.length,
        itemBuilder: (context, index) {
          final goal = goals[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppIconTile(Icons.savings_outlined),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          goal.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    formatGoalDeadline(goal.deadline),
                    style: AppTextStyles.secondary(context),
                  ),
                  const SizedBox(height: 16),
                  SavingsGoalProgress(goal: goal),
                  const SizedBox(height: AppSpacing.lg),
                  const Divider(),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => context.push(
                          '/savings-goals/${Uri.encodeComponent(goal.id)}',
                        ),
                        child: const Text('Xem chi tiết'),
                      ),
                      IconButton(
                        tooltip: 'Sửa mục tiêu',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: isBusy
                            ? null
                            : () => showGoalEditor(context, ref, goal),
                      ),
                      IconButton(
                        tooltip: 'Xóa mục tiêu',
                        color: AppColors.error,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: isBusy
                            ? null
                            : () => confirmGoalDeletion(context, ref, goal),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
