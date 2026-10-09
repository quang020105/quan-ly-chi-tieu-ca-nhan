import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/error_message.dart';
import '../../../core/errors/domain_result.dart';

class SavingsGoalLoadError extends StatelessWidget {
  const SavingsGoalLoadError({
    super.key,
    required this.onRetry,
    this.error = DomainErrorCode.unknown,
  });
  final VoidCallback onRetry;
  final DomainErrorCode error;

  @override
  Widget build(BuildContext context) =>
      AppErrorState(message: errorMessage(error), onRetry: onRetry);
}
