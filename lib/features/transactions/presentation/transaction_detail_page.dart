import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/financial_transaction.dart';
import 'transaction_controller.dart';
import 'transaction_dialogs.dart';
import 'transaction_formatting.dart';
import 'transaction_load_error.dart';
import 'transaction_providers.dart';

class TransactionDetailPage extends ConsumerWidget {
  const TransactionDetailPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transaction = ref.watch(transactionProvider(id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/transactions'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Danh sách giao dịch'),
          ),
        ),
        Expanded(
          child: transaction.when(
            skipLoadingOnReload: false,
            skipLoadingOnRefresh: false,
            loading: () => const Center(child: AppLoadingState()),
            error: (_, _) => TransactionLoadError(
              onRetry: () => ref.invalidate(transactionProvider(id)),
            ),
            data: (result) {
              if (result is Failure<FinancialTransaction>) {
                return TransactionLoadError(
                  error: result.code,
                  onRetry: () => ref.invalidate(transactionProvider(id)),
                );
              }
              final item = (result as Success<FinancialTransaction>).value;
              return _TransactionDetail(
                item: item,
                onDelete: () async {
                  final deleted = await confirmTransactionDeletion(
                    context,
                    ref,
                    item,
                  );
                  if (context.mounted && deleted) context.go('/transactions');
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TransactionDetail extends ConsumerWidget {
  const _TransactionDetail({required this.item, required this.onDelete});
  final FinancialTransaction item;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operation = ref.watch(transactionDeleteControllerProvider);
    final draft = item.draft;
    return FormPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppIconTile(
            draft.type == TransactionType.income
                ? Icons.south_west_rounded
                : Icons.north_east_rounded,
            color: draft.type == TransactionType.income
                ? AppColors.successText
                : AppColors.error,
            background: draft.type == TransactionType.income
                ? AppColors.successTint
                : AppColors.expenseTint,
            size: 56,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            '${transactionTypeLabel(draft.type)} · ${formatTransactionVnd(draft.amount)}',
            style: AppTextStyles.amount(
              context,
              color: draft.type == TransactionType.income
                  ? AppColors.successText
                  : AppColors.error,
            ),
          ),
          const SizedBox(height: 24),
          Text('Danh mục: ${draft.categoryName}'),
          const SizedBox(height: 12),
          Text(
            'Ngày giao dịch: ${formatTransactionDate(draft.transactionDate)}',
          ),
          const SizedBox(height: 12),
          const Text('Ghi chú'),
          SelectableText(draft.note.isEmpty ? 'Không có ghi chú' : draft.note),
          if (operation.error != null) ErrorNotice(operation.error!),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: operation.isRunning
                ? null
                : () => showTransactionEditor(context, ref, initial: item),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Sửa giao dịch'),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: operation.isRunning ? null : onDelete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Xóa giao dịch'),
          ),
        ],
      ),
    );
  }
}
