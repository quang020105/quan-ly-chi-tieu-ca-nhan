import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/error_message.dart';
import '../domain/category.dart';
import 'category_controller.dart';
import 'category_form.dart';

class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    Category? category,
  ]) async {
    final uid = ref.read(authRepositoryProvider).currentUser?.id;
    if (uid == null) return;
    if (category != null && category.ownerId != uid) return;
    ref.read(categoryControllerProvider.notifier).clearError();
    final requestId = const Uuid().v4();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CategoryDialog(
        category: category,
        requestId: requestId,
        ownerId: uid,
      ),
    );
    if (context.mounted && saved == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã lưu danh mục.'));
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    if (ref.read(authRepositoryProvider).currentUser?.id != category.ownerId) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, dialogRef, _) {
          _closeCategoryDialogOnUserChange(
            context,
            dialogRef,
            category.ownerId,
          );
          return AlertDialog(
            title: const Text('Xóa danh mục?'),
            content: Text('Xóa “${category.name}”?'),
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
    if (!context.mounted || confirmed != true) return;
    if (ref.read(authRepositoryProvider).currentUser?.id != category.ownerId) {
      return;
    }
    final result = await ref
        .read(categoryControllerProvider.notifier)
        .delete(category.id);
    if (context.mounted && result is Success<void>) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã xóa danh mục.'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    final operation = ref.watch(categoryControllerProvider);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppSectionHeader(
                        title: 'Danh mục của bạn',
                        subtitle:
                            'Sắp xếp các khoản thu và chi theo nhu cầu của bạn.',
                        pageTitle: true,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('category-add'),
                        onPressed: operation.isRunning
                            ? null
                            : () => _edit(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Thêm danh mục'),
                      ),
                      if (operation.error != null)
                        ErrorNotice(operation.error!),
                    ],
                  ),
                ),
              ),
              if (operation.isRunning)
                const SliverToBoxAdapter(child: LinearProgressIndicator()),
              categories.when(
                skipLoadingOnReload: false,
                skipLoadingOnRefresh: false,
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: AppLoadingState()),
                ),
                error: (_, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: _LoadFailure(
                    onRetry: () => ref.invalidate(categoriesProvider),
                  ),
                ),
                data: (result) {
                  if (result is Failure<List<Category>>) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: _LoadFailure(
                        error: result.code,
                        onRetry: () => ref.invalidate(categoriesProvider),
                      ),
                    );
                  }
                  final items = (result as Success<List<Category>>).value;
                  if (items.isEmpty) {
                    return const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: AppEmptyState(
                          message:
                              'Chưa có danh mục. Nhấn “Thêm danh mục” để bắt đầu.',
                          icon: Icons.category_outlined,
                        ),
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final category = items[index];
                        final income = category.type == CategoryType.income;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: AppCard(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: ListTile(
                              leading: AppIconTile(
                                income
                                    ? Icons.south_west_rounded
                                    : Icons.north_east_rounded,
                                color: income
                                    ? AppColors.successText
                                    : AppColors.error,
                                background: income
                                    ? AppColors.successTint
                                    : AppColors.expenseTint,
                              ),
                              title: Text(category.name),
                              subtitle: Text(income ? 'Thu' : 'Chi'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Sửa danh mục',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: operation.isRunning
                                        ? null
                                        : () => _edit(context, ref, category),
                                  ),
                                  IconButton(
                                    tooltip: 'Xóa danh mục',
                                    color: AppColors.error,
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: operation.isRunning
                                        ? null
                                        : () => _delete(context, ref, category),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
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

class _CategoryDialog extends ConsumerWidget {
  const _CategoryDialog({
    this.category,
    required this.requestId,
    required this.ownerId,
  });
  final Category? category;
  final String requestId;
  final String ownerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _closeCategoryDialogOnUserChange(context, ref, ownerId);
    final operation = ref.watch(categoryControllerProvider);
    return PopScope(
      canPop: !operation.isRunning,
      child: AlertDialog(
        title: Text(category == null ? 'Thêm danh mục' : 'Sửa danh mục'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 420,
            child: CategoryForm(
              initial: category,
              isSaving: operation.isRunning,
              error: operation.error,
              onCancel: () => Navigator.pop(context),
              onSubmit: (name, type) async {
                if (ref.read(authRepositoryProvider).currentUser?.id !=
                    ownerId) {
                  return;
                }
                final controller = ref.read(
                  categoryControllerProvider.notifier,
                );
                final DomainResult<void> result;
                if (category == null) {
                  result = await controller.create(
                    name,
                    type,
                    requestId: requestId,
                  );
                } else {
                  result = await controller.update(category!.id, name, type);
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

void _closeCategoryDialogOnUserChange(
  BuildContext context,
  WidgetRef ref,
  String uid,
) {
  ref.listen(authStateProvider.select((value) => value.asData?.value?.id), (
    _,
    current,
  ) {
    if (context.mounted && current != uid) closeSessionModal(context);
  });
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({
    required this.onRetry,
    this.error = DomainErrorCode.unknown,
  });
  final VoidCallback onRetry;
  final DomainErrorCode error;

  @override
  Widget build(BuildContext context) =>
      AppErrorState(message: errorMessage(error), onRetry: onRetry);
}
