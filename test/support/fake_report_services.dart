import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_ports.dart';

class FakeReportArtifactRepository implements ReportArtifactRepository {
  DomainErrorCode? failure;
  void Function()? afterSave;
  final artifacts = <ReportArtifact>[];
  int saves = 0, deletes = 0;
  @override
  Future<DomainResult<ReportArtifact>> save(
    String ownerId,
    String name,
    GeneratedReport content,
  ) async {
    saves++;
    if (failure != null) return Failure(failure!);
    final artifact = ReportArtifact(
      ownerId: ownerId,
      name: name,
      content: content,
    );
    artifacts.add(artifact);
    afterSave?.call();
    return Success(artifact);
  }

  @override
  Future<DomainResult<void>> delete(ReportArtifact artifact) async {
    deletes++;
    artifacts.remove(artifact);
    return const Success(null);
  }
}

class FakeReportFileActions implements ReportFileActions {
  int calls = 0;
  DomainErrorCode? failure;
  void Function()? beforeReturn;
  ReportShareOutcome outcome = ReportShareOutcome.shared;
  @override
  Future<DomainResult<ReportShareOutcome>> share(
    ReportArtifact artifact, {
    ReportShareOrigin? origin,
  }) async {
    calls++;
    beforeReturn?.call();
    if (failure != null) return Failure(failure!);
    return Success(outcome);
  }
}
