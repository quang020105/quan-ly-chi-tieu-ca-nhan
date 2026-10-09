import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/report_artifact_repository_io.dart';

void main() {
  final content = GeneratedReport(
    format: ReportFormat.csv,
    bytes: Uint8List.fromList([1, 2, 3]),
  );
  test(
    'native save produces complete file by rename, with no partial file; delete only artifact',
    () async {
      final root = Directory('.dart_tool/tmp/report-files');
      await root.create(recursive: true);
      final temporary = await root.createTemp('case-');
      addTearDown(() async {
        final resolvedRoot = await root.resolveSymbolicLinks(),
            resolved = await temporary.resolveSymbolicLinks();
        expect(
          resolved.startsWith('$resolvedRoot${Platform.pathSeparator}'),
          isTrue,
        );
        await temporary.delete(recursive: true);
      });
      final repository = PlatformReportArtifactRepository(
        directory: () async => temporary,
      );
      final result = await repository.save('a', 'report.csv', content);
      final artifact = (result as Success<ReportArtifact>).value;
      expect(await File(artifact.path!).readAsBytes(), content.bytes);
      expect(File('${artifact.path}.part').existsSync(), isFalse);
      final forged = ReportArtifact(
        ownerId: 'other-user',
        name: artifact.name,
        content: content,
        path: artifact.path,
      );
      expect(
        (await repository.delete(forged) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(File(artifact.path!).existsSync(), isTrue);
      expect(await repository.delete(artifact), isA<Success<void>>());
      expect(File(artifact.path!).existsSync(), isFalse);
    },
  );
  test(
    'directory failure and invalid path names are typed create errors',
    () async {
      final repository = PlatformReportArtifactRepository(
        directory: () =>
            Future.error(const FileSystemException('Cannot create directory')),
      );
      expect(
        (await repository.save('a', 'report.csv', content) as Failure).code,
        DomainErrorCode.reportCreateFailure,
      );
      expect(
        (await repository.save('a', '../other.csv', content) as Failure).code,
        DomainErrorCode.reportCreateFailure,
      );
    },
  );
}
