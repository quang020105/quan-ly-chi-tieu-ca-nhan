import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/form_validation.dart';
import '../domain/contribution_validation.dart';
import '../domain/savings_contribution.dart';
import 'contribution_controller.dart';
import 'savings_goal_formatting.dart';
import 'savings_goal_providers.dart';

class ContributionSection extends ConsumerStatefulWidget {
  const ContributionSection({
    super.key,
    required this.goalId,
    required this.contributions,
  });
  final String goalId;
  final List<SavingsContribution> contributions;
  @override
  ConsumerState<ContributionSection> createState() =>
      _ContributionSectionState();
}

class _ContributionSectionState extends ConsumerState<ContributionSection> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  String _requestId = const Uuid().v4();
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!_form.currentState!.validate()) return;
    final result = await ref
        .read(contributionControllerProvider(widget.goalId).notifier)
        .add(_amount.text, requestId: _requestId);
    if (!mounted) return;
    if (result is Success<void>) {
      _amount.clear();
      _requestId = const Uuid().v4();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã ghi nhận đóng góp.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
      savingsClockProvider,
    ); // Initializes the Vietnam timezone database.
    final operation = ref.watch(contributionControllerProvider(widget.goalId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 40),
        Text(
          'Ghi nhận đóng góp',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('contribution-amount'),
            controller: _amount,
            enabled: !operation.isRunning,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: const InputDecoration(
              labelText: 'Số tiền đóng góp (VND)',
              hintText: 'Ví dụ: 500000',
            ),
            validator: (value) =>
                validationMessage(validateContributionAmount(value)),
            onFieldSubmitted: (_) => _add(),
          ),
        ),
        if (operation.error != null) ErrorNotice(operation.error!),
        const SizedBox(height: 16),
        AppPrimaryButton(
          buttonKey: const Key('contribution-add'),
          onPressed: operation.isRunning ? null : _add,
          label: operation.isRunning ? 'Đang lưu…' : 'Thêm đóng góp',
          isLoading: operation.isRunning,
          icon: Icons.add_rounded,
        ),
        const SizedBox(height: AppSpacing.section),
        Text('Lịch sử đóng góp', style: Theme.of(context).textTheme.titleLarge),
        if (widget.contributions.isEmpty)
          const AppEmptyState(
            message: 'Chưa có đóng góp.',
            icon: Icons.savings_outlined,
          ),
        for (final entry in widget.contributions)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: ListTile(
                key: ValueKey('contribution-${entry.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const AppIconTile(
                  Icons.savings_outlined,
                  color: AppColors.successText,
                  background: AppColors.successTint,
                  size: 40,
                ),
                title: Text(
                  formatGoalVnd(entry.amount),
                  style: AppTextStyles.amount(
                    context,
                    size: 18,
                    color: AppColors.successText,
                  ),
                ),
                subtitle: Text(_formatDate(entry.createdAt)),
              ),
            ),
          ),
      ],
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Ngày chưa được ghi nhận';
    final vietnam = tz.TZDateTime.from(
      date,
      tz.getLocation('Asia/Ho_Chi_Minh'),
    );
    return DateFormat('dd/MM/yyyy HH:mm').format(vietnam);
  }
}
