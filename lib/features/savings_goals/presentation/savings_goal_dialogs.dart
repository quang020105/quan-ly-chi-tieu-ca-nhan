import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/savings_goal.dart';
import 'savings_goal_controller.dart';
import 'savings_goal_form.dart';
import 'savings_goal_providers.dart';

Future<void> showGoalEditor(
  BuildContext context,
  WidgetRef ref, [
  SavingsGoal? goal,
]) async {
  final ownerId = ref.read(authRepositoryProvider).currentUser?.id;
  if (ownerId == null) return;
  ref.read(savingsGoalControllerProvider.notifier).clearError();
  final requestId = const Uuid().v4();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _GoalEditorDialog(goal: goal, ownerId: ownerId, requestId: requestId),
  );
  if (context.mounted && saved == true) {
    ScaffoldMessenger.of(context).showSnackBar(appSnackBar('Đã lưu mục tiêu.'));
  }
}

/// Returns true only after an acknowledged atomic delete.
Future<bool> confirmGoalDeletion(
  BuildContext context,
  WidgetRef ref,
  SavingsGoal goal,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => Consumer(
      builder: (context, dialogRef, _) {
        _closeOnSessionChange(context, dialogRef, goal.ownerId);
        return AlertDialog(
          title: const Text('Xóa mục tiêu?'),
          content: Text('Xóa “${goal.name}” và các đóng góp liên quan?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xóa'),
            ),
          ],
        );
      },
    ),
  );
  if (!context.mounted || confirmed != true) return false;
  if (ref.read(authRepositoryProvider).currentUser?.id != goal.ownerId) {
    return false;
  }
  final result = await ref
      .read(savingsGoalControllerProvider.notifier)
      .delete(goal.id);
  if (!context.mounted) return false;
  if (result is Success<void>) {
    ScaffoldMessenger.of(context).showSnackBar(appSnackBar('Đã xóa mục tiêu.'));
    return true;
  }
  return false;
}

void _closeOnSessionChange(
  BuildContext context,
  WidgetRef ref,
  String ownerId,
) {
  ref.listen(authStateProvider.select((value) => value.asData?.value?.id), (
    _,
    uid,
  ) {
    if (context.mounted && uid != ownerId) {
      closeSessionModal(context);
    }
  });
}

class _GoalEditorDialog extends ConsumerWidget {
  const _GoalEditorDialog({
    this.goal,
    required this.ownerId,
    required this.requestId,
  });
  final SavingsGoal? goal;
  final String ownerId;
  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _closeOnSessionChange(context, ref, ownerId);
    final operation = ref.watch(savingsGoalControllerProvider);
    return PopScope(
      canPop: !operation.isRunning,
      child: AlertDialog(
        title: Text(goal == null ? 'Tạo mục tiêu' : 'Sửa mục tiêu'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 440,
            child: SavingsGoalForm(
              clock: ref.watch(savingsClockProvider),
              initial: goal,
              isSaving: operation.isRunning,
              error: operation.error,
              onCancel: () => Navigator.pop(context),
              onSubmit: (name, target, deadline) async {
                if (ref.read(authRepositoryProvider).currentUser?.id !=
                    ownerId) {
                  return;
                }
                final controller = ref.read(
                  savingsGoalControllerProvider.notifier,
                );
                final DomainResult<void> result;
                if (goal == null) {
                  result = await controller.create(
                    requestId: requestId,
                    name: name,
                    targetAmount: target,
                    deadline: deadline,
                  );
                } else {
                  result = await controller.update(
                    id: goal!.id,
                    name: name,
                    targetAmount: target,
                    deadline: deadline,
                  );
                }
                if (context.mounted && result is Success<void>) {
                  Navigator.pop(context, true);
                }
              },
            ),
          ),
        ),
      ),
    );
  }
}
