import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/data/transaction_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_request_validation.dart';

void main() {
  const codec = TransactionCodec();
  final date =
      (CalendarDate.create(2026, 10, 8) as Success<CalendarDate>).value;
  final draft = TransactionDraft(
    type: TransactionType.income,
    amount: 1000000000,
    categoryId: 'i',
    categoryName: 'Salary',
    transactionDate: date,
    note: ' note ',
  );
  test(
    'codec preserves int/date/note and excludes category name from request identity',
    () {
      final record =
          (codec.decode('r', codec.document('uid', 'r', draft))
                  as Success<FinancialTransaction>)
              .value;
      expect(record.draft.amount, 1000000000);
      expect(record.draft.transactionDate, date);
      expect(record.draft.note, ' note ');
      final original =
          (codec.decodeDraft(codec.payload(draft)) as Success<TransactionDraft>)
              .value;
      expect(sameTransactionRequest(original, draft), isTrue);
      expect(codec.receipt('uid', 'r', draft)['transactionId'], 'r');
    },
  );
  test(
    'codec rejects malformed storage rather than rounding or accepting invalid calendar input',
    () {
      final data = codec.document('uid', 'r', draft);
      for (final invalid in <Map<String, dynamic>>[
        {'amount': 1.5},
        {'type': 'bad'},
        {'note': List.filled(256, 'a').join()},
        {
          'transactionDate': {'year': 2026, 'month': 2, 'day': 30},
        },
        {'dateKey': 20261009},
        {'ownerId': null},
      ]) {
        expect(
          codec.decode('r', {...data, ...invalid}),
          isA<Failure<FinancialTransaction>>(),
        );
      }
    },
  );
}
