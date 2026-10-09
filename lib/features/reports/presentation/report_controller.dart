import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/report_models.dart';
import 'report_providers.dart';

final class ReportExportState {
  const ReportExportState({this.isRunning = false, this.artifact, this.error});
  final bool isRunning;
  final ReportArtifact? artifact;
  final DomainErrorCode? error;
}

final reportControllerProvider =
    NotifierProvider.autoDispose<ReportController, ReportExportState>(
      ReportController.new,
    );

final class ReportController extends Notifier<ReportExportState> {
  int _version = 0;
  ReportArtifact? _last;
  @override
  ReportExportState build() {
    final repository = ref.read(reportArtifactRepositoryProvider);
    ref.listen(
      authStateProvider.select((value) => value.asData?.value?.id),
      (_, _) => clear(),
    );
    ref.onDispose(() {
      _version++;
      final last = _last;
      if (last != null) unawaited(repository.delete(last));
    });
    return const ReportExportState();
  }

  void clear() {
    _version++;
    final last = _last;
    _last = null;
    if (last != null) {
      unawaited(ref.read(reportArtifactRepositoryProvider).delete(last));
    }
    state = const ReportExportState();
  }

  Future<DomainResult<ReportArtifact>> export(ReportInput input) async {
    if (state.isRunning) {
      return const Failure(DomainErrorCode.operationInProgress);
    }
    clear();
    final version = _version;
    final repository = ref.read(reportArtifactRepositoryProvider);
    state = const ReportExportState(isRunning: true);
    DomainResult<ReportArtifact> result;
    try {
      result = await ref.read(exportReportUseCaseProvider)(input);
    } catch (_) {
      result = const Failure(DomainErrorCode.reportGenerationFailure);
    }
    if (!ref.mounted || version != _version) {
      if (result is Success<ReportArtifact>) {
        await repository.delete(result.value);
      }
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (result is Failure<ReportArtifact>) {
      state = ReportExportState(error: result.code);
    } else {
      _last = (result as Success<ReportArtifact>).value;
      state = ReportExportState(artifact: _last);
    }
    return result;
  }

  Future<DomainResult<ReportShareOutcome>> share(
    ReportShareOrigin? origin,
  ) async {
    final artifact = state.artifact;
    if (artifact == null) return const Failure(DomainErrorCode.notFound);
    if (state.isRunning) {
      return const Failure(DomainErrorCode.operationInProgress);
    }
    final version = _version;
    state = ReportExportState(isRunning: true, artifact: artifact);
    DomainResult<ReportShareOutcome> result;
    try {
      result = await ref.read(shareReportUseCaseProvider)(
        artifact,
        origin: origin,
      );
    } catch (_) {
      result = const Failure(DomainErrorCode.reportShareFailure);
    }
    if (ref.mounted && version == _version) {
      if (result is Failure<ReportShareOutcome>) {
        state = ReportExportState(artifact: artifact, error: result.code);
      } else {
        state = ReportExportState(artifact: artifact);
      }
    }
    return result;
  }
}
