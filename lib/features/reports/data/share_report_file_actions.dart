import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';

final class ShareReportFileActions implements ReportFileActions {
  const ShareReportFileActions();
  @override
  Future<DomainResult<ReportShareOutcome>> share(
    ReportArtifact artifact, {
    ReportShareOrigin? origin,
  }) async {
    try {
      final file = XFile.fromData(
        artifact.content.bytes,
        mimeType: artifact.content.mimeType,
        name: artifact.name,
      );
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [file],
          fileNameOverrides: [artifact.name],
          sharePositionOrigin: origin == null
              ? null
              : Rect.fromLTWH(
                  origin.left,
                  origin.top,
                  origin.width,
                  origin.height,
                ),
          downloadFallbackEnabled: true,
        ),
      );
      if (result.status == ShareResultStatus.dismissed) {
        return const Success(ReportShareOutcome.dismissed);
      }
      if (result.status == ShareResultStatus.unavailable) {
        if (kIsWeb) return const Success(ReportShareOutcome.downloadStarted);
        return const Failure(DomainErrorCode.reportShareFailure);
      }
      return const Success(ReportShareOutcome.shared);
    } catch (_) {
      return const Failure(DomainErrorCode.reportShareFailure);
    }
  }
}
