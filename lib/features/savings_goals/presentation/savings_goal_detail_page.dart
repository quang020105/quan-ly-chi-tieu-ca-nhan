import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_contribution.dart';
import 'contribution_section.dart';
import 'savings_goal_controller.dart';
import 'savings_goal_dialogs.dart';
import 'savings_goal_formatting.dart';
import 'savings_goal_load_error.dart';
import 'savings_goal_progress.dart';
import 'savings_goal_providers.dart';

class SavingsGoalDetailPage extends ConsumerWidget {
  const SavingsGoalDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(goalProgressProvider(id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/savings-goals'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Danh sách mục tiêu'),
          ),
        ),
        Expanded(
          child: goal.when(
            skipLoadingOnReload: false,
            skipLoadingOnRefresh: false,
            loading: () => const Center(child: AppLoadingState()),
            error: (_, _) => SavingsGoalLoadError(onRetry: () => _retry(ref)),
            data: (result) {
              if (result is Failure<GoalProgress>) {
                return SavingsGoalLoadError(
                  error: result.code,
                  onRetry: () => _retry(ref),
                );
              }
              final progress = (result as Success<GoalProgress>).value;
              final source =
                  ref.watch(savingsGoalProvider(id)).asData!.value
                      as Success<SavingsGoal>;
              final original = source.value;
              final goal = SavingsGoal(
                id: original.id,
                ownerId: original.ownerId,
                name: original.name,
                targetAmount: original.targetAmount,
                savedAmount: progress.savedAmount,
                deadline: original.deadline,
              );
              return _GoalDetail(
                key: ValueKey('${goal.ownerId}/${goal.id}'),
                goal: goal,
                progress: progress,
                onDelete: () async {
                  final deleted = await confirmGoalDeletion(context, ref, goal);
                  if (context.mounted && deleted) {
                    context.go('/savings-goals');
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _retry(WidgetRef ref) {
    ref.invalidate(savingsGoalProvider(id));
    ref.invalidate(goalContributionsProvider(id));
  }
}

class _GoalDetail extends ConsumerWidget {
  const _GoalDetail({
    super.key,
    required this.goal,
    required this.progress,
    required this.onDelete,
  });
  final SavingsGoal goal;
  final GoalProgress progress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operation = ref.watch(savingsGoalControllerProvider);
    return FormPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppIconTile(Icons.savings_outlined, size: 56),
          const SizedBox(height: AppSpacing.lg),
          AppSectionHeader(title: goal.name, pageTitle: true),
          const SizedBox(height: 24),
          Text(
            'Số tiền đích: ${formatGoalVnd(goal.targetAmount)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Text(
            'Thời hạn: ${formatGoalDeadline(goal.deadline)}',
            style: AppTextStyles.secondary(context),
          ),
          const SizedBox(height: 24),
          SavingsGoalProgress(goal: goal),
          if (operation.error != null) ErrorNotice(operation.error!),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: operation.isRunning
                ? null
                : () => showGoalEditor(context, ref, goal),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Sửa mục tiêu'),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: operation.isRunning ? null : onDelete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Xóa mục tiêu'),
          ),
          ContributionSection(
            key: ValueKey('${goal.ownerId}/${goal.id}'),
            goalId: goal.id,
            contributions: progress.contributions,
          ),
        ],
      ),
    );
  }
}
