import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../../core/utils/form_validation.dart';
import '../../categories/domain/category.dart';
import '../domain/budget.dart';
import '../domain/budget_period_validator.dart';
import '../domain/budget_scope_validator.dart';
import '../domain/budget_validation.dart';

class BudgetForm extends StatefulWidget {
  const BudgetForm({
    super.key,
    required this.categories,
    required this.clock,
    required this.onSubmit,
    required this.onCancel,
    this.initial,
    this.isSaving = false,
    this.error,
  });
  final List<Category> categories;
  final Clock clock;
  final ValueChanged<BudgetInput> onSubmit;
  final VoidCallback onCancel;
  final Budget? initial;
  final bool isSaving;
  final DomainErrorCode? error;
  @override
  State<BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<BudgetForm> {
  final form = GlobalKey<FormState>();
  late final today = widget.clock.today();
  late final month = TextEditingController(
    text: (widget.initial?.draft.period.month ?? today.month).toString(),
  );
  late final year = TextEditingController(
    text: (widget.initial?.draft.period.year ?? today.year).toString(),
  );
  late final limit = TextEditingController(
    text: widget.initial?.draft.limitAmount.toString(),
  );
  late String? scope = widget.initial?.draft.selection.scope.name;
  late String? category = widget.initial?.draft.selection.categoryId;
  @override
  void dispose() {
    month.dispose();
    year.dispose();
    limit.dispose();
    super.dispose();
  }

  void submit() {
    if (widget.isSaving) return;
    if (!form.currentState!.validate()) return;
    widget.onSubmit(
      BudgetInput(
        month: month.text,
        year: year.text,
        scope: scope,
        categoryId: category,
        limitAmount: limit.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expense = widget.categories
        .where((item) => item.type == CategoryType.expense)
        .toList();
    final selected = expense.any((item) => item.id == category)
        ? category
        : null;
    return Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('budget-month'),
                  controller: month,
                  enabled: !widget.isSaving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tháng'),
                  validator: (value) =>
                      validationMessage(validateBudgetMonth(value)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  key: const Key('budget-year'),
                  controller: year,
                  enabled: !widget.isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Năm'),
                  validator: (value) => validationMessage(
                    validateBudgetPeriod(month.text, value),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('budget-scope'),
            initialValue: scope,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Phạm vi'),
            validator: (value) =>
                validationMessage(validateBudgetScopeType(value)),
            items: const [
              DropdownMenuItem(value: 'allExpenses', child: Text('Tất cả Chi')),
              DropdownMenuItem(
                value: 'category',
                child: Text('Một danh mục Chi'),
              ),
            ],
            onChanged: widget.isSaving
                ? null
                : (value) => setState(() {
                    scope = value;
                    category = null;
                  }),
          ),
          if (scope == 'category') ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('budget-category-$selected'),
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Danh mục Chi'),
              items: [
                for (final item in expense)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              validator: (value) =>
                  validationMessage(validateBudgetScopeSelection(scope, value)),
              onChanged: widget.isSaving
                  ? null
                  : (value) => setState(() => category = value),
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('budget-limit'),
            controller: limit,
            enabled: !widget.isSaving,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: const InputDecoration(labelText: 'Hạn mức (VND)'),
            validator: (value) => validationMessage(validateBudgetLimit(value)),
            onFieldSubmitted: (_) => submit(),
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
                buttonKey: const Key('budget-save'),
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
