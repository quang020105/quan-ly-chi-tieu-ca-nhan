import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/presentation/date_input_field.dart';
import '../../../core/time/clock.dart';
import '../../../core/utils/form_validation.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../../app/widgets.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/transaction_category_validator.dart';
import '../../transactions/domain/transaction_date_validator.dart';
import '../../transactions/domain/transaction_note_validator.dart';
import '../../transactions/domain/transaction_type_validator.dart';
import '../../transactions/domain/transaction_validation.dart';
import '../domain/recurring_schedule.dart';
import '../domain/recurring_use_cases.dart';

class RecurringForm extends StatefulWidget {
  const RecurringForm({
    super.key,
    required this.categories,
    required this.onSubmit,
    required this.onCancel,
    required this.clock,
    this.initial,
    this.isSaving = false,
    this.error,
  });
  final List<Category> categories;
  final RecurringSchedule? initial;
  final ValueChanged<RecurringInput> onSubmit;
  final VoidCallback onCancel;
  final Clock clock;
  final bool isSaving;
  final DomainErrorCode? error;
  @override
  State<RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<RecurringForm> {
  final form = GlobalKey<FormState>();
  late String? type = widget.initial?.draft.transaction.type.name;
  late String? category = widget.initial?.draft.transaction.categoryId;
  late String frequency = widget.initial?.draft.frequency.name ?? 'day';
  late final amount = TextEditingController(
    text: widget.initial?.draft.transaction.amount.toString(),
  );
  late final due = TextEditingController(
    text: _date(widget.initial?.nextDueDate),
  );
  late final end = TextEditingController(
    text: _date(widget.initial?.draft.endDate),
  );
  late final note = TextEditingController(
    text: widget.initial?.draft.transaction.note,
  );
  String _date(CalendarDate? date) {
    if (date == null) return '';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    amount.dispose();
    due.dispose();
    end.dispose();
    note.dispose();
    super.dispose();
  }

  void submit() {
    if (widget.isSaving) return;
    if (!form.currentState!.validate()) return;
    widget.onSubmit(
      RecurringInput(
        type: type,
        amount: amount.text,
        categoryId: category,
        nextDueDate: due.text,
        frequency: frequency,
        endDate: end.text,
        note: note.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.categories
        .where((item) => item.type.name == type)
        .toList();
    final selected = categories.any((item) => item.id == category)
        ? category
        : null;
    return Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('recurring-type'),
            initialValue: type,
            isExpanded: true,
            validator: (value) =>
                validationMessage(validateTransactionType(value)),
            decoration: const InputDecoration(labelText: 'Loại giao dịch'),
            items: const [
              DropdownMenuItem(value: 'income', child: Text('Thu')),
              DropdownMenuItem(value: 'expense', child: Text('Chi')),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() {
                    type = value;
                    category = null;
                  }),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('recurring-amount'),
            controller: amount,
            enabled: !widget.isSaving,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            validator: (value) =>
                validationMessage(validateTransactionAmount(value)),
            decoration: const InputDecoration(labelText: 'Số tiền (VND)'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('recurring-category-$type-$selected'),
            initialValue: selected,
            isExpanded: true,
            validator: (value) =>
                validationMessage(validateTransactionCategorySelection(value)),
            decoration: const InputDecoration(labelText: 'Danh mục'),
            items: [
              for (final item in categories)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(item.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() => category = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('recurring-frequency'),
            initialValue: frequency,
            isExpanded: true,
            validator: (value) =>
                validationMessage(validateRecurringFrequency(value)),
            decoration: const InputDecoration(labelText: 'Tần suất'),
            items: const [
              DropdownMenuItem(value: 'day', child: Text('Ngày')),
              DropdownMenuItem(value: 'week', child: Text('Tuần')),
              DropdownMenuItem(value: 'month', child: Text('Tháng')),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() => frequency = value!),
          ),
          const SizedBox(height: 12),
          DateInputField(
            fieldKey: const Key('recurring-due'),
            controller: due,
            enabled: !widget.isSaving,
            label: 'Ngày đến hạn tiếp theo',
            initialDate: widget.clock.today(),
            validator: (value) =>
                validationMessage(parseTransactionDate(value)),
          ),
          const SizedBox(height: 12),
          DateInputField(
            fieldKey: const Key('recurring-end'),
            controller: end,
            enabled: !widget.isSaving,
            label: 'Ngày kết thúc (tùy chọn)',
            initialDate: widget.clock.today(),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return null;
              return validationMessage(parseTransactionDate(value));
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('recurring-note'),
            controller: note,
            enabled: !widget.isSaving,
            decoration: const InputDecoration(labelText: 'Ghi chú (tùy chọn)'),
            validator: (value) =>
                validationMessage(validateTransactionNote(value)),
            maxLines: 3,
          ),
          if (widget.error != null) ErrorNotice(widget.error!),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: widget.isSaving ? null : widget.onCancel,
                child: const Text('Hủy'),
              ),
              AppPrimaryButton(
                buttonKey: const Key('recurring-save'),
                onPressed: widget.isSaving ? null : submit,
                label: widget.isSaving ? 'Đang lưu...' : 'Lưu',
                isLoading: widget.isSaving,
                icon: Icons.check_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
