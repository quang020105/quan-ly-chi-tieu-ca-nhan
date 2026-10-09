import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/export_report_use_case.dart';
import '../domain/report_models.dart';

class ReportPreviewPage extends ConsumerStatefulWidget {
  const ReportPreviewPage({super.key, required this.artifact});
  final ReportArtifact artifact;
  @override
  ConsumerState<ReportPreviewPage> createState() => _ReportPreviewPageState();
}

class _ReportPreviewPageState extends ConsumerState<ReportPreviewPage> {
  int revision = 0;
  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider, (_, next) {
      if (next.asData?.value?.id != widget.artifact.ownerId &&
          context.mounted) {
        Navigator.of(context).pop();
      }
    });
    final checked = validateReportArtifactOwner(
      widget.artifact,
      ref.watch(authRepositoryProvider),
    );
    Widget body;
    if (checked is Failure<void>) {
      body = Center(child: ErrorNotice(checked.code));
    } else if (widget.artifact.content.format == ReportFormat.pdf) {
      body = PdfPreview(
        key: ValueKey(revision),
        build: (_) async => widget.artifact.content.bytes,
        pdfFileName: widget.artifact.name,
        useActions: false,
        allowPrinting: false,
        allowSharing: false,
        canDebug: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        onError: (_, _) => _error(),
      );
    } else {
      body = _CsvPreview(
        key: ValueKey(revision),
        artifact: widget.artifact,
        onError: _error,
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.artifact.name)),
      body: body,
    );
  }

  Widget _error() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ErrorNotice(DomainErrorCode.reportOpenFailure),
        TextButton(
          onPressed: () => setState(() => revision++),
          child: const Text('Thử lại'),
        ),
      ],
    ),
  );
}

class _CsvPreview extends StatefulWidget {
  const _CsvPreview({super.key, required this.artifact, required this.onError});
  final ReportArtifact artifact;
  final Widget Function() onError;
  @override
  State<_CsvPreview> createState() => _CsvPreviewState();
}

class _CsvPreviewState extends State<_CsvPreview> {
  _CsvDataSource? source;
  List<String> headers = [];
  @override
  void initState() {
    super.initState();
    try {
      final rows = Csv().decode(utf8.decode(widget.artifact.content.bytes));
      headers = rows.first.map((value) => value.toString()).toList();
      source = _CsvDataSource(
        rows
            .skip(1)
            .map((row) => row.map((value) => value.toString()).toList())
            .toList(),
      );
    } catch (_) {
      source = null;
    }
  }

  @override
  void dispose() {
    source?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = source;
    if (data == null) return widget.onError();
    return SingleChildScrollView(
      child: PaginatedDataTable(
        header: Text('Báo cáo CSV · ${data.rowCount} giao dịch'),
        columns: [
          for (final header in headers) DataColumn(label: Text(header)),
        ],
        source: data,
        rowsPerPage: 10,
        showFirstLastButtons: true,
      ),
    );
  }
}

class _CsvDataSource extends DataTableSource {
  _CsvDataSource(this.rows);
  final List<List<String>> rows;
  @override
  DataRow? getRow(int index) {
    if (index >= rows.length) return null;
    return DataRow.byIndex(
      index: index,
      cells: [
        for (final value in rows[index])
          DataCell(
            SizedBox(
              width: 160,
              child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
    );
  }

  @override
  bool get isRowCountApproximate => false;
  @override
  int get rowCount => rows.length;
  @override
  int get selectedRowCount => 0;
}
