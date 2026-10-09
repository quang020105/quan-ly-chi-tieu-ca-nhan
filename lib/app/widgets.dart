import 'package:flutter/material.dart';
import '../core/errors/domain_result.dart';
import '../core/errors/error_message.dart';
import '../core/presentation/app_ui.dart';

/// Close this session's modal and any picker above it. Pop without a result:
/// a child DatePicker expects DateTime?, whereas its editor expects bool?.
void closeSessionModal(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    final modal = ModalRoute.of(context);
    if (modal == null || !modal.isActive) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => identical(route, modal));
    if (modal.isCurrent) navigator.pop();
  });
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.error, {super.key});
  final DomainErrorCode error;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.errorTint,
        borderRadius: BorderRadius.circular(AppRadius.input),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              errorMessage(error),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    ),
  );
}

class FormPanel extends StatelessWidget {
  const FormPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          emphasized: true,
          child: child,
        ),
      ),
    ),
  );
}
