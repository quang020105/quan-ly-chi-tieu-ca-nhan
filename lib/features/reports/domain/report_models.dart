import 'dart:typed_data';
import '../../../core/time/calendar_date.dart';
import '../../transactions/domain/financial_transaction.dart';

enum ReportFormat { csv, pdf }

enum ReportShareOutcome { shared, downloadStarted, dismissed }

final class ReportInput {
  const ReportInput({
    required this.fromDate,
    required this.toDate,
    required this.format,
    this.transactionType,
    this.categoryId,
  });
  final String? fromDate, toDate, transactionType, categoryId, format;
}

final class ReportFilter {
  const ReportFilter({
    required this.fromDate,
    required this.toDate,
    required this.format,
    this.transactionType,
    this.categoryId,
  });
  final CalendarDate fromDate, toDate;
  final TransactionType? transactionType;
  final String? categoryId;
  final ReportFormat format;
}

/// Explicit export whitelist: no authentication, IDs or session metadata.
final class ReportRow {
  const ReportRow({
    required this.date,
    required this.type,
    required this.categoryName,
    required this.amount,
    required this.note,
  });
  final CalendarDate date;
  final TransactionType type;
  final String categoryName, note;
  final int amount;
}

final class ReportSummary {
  const ReportSummary({
    required this.totalIncome,
    required this.totalExpense,
    required this.difference,
  });
  final int totalIncome, totalExpense, difference;
}

final class ReportData {
  const ReportData({
    required this.fromDate,
    required this.toDate,
    required this.rows,
    required this.summary,
  });
  final CalendarDate fromDate, toDate;
  final List<ReportRow> rows;
  final ReportSummary summary;
}

final class GeneratedReport {
  const GeneratedReport({required this.format, required this.bytes});
  final ReportFormat format;
  final Uint8List bytes;
  String get mimeType {
    if (format == ReportFormat.csv) return 'text/csv';
    return 'application/pdf';
  }
}

final class ReportArtifact {
  const ReportArtifact({
    required this.ownerId,
    required this.name,
    required this.content,
    this.path,
  });
  final String ownerId, name;
  final GeneratedReport content;
  final String? path;
}

final class ReportShareOrigin {
  const ReportShareOrigin(this.left, this.top, this.width, this.height);
  final double left, top, width, height;
}
