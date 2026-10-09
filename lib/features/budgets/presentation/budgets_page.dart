import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../../transactions/presentation/transaction_load_error.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/budget.dart';
import 'budget_card.dart';
import 'budget_controller.dart';
import 'budget_form.dart';
import 'budget_providers.dart';

class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});
  void _refresh(WidgetRef ref) {
    ref.invalidate(budgetsProvider);
    ref.invalidate(financialTransactionsSnapshotProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(budgetProgressProvider);
    final operation = ref.watch(budgetMutationControllerProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSectionHeader(
                    title: 'Ngân sách của bạn',
                    pageTitle: true,
                    action: IconButton.filledTonal(
                      tooltip: 'Làm mới ngân sách',
                      onPressed: () => _refresh(ref),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const Key('budget-add'),
                      onPressed: operation.isRunning
                          ? null
                          : () => _edit(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('Lập ngân sách'),
                    ),
                  ),
                  if (operation.error != null) ErrorNotice(operation.error!),
                ],
              ),
            ),
            if (operation.isRunning) const LinearProgressIndicator(),
            Expanded(
              child: progress.when(
                skipLoadingOnRefresh: false,
                skipLoadingOnReload: false,
                loading: () => const Center(child: AppLoadingState()),
                error: (_, _) =>
                    TransactionLoadError(onRetry: () => _refresh(ref)),
                data: (result) {
                  if (result is Failure<List<BudgetProgress>>) {
                    return TransactionLoadError(
                      error: result.code,
                      onRetry: () => _refresh(ref),
                    );
                  }
                  final items = (result as Success<List<BudgetProgress>>).value;
                  if (items.isEmpty) {
                    return const Center(
                      child: AppEmptyState(
                        message: 'Chưa có ngân sách.',
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (context, index) => BudgetCard(
                      key: ValueKey(items[index].budget.id),
                      progress: items[index],
                      onEdit: operation.isRunning
                          ? null
                          : () => _edit(context, ref, items[index].budget),
                      onDelete: operation.isRunning
                          ? null
                          : () => _delete(context, ref, items[index].budget),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    Budget? initial,
  ]) async {
    final uid = ref.read(authRepositoryProvider).currentUser?.id;
    if (uid == null) return;
    ref.read(budgetMutationControllerProvider.notifier).clearError();
    final id = initial?.id ?? ref.read(transactionRequestIdProvider)();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BudgetEditor(uid: uid, id: id, initial: initial),
    );
    if (context.mounted && saved == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã lưu ngân sách.'));
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Budget budget,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          ref.listen(authStateProvider, (_, next) {
            if (context.mounted && next.asData?.value?.id != budget.ownerId) {
              closeSessionModal(context);
            }
          });
          return AlertDialog(
            title: const Text('Xóa ngân sách?'),
            content: const Text(
              'Các giao dịch đã ghi nhận vẫn được giữ trong lịch sử.',
            ),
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
    if (context.mounted && confirmed == true) {
      if (ref.read(authRepositoryProvider).currentUser?.id != budget.ownerId) {
        return;
      }
      await ref
          .read(budgetMutationControllerProvider.notifier)
          .delete(budget.id);
    }
  }
}

class _BudgetEditor extends ConsumerWidget {
  const _BudgetEditor({required this.uid, required this.id, this.initial});
  final String uid, id;
  final Budget? initial;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateProvider, (_, next) {
      if (context.mounted && next.asData?.value?.id != uid) {
        closeSessionModal(context);
      }
    });
    final operation = ref.watch(budgetMutationControllerProvider);
    return PopScope(
      canPop: !operation.isRunning,
      child: AlertDialog(
        title: Text(initial == null ? 'Lập ngân sách' : 'Sửa ngân sách'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 460,
            child: ref
                .watch(categoriesProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => TransactionLoadError(
                    onRetry: () => ref.invalidate(categoriesProvider),
                  ),
                  data: (result) {
                    if (result is Failure<List<Category>>) {
                      return TransactionLoadError(
                        error: result.code,
                        onRetry: () => ref.invalidate(categoriesProvider),
                      );
                    }
                    return BudgetForm(
                      initial: initial,
                      clock: ref.watch(transactionClockProvider),
                      categories: (result as Success<List<Category>>).value,
                      isSaving: operation.isRunning,
                      error: operation.error,
                      onCancel: () => Navigator.pop(context, false),
                      onSubmit: (input) async {
                        if (ref.read(authRepositoryProvider).currentUser?.id !=
                            uid) {
                          return;
                        }
                        final saved = await ref
                            .read(budgetMutationControllerProvider.notifier)
                            .save(id, input, isUpdate: initial != null);
                        if (context.mounted && saved is Success<void>) {
                          Navigator.pop(context, true);
                        }
                      },
                    );
                  },
                ),
          ),
        ),
      ),
    );
  }
}
