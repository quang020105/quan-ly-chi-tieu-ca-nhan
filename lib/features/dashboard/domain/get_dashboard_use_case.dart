import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_repository.dart';
import '../../transactions/domain/transaction_use_cases.dart';
import 'dashboard_models.dart';
import 'dashboard_calculator.dart';
import 'dashboard_filter_validator.dart';

final class GetDashboardUseCase {
  const GetDashboardUseCase(
    this.repository,
    this.session,
    this.clock, {
    this.calculator = const DashboardCalculator(),
  });
  final TransactionRepository repository;
  final AuthSession session;
  final Clock clock;
  final DashboardCalculator calculator;
  Future<DomainResult<DashboardSummary>> call(
    DashboardFilterInput input,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final today = clock.today();
    final period = validateDashboardFilter(input, today);
    if (period is Failure<DashboardPeriod>) return Failure(period.code);
    final current = dashboardMonthPeriod(today.month, today.year);
    if (current is Failure<DashboardPeriod>) return Failure(current.code);
    var previousMonth = today.month - 1;
    var previousYear = today.year;
    if (previousMonth == 0) {
      previousMonth = 12;
      previousYear--;
    }
    final previous = dashboardMonthPeriod(previousMonth, previousYear);
    if (previous is Failure<DashboardPeriod>) return Failure(previous.code);
    final financial = await GetTransactionsUseCase(repository, session)();
    if (financial is Failure<List<FinancialTransaction>>) {
      return Failure(financial.code);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return Success(
      calculator.calculate(
        transactions: (financial as Success<List<FinancialTransaction>>).value,
        ownerId: uid,
        period: (period as Success<DashboardPeriod>).value,
        currentMonth: (current as Success<DashboardPeriod>).value,
        previousMonth: (previous as Success<DashboardPeriod>).value,
      ),
    );
  }
}
