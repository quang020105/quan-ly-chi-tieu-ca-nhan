import 'package:flutter/material.dart';
import '../errors/domain_result.dart';
import '../time/calendar_date.dart';

/// Editable date text plus a calendar shortcut. Validators remain in domain.
class DateInputField extends StatelessWidget {
  const DateInputField({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.initialDate,
    this.lastDate,
    this.enabled = true,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.textInputAction = TextInputAction.next,
  });
  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final CalendarDate initialDate;
  final CalendarDate? lastDate;
  final bool enabled;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged, onFieldSubmitted;
  final TextInputAction textInputAction;

  CalendarDate _pickerDate() {
    final match = RegExp(
      r'^([+-]?\d+)-(\d{1,2})-(\d{1,2})$',
    ).firstMatch(controller.text.trim());
    if (match == null) return initialDate;
    final year = int.tryParse(match.group(1)!);
    if (year == null) return initialDate;
    final parsed = CalendarDate.create(
      year,
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    if (parsed is Success<CalendarDate>) return parsed.value;
    return initialDate;
  }

  Future<void> _pick(BuildContext context) async {
    var selected = _pickerDate();
    if (lastDate != null && selected.compareTo(lastDate!) > 0) {
      selected = lastDate!;
    }
    // UI calendar window only: extend it for an existing typed date outside
    // 1..9999. This never limits the editable text or domain date validation.
    final first = selected.year < 1
        ? DateTime(selected.year, selected.month, selected.day)
        : DateTime(1);
    var last = DateTime(9999, 12, 31);
    if (selected.year > 9999) {
      last = DateTime(selected.year, selected.month, selected.day);
    }
    if (lastDate != null) {
      last = DateTime(lastDate!.year, lastDate!.month, lastDate!.day);
    }
    final picked = await showDatePicker(
      context: context,
      helpText: label,
      initialDate: DateTime(selected.year, selected.month, selected.day),
      currentDate: DateTime(
        initialDate.year,
        initialDate.month,
        initialDate.day,
      ),
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !context.mounted || !enabled) return;
    final value =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    controller.text = value;
    onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.datetime,
    textInputAction: textInputAction,
    validator: validator,
    onChanged: onChanged,
    onFieldSubmitted: onFieldSubmitted,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'yyyy-MM-dd',
      suffixIcon: IconButton(
        tooltip: 'Chọn $label',
        onPressed: enabled ? () => _pick(context) : null,
        icon: const Icon(Icons.calendar_month_outlined),
      ),
    ),
  );
}
