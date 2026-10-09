import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/presentation/date_input_field.dart';
import '../../../core/time/clock.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/form_validation.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_validation.dart';
import 'savings_goal_formatting.dart';

class SavingsGoalForm extends StatefulWidget {
  const SavingsGoalForm({
    super.key,
    this.initial,
    required this.onSubmit,
    required this.onCancel,
    required this.clock,
    this.isSaving = false,
    this.error,
  });
  final SavingsGoal? initial;
  final void Function(String name, String targetAmount, String deadline)
  onSubmit;
  final VoidCallback onCancel;
  final Clock clock;
  final bool isSaving;
  final DomainErrorCode? error;

  @override
  State<SavingsGoalForm> createState() => _SavingsGoalFormState();
}

class _SavingsGoalFormState extends State<SavingsGoalForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _target = TextEditingController(
    text: widget.initial?.targetAmount.toString() ?? '',
  );
  late final _deadline = TextEditingController(
    text: deadlineInputValue(widget.initial?.deadline),
  );

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _deadline.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSaving) return;
    if (!_form.currentState!.validate()) return;
    widget.onSubmit(_name.text, _target.text, _deadline.text);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const Key('goal-name'),
          controller: _name,
          autofocus: true,
          enabled: !widget.isSaving,
          decoration: const InputDecoration(labelText: 'Tên mục tiêu'),
          textInputAction: TextInputAction.next,
          validator: (value) =>
              validationMessage(validateGoalName(value ?? '')),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('goal-target'),
          controller: _target,
          enabled: !widget.isSaving,
          decoration: const InputDecoration(
            labelText: 'Số tiền đích (VND)',
            hintText: 'Ví dụ: 10000000',
          ),
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          textInputAction: TextInputAction.next,
          validator: (value) => validationMessage(validateSavingsTarget(value)),
        ),
        const SizedBox(height: 16),
        DateInputField(
          fieldKey: const Key('goal-deadline'),
          controller: _deadline,
          enabled: !widget.isSaving,
          label: 'Thời hạn (tùy chọn)',
          initialDate: widget.clock.today(),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: (value) => validationMessage(validateGoalDeadline(value)),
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
              buttonKey: const Key('goal-save'),
              onPressed: widget.isSaving ? null : _submit,
              label: widget.isSaving ? 'Đang lưu…' : 'Lưu mục tiêu',
              isLoading: widget.isSaving,
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ],
    ),
  );
}
