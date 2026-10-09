import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';

/// Existing feature tests isolate the newly registered background processor.
final recurringTestOverride = recurringRunProvider.overrideWithValue(
  () async =>
      const Success(RecurringProcessingReport(createdCount: 0, issues: [])),
);

/// Focused feature fixtures only supply category data, so open their feature
/// explicitly. The complete demo test uses the production Dashboard home.
final categoryScreenTestOverrides = [
  recurringTestOverride,
  appHomePathProvider.overrideWithValue('/categories'),
];
