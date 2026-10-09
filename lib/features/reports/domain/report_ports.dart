import '../../../core/errors/domain_result.dart';
import 'report_models.dart';

abstract interface class ReportGenerator {
  Future<DomainResult<GeneratedReport>> generate(ReportData data);
}

abstract interface class ReportArtifactRepository {
  Future<DomainResult<ReportArtifact>> save(
    String ownerId,
    String name,
    GeneratedReport content,
  );
  Future<DomainResult<void>> delete(ReportArtifact artifact);
}

abstract interface class ReportFileActions {
  Future<DomainResult<ReportShareOutcome>> share(
    ReportArtifact artifact, {
    ReportShareOrigin? origin,
  });
}
