import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/presentation/date_input_field.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../../core/utils/form_validation.dart';
import '../../categories/domain/category.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_category_validator.dart';
import '../domain/transaction_date_validator.dart';
import '../domain/transaction_note_validator.dart';
import '../domain/transaction_type_validator.dart';
import '../domain/transaction_validation.dart';
import 'transaction_formatting.dart';

class TransactionForm extends StatefulWidget {
  const TransactionForm({
    super.key,
    this.initial,
    this.initialType,
    required this.categories,
    required this.clock,
    required this.onSubmit,
    required this.onCancel,
    this.isSaving = false,
    this.error,
  });
  final FinancialTransaction? initial;
  final TransactionType? initialType;
  final List<Category> categories;
  final Clock clock;
  final void Function(TransactionInput) onSubmit;
  final VoidCallback onCancel;
  final bool isSaving;
  final DomainErrorCode? error;
  @override
  State<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<TransactionForm> {
  final _form = GlobalKey<FormState>();
  late String? _type =
      widget.initial?.draft.type.name ?? widget.initialType?.name;
  late String? _categoryId = widget.initial?.draft.categoryId;
  late final _amount = TextEditingController(
    text: widget.initial?.draft.amount.toString() ?? '',
  );
  late final _date = TextEditingController(
    text: transactionDateInput(
      widget.initial?.draft.transactionDate ?? widget.clock.today(),
    ),
  );
  late final _note = TextEditingController(
    text: widget.initial?.draft.note ?? '',
  );
  @override
  void dispose() {
    _amount.dispose();
    _date.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSaving) return;
    if (!_form.currentState!.validate()) return;
    widget.onSubmit(
      TransactionInput(
        type: _type,
        amount: _amount.text,
        categoryId: _categoryId,
        transactionDate: _date.text,
        note: _note.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.categories
        .where((item) => item.type.name == _type)
        .toList();
    final selected = choices.any((item) => item.id == _categoryId)
        ? _categoryId
        : null;
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('transaction-type'),
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Loại giao dịch'),
            items: const [
              DropdownMenuItem(value: 'income', child: Text('Thu')),
              DropdownMenuItem(value: 'expense', child: Text('Chi')),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() {
                    _type = value;
                    _categoryId = null;
                  }),
            validator: (value) =>
                validationMessage(validateTransactionType(value)),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('transaction-amount'),
            controller: _amount,
            enabled: !widget.isSaving,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: const InputDecoration(
              labelText: 'Số tiền (VND)',
              hintText: 'Ví dụ: 100000',
            ),
            validator: (value) =>
                validationMessage(validateTransactionAmount(value)),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('transaction-category-$_type-$selected'),
            initialValue: selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Danh mục'),
            items: [
              for (final category in choices)
                DropdownMenuItem(
                  value: category.id,
                  child: Text(category.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() => _categoryId = value),
            validator: (value) =>
                validationMessage(validateTransactionCategorySelection(value)),
          ),
          if (choices.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Chưa có danh mục phù hợp. Hãy tạo danh mục từ Giao dịch hoặc Cài đặt.',
              ),
            ),
          const SizedBox(height: 16),
          DateInputField(
            fieldKey: const Key('transaction-date'),
            controller: _date,
            enabled: !widget.isSaving,
            label: 'Ngày giao dịch',
            initialDate: widget.clock.today(),
            lastDate: widget.clock.today(),
            validator: (value) => validationMessage(
              const TransactionDateValidator().validate(
                value,
                widget.clock.today(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('transaction-note'),
            controller: _note,
            enabled: !widget.isSaving,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Ghi chú (tùy chọn)',
              helperText: 'Tối đa 255 ký tự',
            ),
            validator: (value) =>
                validationMessage(validateTransactionNote(value)),
          ),
          if (widget.error != null) ErrorNotice(widget.error!),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            children: [
              TextButton(
                onPressed: widget.isSaving ? null : widget.onCancel,
                child: const Text('Hủy'),
              ),
              AppPrimaryButton(
                buttonKey: const Key('transaction-save'),
                onPressed: widget.isSaving ? null : _submit,
                label: widget.isSaving ? 'Đang lưu…' : 'Lưu giao dịch',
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
