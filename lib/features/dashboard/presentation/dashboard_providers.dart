import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/dashboard_models.dart';
import '../domain/get_dashboard_use_case.dart';

final getDashboardUseCaseProvider = Provider(
  (ref) => GetDashboardUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
  ),
);

/// Immutable per-filter keys isolate old completions; auth/revision changes
/// rebuild the current request, whose older build result Riverpod discards.
final dashboardProvider = FutureProvider.autoDispose
    .family<DomainResult<DashboardSummary>, DashboardFilterInput>((
      ref,
      filter,
    ) {
      ref.watch(financialDataRevisionProvider);
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      return ref.watch(getDashboardUseCaseProvider)(filter);
    });
