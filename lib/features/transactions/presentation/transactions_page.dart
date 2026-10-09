import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/widgets.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/presentation/app_ui.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_filter.dart';
import 'transaction_filter_bar.dart';
import 'transaction_search_providers.dart';
import 'transaction_controller.dart';
import 'transaction_dialogs.dart';
import 'transaction_formatting.dart';
import 'transaction_load_error.dart';
import '../../recurring_transactions/presentation/recurring_controller.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});
  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  TransactionFilterInput filter = const TransactionFilterInput();
  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.asData?.value?.id != next.asData?.value?.id) {
        setState(() => filter = const TransactionFilterInput());
      }
    });
    final search = transactionSearchProvider(filter);
    final transactions = ref.watch(search);
    final operation = ref.watch(transactionDeleteControllerProvider);
    final processing = ref.watch(recurringProcessingControllerProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSectionHeader(
                      title: 'Giao dịch của bạn',
                      subtitle:
                          'Các khoản Thu và Chi, được sắp xếp trong một nơi.',
                      pageTitle: true,
                      action: IconButton.filledTonal(
                        tooltip: 'Làm mới giao dịch',
                        onPressed: () async {
                          await ref
                              .read(
                                recurringProcessingControllerProvider.notifier,
                              )
                              .run();
                          if (!context.mounted) return;
                          ref.invalidate(search);
                        },
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('transaction-add-income'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.successText,
                          ),
                          onPressed: operation.isRunning
                              ? null
                              : () => showTransactionEditor(
                                  context,
                                  ref,
                                  type: TransactionType.income,
                                ),
                          icon: const Icon(Icons.south_west),
                          label: const Text('Thêm Thu'),
                        ),
                        FilledButton.icon(
                          key: const Key('transaction-add-expense'),
                          onPressed: operation.isRunning
                              ? null
                              : () => showTransactionEditor(
                                  context,
                                  ref,
                                  type: TransactionType.expense,
                                ),
                          icon: const Icon(Icons.north_east),
                          label: const Text('Thêm Chi'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/recurring'),
                          icon: const Icon(Icons.repeat),
                          label: const Text('Định kỳ'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/categories'),
                          icon: const Icon(Icons.category_outlined),
                          label: const Text('Danh mục'),
                        ),
                      ],
                    ),
                    if (operation.error != null) ErrorNotice(operation.error!),
                    if (processing.error != null)
                      ErrorNotice(processing.error!),
                    const SizedBox(height: AppSpacing.xxl),
                    TransactionFilterBar(
                      key: ValueKey(
                        ref.watch(authStateProvider).asData?.value?.id,
                      ),
                      input: filter,
                      onChanged: (value) => setState(() => filter = value),
                    ),
                  ],
                ),
              ),
            ),
            if (operation.isRunning)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            transactions.when(
              skipLoadingOnReload: false,
              skipLoadingOnRefresh: false,
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: AppLoadingState()),
              ),
              error: (_, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: TransactionLoadError(
                  onRetry: () => ref.invalidate(search),
                ),
              ),
              data: (result) {
                if (result is Failure<List<FinancialTransaction>>) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: TransactionLoadError(
                      error: result.code,
                      onRetry: () => ref.invalidate(search),
                    ),
                  );
                }
                return _TransactionList(
                  items: (result as Success<List<FinancialTransaction>>).value,
                  isBusy: operation.isRunning,
                  isFiltered: filter != const TransactionFilterInput(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionList extends ConsumerWidget {
  const _TransactionList({
    required this.items,
    required this.isBusy,
    required this.isFiltered,
  });
  final List<FinancialTransaction> items;
  final bool isBusy;
  final bool isFiltered;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: AppEmptyState(
            message: isFiltered
                ? 'Không có giao dịch phù hợp.'
                : 'Chưa có giao dịch.',
            icon: Icons.receipt_long_outlined,
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final draft = item.draft;
          final income = draft.type == TransactionType.income;
          final tone = income ? AppColors.successText : AppColors.error;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIconTile(
                        income
                            ? Icons.south_west_rounded
                            : Icons.north_east_rounded,
                        color: tone,
                        background: income
                            ? AppColors.successTint
                            : AppColors.expenseTint,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          '${transactionTypeLabel(draft.type)} · ${formatTransactionVnd(draft.amount)}',
                          style: AppTextStyles.amount(
                            context,
                            color: tone,
                            size: 23,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${draft.categoryName} · ${formatTransactionDate(draft.transactionDate)}',
                    style: AppTextStyles.secondary(context),
                  ),
                  if (draft.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        draft.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  const Divider(),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => context.push(
                          '/transactions/${Uri.encodeComponent(item.id)}',
                        ),
                        child: const Text('Xem chi tiết'),
                      ),
                      IconButton(
                        tooltip: 'Sửa giao dịch',
                        onPressed: isBusy
                            ? null
                            : () => showTransactionEditor(
                                context,
                                ref,
                                initial: item,
                              ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Xóa giao dịch',
                        color: AppColors.error,
                        onPressed: isBusy
                            ? null
                            : () => confirmTransactionDeletion(
                                context,
                                ref,
                                item,
                              ),
                        icon: const Icon(Icons.delete_outline),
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
