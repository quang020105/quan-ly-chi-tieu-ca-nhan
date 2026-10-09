import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_repository.dart';
import '../../transactions/domain/transaction_use_cases.dart';
import 'report_models.dart';
import 'report_ports.dart';
import 'report_data_builder.dart';
import 'report_filter_validator.dart';

final class ExportReportUseCase {
  const ExportReportUseCase(
    this.transactions,
    this.validator,
    this.artifacts,
    this.generators,
    this.session,
    this.newId, {
    this.builder = const ReportDataBuilder(),
  });
  final TransactionRepository transactions;
  final ReportFilterValidator validator;
  final ReportArtifactRepository artifacts;
  final Map<ReportFormat, ReportGenerator> generators;
  final AuthSession session;
  final String Function() newId;
  final ReportDataBuilder builder;
  Future<DomainResult<ReportArtifact>> call(ReportInput input) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final checked = await validator.validate(input);
    if (checked is Failure<ReportFilter>) return Failure(checked.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final financial = await GetTransactionsUseCase(transactions, session)();
    if (financial is Failure<List<FinancialTransaction>>) {
      return Failure(financial.code);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final filter = (checked as Success<ReportFilter>).value;
    final data = builder.build(
      (financial as Success<List<FinancialTransaction>>).value,
      uid,
      filter,
    );
    final generator = generators[filter.format];
    if (generator == null) {
      return const Failure(DomainErrorCode.invalidReportFormat);
    }
    final generated = await generator.generate(data);
    if (generated is Failure<GeneratedReport>) return Failure(generated.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final content = (generated as Success<GeneratedReport>).value;
    if (content.format != filter.format) {
      return const Failure(DomainErrorCode.reportGenerationFailure);
    }
    if (content.bytes.isEmpty) {
      return const Failure(DomainErrorCode.reportGenerationFailure);
    }
    final name = 'bao_cao_thu_chi_${newId()}.${filter.format.name}';
    final saved = await artifacts.save(uid, name, content);
    if (saved is Failure<ReportArtifact>) return saved;
    final artifact = (saved as Success<ReportArtifact>).value;
    if (session.currentUser?.id != uid) {
      await artifacts.delete(artifact);
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (artifact.ownerId != uid) {
      await artifacts.delete(artifact);
      return const Failure(DomainErrorCode.permissionDenied);
    }
    return saved;
  }
}

DomainResult<void> validateReportArtifactOwner(
  ReportArtifact artifact,
  AuthSession session,
) {
  final uid = session.currentUser?.id;
  if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
  if (artifact.ownerId != uid) {
    return const Failure(DomainErrorCode.permissionDenied);
  }
  return const Success(null);
}

final class ShareReportUseCase {
  const ShareReportUseCase(this.actions, this.session);
  final ReportFileActions actions;
  final AuthSession session;
  Future<DomainResult<ReportShareOutcome>> call(
    ReportArtifact artifact, {
    ReportShareOrigin? origin,
  }) async {
    final checked = validateReportArtifactOwner(artifact, session);
    if (checked is Failure<void>) return Failure(checked.code);
    final uid = session.currentUser!.id;
    final result = await actions.share(artifact, origin: origin);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return result;
  }
}
