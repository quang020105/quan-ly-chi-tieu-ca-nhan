import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/form_validation.dart';
import '../domain/category.dart';
import '../domain/category_validation.dart';

class CategoryForm extends StatefulWidget {
  const CategoryForm({
    super.key,
    this.initial,
    required this.onSubmit,
    required this.onCancel,
    this.isSaving = false,
    this.error,
  });
  final Category? initial;
  final void Function(String name, String? type) onSubmit;
  final VoidCallback onCancel;
  final bool isSaving;
  final DomainErrorCode? error;

  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late String? _type = widget.initial?.type.name;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSaving) return;
    if (!_form.currentState!.validate()) return;
    widget.onSubmit(_name.text, _type);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const Key('category-name'),
          controller: _name,
          autofocus: true,
          enabled: !widget.isSaving,
          decoration: const InputDecoration(labelText: 'Tên danh mục'),
          validator: (value) =>
              validationMessage(validateCategoryName(value ?? '')),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: const Key('category-type'),
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Loại danh mục'),
          items: const [
            DropdownMenuItem(value: 'income', child: Text('Thu')),
            DropdownMenuItem(value: 'expense', child: Text('Chi')),
          ],
          onChanged: widget.isSaving
              ? null
              : (value) => setState(() => _type = value),
          validator: (value) => validationMessage(validateCategoryType(value)),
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
              buttonKey: const Key('category-save'),
              onPressed: widget.isSaving ? null : _submit,
              label: widget.isSaving ? 'Đang lưu…' : 'Lưu danh mục',
              isLoading: widget.isSaving,
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ],
    ),
  );
}
