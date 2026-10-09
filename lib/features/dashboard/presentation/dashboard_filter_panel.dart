import 'package:flutter/material.dart';
import '../../../core/presentation/date_input_field.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../transactions/presentation/transaction_formatting.dart';
import '../domain/dashboard_models.dart';
import '../domain/dashboard_filter_validator.dart';

class DashboardFilterPanel extends StatefulWidget {
  const DashboardFilterPanel({
    super.key,
    required this.input,
    required this.clock,
    required this.onChanged,
  });
  final DashboardFilterInput input;
  final Clock clock;
  final ValueChanged<DashboardFilterInput> onChanged;
  @override
  State<DashboardFilterPanel> createState() => _DashboardFilterPanelState();
}

class _DashboardFilterPanelState extends State<DashboardFilterPanel> {
  late final today = widget.clock.today();
  late final defaults =
      (validateDashboardFilter(const DashboardFilterInput(), today)
              as Success<DashboardPeriod>)
          .value;
  late final month = TextEditingController(
    text: (widget.input.month ?? today.month).toString(),
  );
  late final year = TextEditingController(
    text: (widget.input.year ?? today.year).toString(),
  );
  late final from = TextEditingController(
    text: widget.input.fromDate ?? transactionDateInput(defaults.from),
  );
  late final to = TextEditingController(
    text: widget.input.toDate ?? transactionDateInput(defaults.to),
  );
  void emit(DashboardFilterMode mode) => widget.onChanged(
    DashboardFilterInput(
      mode: mode,
      month: month.text,
      year: year.text,
      fromDate: from.text,
      toDate: to.text,
    ),
  );
  @override
  void dispose() {
    month.dispose();
    year.dispose();
    from.dispose();
    to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 200,
        child: DropdownButtonFormField<DashboardFilterMode>(
          isExpanded: true,
          key: ValueKey('dashboard-mode-${widget.input.mode}'),
          initialValue: widget.input.mode,
          decoration: const InputDecoration(labelText: 'Kỳ thống kê'),
          items: const [
            DropdownMenuItem(
              value: DashboardFilterMode.month,
              child: Text('Theo tháng/năm'),
            ),
            DropdownMenuItem(
              value: DashboardFilterMode.range,
              child: Text('Theo khoảng ngày'),
            ),
          ],
          onChanged: (value) => emit(value!),
        ),
      ),
      if (widget.input.mode == DashboardFilterMode.month) ...[
        SizedBox(
          width: 100,
          child: TextField(
            key: const Key('dashboard-month'),
            controller: month,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Tháng'),
            onChanged: (_) => emit(DashboardFilterMode.month),
          ),
        ),
        SizedBox(
          width: 140,
          child: TextField(
            key: const Key('dashboard-year'),
            controller: year,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: const InputDecoration(labelText: 'Năm'),
            onChanged: (_) => emit(DashboardFilterMode.month),
          ),
        ),
      ] else ...[
        SizedBox(
          width: 230,
          child: DateInputField(
            fieldKey: const Key('dashboard-from'),
            controller: from,
            label: 'Từ ngày',
            initialDate: today,
            onChanged: (_) => emit(DashboardFilterMode.range),
          ),
        ),
        SizedBox(
          width: 230,
          child: DateInputField(
            fieldKey: const Key('dashboard-to'),
            controller: to,
            label: 'Đến ngày',
            initialDate: today,
            onChanged: (_) => emit(DashboardFilterMode.range),
          ),
        ),
      ],
    ],
  );
}
