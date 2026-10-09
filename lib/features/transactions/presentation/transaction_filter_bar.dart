import 'package:flutter/material.dart';
import '../../../core/presentation/date_input_field.dart';
import '../../../core/presentation/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../domain/transaction_filter.dart';
import 'transaction_load_error.dart';
import 'transaction_providers.dart';

class TransactionFilterBar extends StatefulWidget {
  const TransactionFilterBar({
    super.key,
    required this.input,
    required this.onChanged,
  });
  final TransactionFilterInput input;
  final ValueChanged<TransactionFilterInput> onChanged;
  @override
  State<TransactionFilterBar> createState() => _TransactionFilterBarState();
}

class _TransactionFilterBarState extends State<TransactionFilterBar> {
  late final keyword = TextEditingController(text: widget.input.keyword);
  @override
  void dispose() {
    keyword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: AppSearchField(
          fieldKey: const Key('transaction-search-keyword'),
          controller: keyword,
          label: 'Tìm trong ghi chú',
          onChanged: (value) => widget.onChanged(
            TransactionFilterInput(
              keyword: value,
              fromDate: widget.input.fromDate,
              toDate: widget.input.toDate,
              transactionType: widget.input.transactionType,
              categoryId: widget.input.categoryId,
            ),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      IconButton.filledTonal(
        tooltip: 'Bộ lọc giao dịch',
        icon: const Icon(Icons.tune_rounded),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => TransactionFilterDialog(
            input: widget.input,
            onChanged: widget.onChanged,
          ),
        ),
      ),
      IconButton(
        tooltip: 'Xóa bộ lọc',
        icon: const Icon(Icons.filter_alt_off),
        onPressed: () {
          keyword.clear();
          widget.onChanged(const TransactionFilterInput());
        },
      ),
    ],
  );
}

class TransactionFilterDialog extends ConsumerStatefulWidget {
  const TransactionFilterDialog({
    super.key,
    required this.input,
    required this.onChanged,
  });
  final TransactionFilterInput input;
  final ValueChanged<TransactionFilterInput> onChanged;
  @override
  ConsumerState<TransactionFilterDialog> createState() =>
      _TransactionFilterDialogState();
}

class _TransactionFilterDialogState
    extends ConsumerState<TransactionFilterDialog> {
  late final from = TextEditingController(text: widget.input.fromDate);
  late final to = TextEditingController(text: widget.input.toDate);
  late String? type = widget.input.transactionType;
  late String? category = widget.input.categoryId;
  void changed() => widget.onChanged(
    TransactionFilterInput(
      keyword: widget.input.keyword,
      fromDate: from.text,
      toDate: to.text,
      transactionType: type,
      categoryId: category,
    ),
  );
  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.asData?.value?.id != next.asData?.value?.id) {
        closeSessionModal(context);
      }
    });
    final categories = ref.watch(categoriesProvider);
    return AlertDialog(
      title: const Text('Bộ lọc giao dịch'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateInputField(
                fieldKey: const Key('transaction-filter-from'),
                controller: from,
                label: 'Từ ngày (tùy chọn)',
                initialDate: ref.read(transactionClockProvider).today(),
                onChanged: (_) => changed(),
              ),
              const SizedBox(height: 16),
              DateInputField(
                fieldKey: const Key('transaction-filter-to'),
                controller: to,
                label: 'Đến ngày (tùy chọn)',
                initialDate: ref.read(transactionClockProvider).today(),
                onChanged: (_) => changed(),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('transaction-filter-type'),
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Loại giao dịch'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Tất cả loại')),
                  DropdownMenuItem(value: 'income', child: Text('Thu')),
                  DropdownMenuItem(value: 'expense', child: Text('Chi')),
                ],
                onChanged: (value) {
                  setState(() => type = value);
                  changed();
                },
              ),
              const SizedBox(height: 16),
              categories.when(
                loading: () => const LinearProgressIndicator(),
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
                  final items = (result as Success<List<Category>>).value;
                  final selected = items.any((item) => item.id == category)
                      ? category
                      : null;
                  return DropdownButtonFormField<String>(
                    key: ValueKey('transaction-filter-category-$selected'),
                    initialValue: selected,
                    decoration: const InputDecoration(labelText: 'Danh mục'),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Tất cả danh mục'),
                      ),
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.name} (${item.type == CategoryType.income ? 'Thu' : 'Chi'})',
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() => category = value);
                      changed();
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
      ],
    );
  }
}
