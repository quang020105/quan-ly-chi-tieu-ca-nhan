import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../../transactions/presentation/transaction_formatting.dart';
import '../../transactions/presentation/transaction_load_error.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/recurring_schedule.dart';
import 'recurring_controller.dart';
import 'recurring_form.dart';
import 'recurring_providers.dart';

class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedules = ref.watch(recurringSchedulesProvider);
    final operation = ref.watch(recurringMutationControllerProvider);
    final processing = ref.watch(recurringProcessingControllerProvider);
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
                    title: 'Giao dịch định kỳ',
                    pageTitle: true,
                    action: IconButton.filledTonal(
                      tooltip: 'Xử lý giao dịch đến hạn',
                      onPressed: processing.isRunning
                          ? null
                          : () async {
                              await ref
                                  .read(
                                    recurringProcessingControllerProvider
                                        .notifier,
                                  )
                                  .run();
                              if (context.mounted) {
                                ref.invalidate(recurringSchedulesProvider);
                              }
                            },
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const Key('recurring-add'),
                      onPressed: operation.isRunning
                          ? null
                          : () => _edit(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('Tạo lịch'),
                    ),
                  ),
                  if (operation.error != null) ErrorNotice(operation.error!),
                  if (processing.error != null) ErrorNotice(processing.error!),
                ],
              ),
            ),
            if (processing.isRunning || operation.isRunning)
              const LinearProgressIndicator(),
            Expanded(
              child: schedules.when(
                skipLoadingOnReload: false,
                skipLoadingOnRefresh: false,
                loading: () => const Center(child: AppLoadingState()),
                error: (_, _) => TransactionLoadError(
                  onRetry: () => ref.invalidate(recurringSchedulesProvider),
                ),
                data: (result) {
                  if (result is Failure<List<RecurringSchedule>>) {
                    return TransactionLoadError(
                      error: result.code,
                      onRetry: () => ref.invalidate(recurringSchedulesProvider),
                    );
                  }
                  final items =
                      (result as Success<List<RecurringSchedule>>).value;
                  if (items.isEmpty) {
                    return const Center(
                      child: AppEmptyState(
                        message: 'Chưa có lịch định kỳ.',
                        icon: Icons.repeat_rounded,
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index],
                          transaction = item.draft.transaction;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${transactionTypeLabel(transaction.type)} · ${formatTransactionVnd(transaction.amount)}',
                                style: AppTextStyles.amount(
                                  context,
                                  size: 22,
                                  color: transaction.type.name == 'income'
                                      ? AppColors.successText
                                      : AppColors.error,
                                ),
                              ),
                              Text(
                                '${transaction.categoryName} · ${_frequency(item.draft.frequency)} · ${item.status == RecurringStatus.active ? 'Đang hoạt động' : 'Tạm dừng'}',
                              ),
                              Text(
                                'Đến hạn tiếp theo: ${formatTransactionDate(item.nextDueDate)}',
                              ),
                              if (item.draft.endDate != null)
                                Text(
                                  'Kết thúc: ${formatTransactionDate(item.draft.endDate!)}',
                                ),
                              if (transaction.note.isNotEmpty)
                                Text(transaction.note),
                              Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  TextButton.icon(
                                    onPressed: operation.isRunning
                                        ? null
                                        : () async {
                                            final status =
                                                item.status ==
                                                    RecurringStatus.active
                                                ? RecurringStatus.paused
                                                : RecurringStatus.active;
                                            final result = await ref
                                                .read(
                                                  recurringMutationControllerProvider
                                                      .notifier,
                                                )
                                                .status(item.id, status);
                                            if (context.mounted &&
                                                result is Success<void>) {
                                              unawaited(
                                                ref
                                                    .read(
                                                      recurringProcessingControllerProvider
                                                          .notifier,
                                                    )
                                                    .run(),
                                              );
                                            }
                                          },
                                    icon: Icon(
                                      item.status == RecurringStatus.active
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                    ),
                                    label: Text(
                                      item.status == RecurringStatus.active
                                          ? 'Tạm dừng'
                                          : 'Tiếp tục',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Sửa lịch',
                                    onPressed: operation.isRunning
                                        ? null
                                        : () => _edit(context, ref, item),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Xóa lịch',
                                    color: AppColors.error,
                                    onPressed: operation.isRunning
                                        ? null
                                        : () => _delete(context, ref, item),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _frequency(RecurringFrequency frequency) => switch (frequency) {
    RecurringFrequency.day => 'Ngày',
    RecurringFrequency.week => 'Tuần',
    RecurringFrequency.month => 'Tháng',
  };
  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    RecurringSchedule? initial,
  ]) async {
    final uid = ref.read(authRepositoryProvider).currentUser?.id;
    if (uid == null) return;
    ref.read(recurringMutationControllerProvider.notifier).clearError();
    final id = initial?.id ?? ref.read(transactionRequestIdProvider)();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RecurringEditor(uid: uid, id: id, initial: initial),
    );
    if (context.mounted && saved == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã lưu lịch định kỳ.'));
      unawaited(ref.read(recurringProcessingControllerProvider.notifier).run());
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    RecurringSchedule item,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          ref.listen(authStateProvider, (_, next) {
            if (next.asData?.value?.id != item.ownerId && context.mounted) {
              closeSessionModal(context);
            }
          });
          return AlertDialog(
            title: const Text('Xóa lịch định kỳ?'),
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
    if (context.mounted && confirm == true) {
      if (ref.read(authRepositoryProvider).currentUser?.id != item.ownerId) {
        return;
      }
      await ref
          .read(recurringMutationControllerProvider.notifier)
          .delete(item.id);
    }
  }
}

class _RecurringEditor extends ConsumerWidget {
  const _RecurringEditor({required this.uid, required this.id, this.initial});
  final String uid, id;
  final RecurringSchedule? initial;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateProvider, (_, next) {
      if (next.asData?.value?.id != uid && context.mounted) {
        closeSessionModal(context);
      }
    });
    final operation = ref.watch(recurringMutationControllerProvider);
    return PopScope(
      canPop: !operation.isRunning,
      child: AlertDialog(
        title: Text(initial == null ? 'Tạo lịch định kỳ' : 'Sửa lịch định kỳ'),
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
                    return RecurringForm(
                      clock: ref.watch(transactionClockProvider),
                      initial: initial,
                      categories: (result as Success<List<Category>>).value,
                      isSaving: operation.isRunning,
                      error: operation.error,
                      onCancel: () => Navigator.pop(context, false),
                      onSubmit: (input) async {
                        if (ref.read(authRepositoryProvider).currentUser?.id !=
                            uid) {
                          return;
                        }
                        final result = await ref
                            .read(recurringMutationControllerProvider.notifier)
                            .save(id, input, isUpdate: initial != null);
                        if (context.mounted && result is Success<void>) {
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
