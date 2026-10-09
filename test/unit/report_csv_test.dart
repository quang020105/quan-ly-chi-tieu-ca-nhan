import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/csv_cells.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_data_builder.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/csv_report_generator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';

CalendarDate date(int day) =>
    (CalendarDate.create(2026, 10, day) as Success<CalendarDate>).value;
ReportRow row(
  String note, {
  String category = 'Điện',
  TransactionType type = TransactionType.expense,
  int amount = 100,
}) => ReportRow(
  date: date(8),
  type: type,
  categoryName: category,
  amount: amount,
  note: note,
);
ReportData data(List<ReportRow> rows) => ReportData(
  fromDate: date(1),
  toDate: date(31),
  rows: rows,
  summary: buildReportSummary(rows),
);
void main() {
  test(
    'escaping preserves previous encoder output, including space/marker/forced quoting',
    () {
      const values = [
        '',
        'Tiền điện',
        ' leading',
        'trailing ',
        ' ',
        'a,b',
        'a"b',
        'a\nb',
        'a\rb',
        "'\t=SUM(1,2)",
        '\ttext',
        'a, "b"\r\nc',
        '  Tiếng Việt  ',
      ];
      for (final value in values) {
        for (final alwaysQuote in [false, true]) {
          var previousMode = QuoteMode.necessary;
          if (alwaysQuote) previousMode = QuoteMode.always;
          if (value.startsWith("'\t")) previousMode = QuoteMode.always;
          final previousOutput = CsvEncoder.encodeField(
            value,
            ',',
            '"',
            '"',
            previousMode,
            null,
            0,
            null,
          );
          expect(
            escapeCsvValue(value, alwaysQuote: alwaysQuote),
            previousOutput,
          );
        }
      }
    },
  );
  final escapes = <String, String>{
    'a,b': '"a,b"',
    'a"b': '"a""b"',
    'a\nb': '"a\nb"',
    'a\rb': '"a\rb"',
    '': '',
    'tiền điện': 'tiền điện',
  };
  for (final entry in escapes.entries) {
    test('escape ${entry.key.codeUnits}', () {
      expect(escapeCsvValue(entry.key), entry.value);
    });
  }
  for (final formula in [
    '=SUM(1,2)',
    '+cmd',
    '-1+2',
    '@SUM(1,2)',
    '  =SUM(1,2)',
    '\t=SUM(1,2)',
    '\rhello',
    '\nhello',
    '\ufeff=1',
    '\u2003=SUM(1,2)',
    '\u3000+cmd',
    '\u202e@cmd',
    '＝1+2',
    '＋1',
    '－1',
    '＠SUM(1,2)',
  ]) {
    test('unsafe cell ${formula.codeUnits} is explicit quoted text', () {
      final sanitized = sanitizeCsvCell(formula);
      expect(sanitized, "'\t$formula");
      expect(escapeCsvValue(sanitized).startsWith('"'), isTrue);
      expect(Csv().decode(escapeCsvValue(sanitized)).single.single, sanitized);
    });
  }
  test('safe empty/normal/newline-in-middle text is preserved', () {
    for (final value in [
      '',
      'Thanh toán tiền điện',
      'line1\nline2',
      ' ',
      '123',
      "'=SUM(1,2)",
    ]) {
      expect(sanitizeCsvCell(value), value);
    }
  });
  test(
    'exact headers, UTF-8 BOM, Vietnamese, integer money and CSV special characters round trip',
    () async {
      final records = [
        row('Thanh toán tiền điện, tháng 9'),
        row('Mua "gạo"'),
        row('Dòng một\nDòng hai'),
        row(''),
        row('=SUM(1,2)', category: '@Danh mục'),
      ];
      final generated =
          (await const CsvReportGenerator().generate(data(records))
                  as Success<GeneratedReport>)
              .value;
      expect(generated.bytes.take(3), [0xef, 0xbb, 0xbf]);
      final text = utf8.decode(generated.bytes);
      final rows = Csv().decode(text);
      expect(rows.first, csvReportHeaders);
      expect(rows.length, 6);
      expect(rows[1], [
        '08/10/2026',
        'Chi',
        'Điện',
        '100',
        'Thanh toán tiền điện, tháng 9',
      ]);
      expect(rows[2].last, 'Mua "gạo"');
      expect(rows[3].last, 'Dòng một\nDòng hai');
      expect(rows[4].last, '');
      expect(rows[5][2], "'\t@Danh mục");
      expect(rows[5].last, "'\t=SUM(1,2)");
      expect(text, contains(',100,'));
      expect(text, isNot(contains('100.0')));
    },
  );
  test('no transactions creates a valid header-only CSV', () async {
    final generated =
        (await const CsvReportGenerator().generate(data([]))
                as Success<GeneratedReport>)
            .value;
    expect(Csv().decode(utf8.decode(generated.bytes)), [csvReportHeaders]);
  });
  test('summary income/expense/difference includes negative result', () {
    final result = buildReportSummary([
      row('', type: TransactionType.income, amount: 50),
      row('', amount: 100),
    ]);
    expect(result.totalIncome, 50);
    expect(result.totalExpense, 100);
    expect(result.difference, -50);
  });
  test(
    'owner/date/type/category AND, inclusive endpoints and duplicate elimination',
    () {
      FinancialTransaction transaction(
        String id, {
        String owner = 'a',
        String category = 'e',
        TransactionType type = TransactionType.expense,
        int day = 8,
      }) => FinancialTransaction(
        id: id,
        ownerId: owner,
        requestId: id,
        draft: TransactionDraft(
          type: type,
          amount: 100,
          categoryId: category,
          transactionDate: date(day),
          note: '',
        ),
      );
      final filter = ReportFilter(
        fromDate: date(8),
        toDate: date(8),
        format: ReportFormat.csv,
        transactionType: TransactionType.expense,
        categoryId: 'e',
      );
      final own = transaction('own');
      final selected = filterReportTransactions(
        [
          own,
          own,
          transaction('foreign', owner: 'b'),
          transaction('other-cat', category: 'x'),
          transaction('income', type: TransactionType.income),
          transaction('before', day: 7),
          transaction('after', day: 9),
        ],
        'a',
        filter,
      );
      expect(selected.map((item) => item.id), ['own']);
      final all = filterReportTransactions(
        [transaction('a', day: 8), transaction('b', day: 9)],
        'a',
        ReportFilter(
          fromDate: date(8),
          toDate: date(9),
          format: ReportFormat.pdf,
        ),
      );
      expect(all.length, 2);
    },
  );
}
