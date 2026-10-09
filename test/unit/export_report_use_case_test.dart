import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_ports.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_filter_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/export_report_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/csv_report_generator.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_report_services.dart';

class CapturingGenerator implements ReportGenerator {
  ReportData? data;
  DomainErrorCode? failure;
  void Function()? beforeReturn;
  bool empty = false;
  ReportFormat format = ReportFormat.csv;
  @override
  Future<DomainResult<GeneratedReport>> generate(ReportData data) async {
    this.data = data;
    beforeReturn?.call();
    if (failure != null) return Failure(failure!);
    return Success(
      GeneratedReport(
        format: format,
        bytes: Uint8List.fromList(empty ? [] : [1]),
      ),
    );
  }
}

ReportInput input({
  String? from = '2026-10-01',
  String? to = '2026-10-31',
  String? type,
  String? category,
  String? format = 'csv',
}) => ReportInput(
  fromDate: from,
  toDate: to,
  transactionType: type,
  categoryId: category,
  format: format,
);
void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository transactions;
  late FakeReportArtifactRepository artifacts;
  late ExportReportUseCase export;
  late FixedClock clock;
  setUp(() {
    auth = FakeAuthRepository(userA);
    categories = FakeCategoryRepository(auth)
      ..records.addAll(const [
        Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
        Category(
          id: 'i',
          ownerId: 'user-a',
          name: 'Salary',
          type: CategoryType.income,
        ),
        Category(
          id: 'foreign',
          ownerId: 'user-b',
          name: 'Private',
          type: CategoryType.expense,
        ),
      ]);
    clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    transactions = FakeTransactionRepository(auth, categories, clock);
    artifacts = FakeReportArtifactRepository();
    export = ExportReportUseCase(
      transactions,
      ReportFilterValidator(categories, auth),
      artifacts,
      {ReportFormat.csv: const CsvReportGenerator()},
      auth,
      () => 'r',
    );
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await transactions.changes.close();
  });
  final invalid = <String, ReportInput>{
    'missing from': input(from: null),
    'blank from': input(from: ''),
    'missing to': input(to: null),
    'blank to': input(to: ''),
    'invalid date': input(from: '2026-02-30'),
    'reversed': input(from: '2026-11-01'),
    'invalid type': input(type: 'other'),
    'invalid format': input(format: 'xls'),
    'missing category': input(category: 'missing'),
    'foreign category': input(category: 'foreign'),
  };
  for (final entry in invalid.entries) {
    test('${entry.key} does not query transactions or create a file', () async {
      expect(await export(entry.value), isA<Failure<ReportArtifact>>());
      expect(transactions.reads, 0);
      expect(artifacts.saves, 0);
    });
  }
  test('no login stops before all repositories', () async {
    auth.currentUser = null;
    expect(
      (await export(input()) as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(transactions.reads, 0);
    expect(categories.calls, 0);
    expect(artifacts.saves, 0);
  });
  test('category adapter cannot forge ownership', () async {
    categories.unsafeCategory = const Category(
      id: 'e',
      ownerId: 'user-b',
      name: 'Private',
      type: CategoryType.expense,
    );
    expect(
      (await export(input(category: 'e')) as Failure).code,
      DomainErrorCode.permissionDenied,
    );
    expect(artifacts.saves, 0);
  });
  test(
    'type/category contradictory AND is valid and exports empty header-only file',
    () async {
      transactions.seed(
        'user-a',
        't',
        TransactionDraft(
          type: TransactionType.expense,
          amount: 100,
          categoryId: 'e',
          transactionDate: clock.today(),
          note: '',
        ),
      );
      final artifact =
          (await export(input(type: 'income', category: 'e'))
                  as Success<ReportArtifact>)
              .value;
      expect(Csv().decode(utf8.decode(artifact.content.bytes)), [
        csvReportHeaders,
      ]);
    },
  );
  test(
    'exports entire 1500-row snapshot, all integer amounts, no secret/owner metadata',
    () async {
      for (var index = 0; index < 1500; index++) {
        transactions.seed(
          'user-a',
          '$index',
          TransactionDraft(
            type: TransactionType.expense,
            amount: 1,
            categoryId: 'e',
            categoryName: 'Điện',
            transactionDate: clock.today(),
            note: 'VN${index.toString().padLeft(4, '0')} Tiền điện',
          ),
        );
      }
      transactions.documents['user-a/0']!['password'] = 'SECRET_PASSWORD';
      transactions.documents['user-a/0']!['session'] = 'SECRET_SESSION';
      transactions.seed(
        'user-b',
        'private',
        TransactionDraft(
          type: TransactionType.expense,
          amount: 99,
          categoryId: 'e',
          transactionDate: clock.today(),
          note: 'PRIVATE_OTHER_USER',
        ),
      );
      final artifact = (await export(input()) as Success<ReportArtifact>).value;
      final text = utf8.decode(artifact.content.bytes);
      final rows = Csv().decode(text);
      expect(rows.length, 1501);
      expect(rows.skip(1).every((row) => row[3] == '1'), isTrue);
      expect(rows.skip(1).map((row) => row[4]).toSet().length, 1500);
      for (final secret in [
        'SECRET_PASSWORD',
        'SECRET_SESSION',
        'PRIVATE_OTHER_USER',
        'a@example.com',
        'user-a',
      ]) {
        expect(text, isNot(contains(secret)));
      }
    },
  );
  test(
    'load failure and create failure stay errors; retry can succeed',
    () async {
      transactions.failure = DomainErrorCode.networkFailure;
      expect(
        (await export(input()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(artifacts.saves, 0);
      transactions.failure = null;
      artifacts.failure = DomainErrorCode.reportCreateFailure;
      expect(
        (await export(input()) as Failure).code,
        DomainErrorCode.reportCreateFailure,
      );
      expect(artifacts.artifacts, isEmpty);
      artifacts.failure = null;
      expect(await export(input()), isA<Success<ReportArtifact>>());
    },
  );
  test(
    'malformed adapter cross-user transaction list cannot be exported',
    () async {
      transactions.unsafeList = [
        FinancialTransaction(
          id: 'x',
          ownerId: 'user-b',
          requestId: 'x',
          draft: TransactionDraft(
            type: TransactionType.expense,
            amount: 1,
            categoryId: 'e',
            transactionDate: clock.today(),
            note: 'Private',
          ),
        ),
      ];
      expect(
        (await export(input()) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(artifacts.saves, 0);
    },
  );
  test(
    'generation failure, empty bytes and wrong format cannot save',
    () async {
      final generator = CapturingGenerator();
      final action = ExportReportUseCase(
        transactions,
        ReportFilterValidator(categories, auth),
        artifacts,
        {ReportFormat.csv: generator},
        auth,
        () => 'r',
      );
      generator.failure = DomainErrorCode.reportGenerationFailure;
      expect(await action(input()), isA<Failure<ReportArtifact>>());
      generator.failure = null;
      generator.empty = true;
      expect(await action(input()), isA<Failure<ReportArtifact>>());
      generator.empty = false;
      generator.format = ReportFormat.pdf;
      expect(await action(input()), isA<Failure<ReportArtifact>>());
      expect(artifacts.saves, 0);
    },
  );
  test(
    'auth switch while generating prevents save; switch after save removes artifact',
    () async {
      final generator = CapturingGenerator()
        ..beforeReturn = () => auth.setUser(userB);
      final action = ExportReportUseCase(
        transactions,
        ReportFilterValidator(categories, auth),
        artifacts,
        {ReportFormat.csv: generator},
        auth,
        () => 'r',
      );
      expect(
        (await action(input()) as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      expect(artifacts.saves, 0);
      auth.setUser(userA);
      artifacts.afterSave = () => auth.setUser(userB);
      expect(
        (await export(input()) as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      expect(artifacts.artifacts, isEmpty);
      expect(artifacts.deletes, 1);
    },
  );
  test(
    'sharing is scoped; failure and dismiss are not share success',
    () async {
      final artifact = (await export(input()) as Success<ReportArtifact>).value;
      final actions = FakeReportFileActions();
      final share = ShareReportUseCase(actions, auth);
      auth.setUser(userB);
      expect(
        (await share(artifact) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(actions.calls, 0);
      auth.setUser(userA);
      actions.failure = DomainErrorCode.reportShareFailure;
      expect(
        (await share(artifact) as Failure).code,
        DomainErrorCode.reportShareFailure,
      );
      actions.failure = null;
      actions.outcome = ReportShareOutcome.dismissed;
      expect(
        (await share(artifact) as Success).value,
        ReportShareOutcome.dismissed,
      );
      actions.beforeReturn = () => auth.setUser(userB);
      expect(
        (await share(artifact) as Failure).code,
        DomainErrorCode.unauthenticated,
      );
    },
  );
}
