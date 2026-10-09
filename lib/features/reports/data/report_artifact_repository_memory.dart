import '../../../core/errors/domain_result.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';

/// Web keeps bytes; SharePlus provides the browser download/share action.
final class PlatformReportArtifactRepository
    implements ReportArtifactRepository {
  const PlatformReportArtifactRepository();
  @override
  Future<DomainResult<ReportArtifact>> save(
    String ownerId,
    String name,
    GeneratedReport content,
  ) async =>
      Success(ReportArtifact(ownerId: ownerId, name: name, content: content));
  @override
  Future<DomainResult<void>> delete(ReportArtifact artifact) async =>
      const Success(null);
}
