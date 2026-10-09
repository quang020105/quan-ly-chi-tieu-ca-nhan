import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/report_models.dart';
import '../domain/report_ports.dart';
import '../domain/report_filter_validator.dart';
import '../domain/export_report_use_case.dart';
import '../data/csv_report_generator.dart';
import '../data/pdf_report_generator.dart';
import '../data/report_font_loader.dart';
import '../data/report_artifact_repository.dart';
import '../data/share_report_file_actions.dart';

final reportArtifactRepositoryProvider = Provider<ReportArtifactRepository>(
  (ref) => PlatformReportArtifactRepository(),
);
final reportFileActionsProvider = Provider<ReportFileActions>(
  (ref) => const ShareReportFileActions(),
);
final csvReportGeneratorProvider = Provider<ReportGenerator>(
  (ref) => const CsvReportGenerator(),
);
final pdfReportGeneratorProvider = Provider<ReportGenerator>(
  (ref) => const PdfReportGenerator(AssetReportFontLoader()),
);
final exportReportUseCaseProvider = Provider(
  (ref) => ExportReportUseCase(
    ref.watch(transactionRepositoryProvider),
    ReportFilterValidator(
      ref.watch(categoryRepositoryProvider),
      ref.watch(authRepositoryProvider),
    ),
    ref.watch(reportArtifactRepositoryProvider),
    {
      ReportFormat.csv: ref.watch(csvReportGeneratorProvider),
      ReportFormat.pdf: ref.watch(pdfReportGeneratorProvider),
    },
    ref.watch(authRepositoryProvider),
    ref.watch(transactionRequestIdProvider),
  ),
);
final shareReportUseCaseProvider = Provider(
  (ref) => ShareReportUseCase(
    ref.watch(reportFileActionsProvider),
    ref.watch(authRepositoryProvider),
  ),
);
