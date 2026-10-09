import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';

final class PlatformReportArtifactRepository
    implements ReportArtifactRepository {
  PlatformReportArtifactRepository({this.directory = getTemporaryDirectory});
  final Future<Directory> Function() directory;
  final _ownedPaths = <String, String>{};
  @override
  Future<DomainResult<ReportArtifact>> save(
    String ownerId,
    String name,
    GeneratedReport content,
  ) async {
    File? temporary, target;
    try {
      if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(name)) {
        return const Failure(DomainErrorCode.reportCreateFailure);
      }
      final root = await directory();
      final folder = Directory(
        '${root.path}${Platform.pathSeparator}expense_reports${Platform.pathSeparator}${const Uuid().v4()}',
      );
      await folder.create(recursive: true);
      target = File('${folder.path}${Platform.pathSeparator}$name');
      temporary = File('${target.path}.part');
      await temporary.writeAsBytes(content.bytes, flush: true);
      await temporary.rename(target.path);
      _ownedPaths[target.path] = ownerId;
      return Success(
        ReportArtifact(
          ownerId: ownerId,
          name: name,
          content: content,
          path: target.path,
        ),
      );
    } catch (_) {
      for (final file in [temporary, target]) {
        if (file == null) continue;
        _ownedPaths.remove(file.path);
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          /* Best-effort cleanup of this attempt only. */
        }
      }
      return const Failure(DomainErrorCode.reportCreateFailure);
    }
  }

  @override
  Future<DomainResult<void>> delete(ReportArtifact artifact) async {
    try {
      final path = artifact.path;
      if (path == null) return const Success(null);
      final owner = _ownedPaths[path];
      if (owner == null) return const Success(null);
      if (owner != artifact.ownerId) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
      final file = File(path);
      if (await file.exists()) await file.delete();
      _ownedPaths.remove(path);
      return const Success(null);
    } catch (_) {
      return const Failure(DomainErrorCode.reportCreateFailure);
    }
  }
}
