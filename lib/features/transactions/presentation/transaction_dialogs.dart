import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../domain/financial_transaction.dart';
import 'transaction_controller.dart';
import 'transaction_form.dart';
import 'transaction_providers.dart';

Future<void> showTransactionEditor(
  BuildContext context,
  WidgetRef ref, {
  FinancialTransaction? initial,
  TransactionType? type,
}) async {
  final uid = ref.read(authRepositoryProvider).currentUser?.id;
  if (uid == null) return;
  final requestId = ref.read(transactionRequestIdProvider)();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _TransactionEditor(
      uid: uid,
      requestId: requestId,
      initial: initial,
      type: type,
    ),
  );
  if (context.mounted && saved == true) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(appSnackBar('Đã lưu giao dịch.'));
  }
}

void _closeOnSessionChange(BuildContext context, WidgetRef ref, String uid) {
  ref.listen(authStateProvider.select((value) => value.asData?.value?.id), (
    _,
    current,
  ) {
    if (context.mounted && current != uid) closeSessionModal(context);
  });
}

class _TransactionEditor extends ConsumerWidget {
  const _TransactionEditor({
    required this.uid,
    required this.requestId,
    this.initial,
    this.type,
  });
  final String uid;
  final String requestId;
  final FinancialTransaction? initial;
  final TransactionType? type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _closeOnSessionChange(context, ref, uid);
    final operation = ref.watch(transactionEditorControllerProvider(requestId));
    final categories = ref.watch(categoriesProvider);
    return PopScope(
      canPop: !operation.isRunning,
      child: AlertDialog(
        title: Text(initial == null ? 'Thêm giao dịch' : 'Sửa giao dịch'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 460,
            child: categories.when(
              skipLoadingOnReload: false,
              skipLoadingOnRefresh: false,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _CategoryLoadError(
                onRetry: () => ref.invalidate(categoriesProvider),
              ),
              data: (result) {
                if (result is Failure<List<Category>>) {
                  return _CategoryLoadError(
                    error: result.code,
                    onRetry: () => ref.invalidate(categoriesProvider),
                  );
                }
                return TransactionForm(
                  initial: initial,
                  initialType: type,
                  categories: (result as Success<List<Category>>).value,
                  clock: ref.watch(transactionClockProvider),
                  isSaving: operation.isRunning,
                  error: operation.error,
                  onCancel: () => Navigator.pop(context),
                  onSubmit: (input) async {
                    if (ref.read(authRepositoryProvider).currentUser?.id !=
                        uid) {
                      return;
                    }
                    final controller = ref.read(
                      transactionEditorControllerProvider(requestId).notifier,
                    );
                    final DomainResult<void> saved;
                    if (initial == null) {
                      saved = await controller.create(input);
                    } else {
                      saved = await controller.update(initial!.id, input);
                    }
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

class _CategoryLoadError extends StatelessWidget {
  const _CategoryLoadError({
    required this.onRetry,
    this.error = DomainErrorCode.unknown,
  });
  final VoidCallback onRetry;
  final DomainErrorCode error;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ErrorNotice(error),
      TextButton(onPressed: onRetry, child: const Text('Thử lại')),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
    ],
  );
}

Future<bool> confirmTransactionDeletion(
  BuildContext context,
  WidgetRef ref,
  FinancialTransaction item,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        _closeOnSessionChange(context, ref, item.ownerId);
        return AlertDialog(
          title: const Text('Xóa giao dịch?'),
          content: const Text('Bạn muốn xóa giao dịch này?'),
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
  if (ref.read(authRepositoryProvider).currentUser?.id != item.ownerId) {
    return false;
  }
  final result = await ref
      .read(transactionDeleteControllerProvider.notifier)
      .delete(item.id);
  if (context.mounted && result is Success<void>) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(appSnackBar('Đã xóa giao dịch.'));
    return true;
  }
  return false;
}
