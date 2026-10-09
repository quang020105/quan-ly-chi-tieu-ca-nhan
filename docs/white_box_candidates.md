# Ứng viên kiểm thử hộp trắng từ domain source

Chuẩn bị source ngày 09/10/2026. Đây là danh mục hàm để phân tích sau,
không phải báo cáo kiểm thử hoàn chỉnh: chưa vẽ CFG, đánh số node/edge,
liệt kê đường đi độc lập hoặc tuyên bố đạt C1/C2/def-use toàn hệ thống.

Biên tiền, thứ tự lỗi, công thức, output enum, ownership, idempotency và
chính sách MONTH hiện tại được giữ nguyên. Không sửa UI, repository Firebase
hoặc Firestore rules trong bước này. Các hàm thuần nhận input qua parameter;
orchestration nhận repository/session/Clock qua constructor và không đọc UI
hay Firebase SDK trực tiếp.

Trong ghi chú dưới đây, **p-use** là dùng biến trong predicate/decision;
**c-use** là dùng trong tính toán, đối số hoặc giá trị trả về. Khi hàm gọi
helper public, cần chọn rõ phạm vi CFG: thân hàm hoặc thêm phân tích helper
riêng. Không coi nhánh trong helper là nhánh trực tiếp trong thân hàm gọi.

## Savings

### validateSavingsTarget()

Source: [savings_validation.dart](../lib/features/savings_goals/domain/savings_validation.dart).

- **Mục đích:** nhận số tiền đích VND, parse integer và chuyển sang kiểm tra biên.
- **Input:** `Object? raw` (int hoặc chuỗi cơ số 10); **output:**
  `MoneyValidationResult = DomainResult<int>`, Success(amount) hoặc
  amountRequired / amountNotInteger / amountBelowMinimum / amountAboveMaximum.
- **Decision:** raw null; raw là int; raw không phải String; chuỗi trim rỗng;
  int.tryParse trả null. Biên `<1` và `>1_000_000_000` nằm tại public
  [validateVndAmount](../lib/core/utils/money_validation.dart), không làm tròn decimal.
- **Biến chính:** `raw`, `value`, `amount`.
- **Phù hợp CFG/C1/C2:** từng lỗi có if-return riêng; đường int và đường string rõ,
  có thể phân tích biên tại helper mà không ghép điều kiện dài.
- **Data-flow:** raw → value → amount → validateVndAmount; value dùng tại
  isEmpty/tryParse; amount dùng tại null check, helper và Success của helper.

### validateContributionAmount()

Source: [contribution_validation.dart](../lib/features/savings_goals/domain/contribution_validation.dart).

- **Mục đích:** kiểm tiền đóng góp và giữ mã lỗi riêng cho trường đóng góp.
- **Input:** `Object? raw`; **output:** DomainResult<int>, contributionAmountRequired /
  contributionAmountNotInteger / lỗi biên tiền hoặc Success(amount).
- **Decision:** kết quả validateSavingsTarget là Failure; code là amountRequired;
  code là amountNotInteger; lỗi còn lại được truyền nguyên.
- **Biến chính:** `raw`, `result`, `result.code`.
- **Phù hợp CFG/C1/C2:** tách nhánh validation thất bại khỏi nhánh chuyển mã lỗi,
  không mất thông tin như một kết quả bool chung.
- **Data-flow:** raw → result; result.code là p-use chọn mã lỗi và c-use khi
  truyền Failure; nhánh thành công trả chính result, không sửa amount.

### calculateSavingsProgress()

Source: [savings_progress.dart](../lib/features/savings_goals/domain/savings_progress.dart).

- **Mục đích:** tính phần trăm đã đạt, không clamp domain result.
- **Input:** named int `savedAmount`, `targetAmount`; **output:** double progress.
- **Decision:** `targetAmount <= 0` trả 0 theo phòng vệ đã có; trường hợp còn lại
  dùng `savedAmount / targetAmount * 100`. Validation target riêng vẫn yêu cầu 1..1 tỷ.
- **Biến chính:** `savedAmount`, `targetAmount`, `progress`.
- **Phù hợp CFG/C1/C2:** một decision, hai return; không cần repository hay clock.
- **Data-flow:** targetAmount là p-use của guard và c-use của mẫu số;
  savedAmount → progress → return. Progress vượt 100 vẫn giữ nguyên.

## Transaction

### validateTransactionAmount()

Source: [transaction_validation.dart](../lib/features/transactions/domain/transaction_validation.dart).

- **Mục đích:** parse integer tiền giao dịch rồi kiểm biên.
- **Input:** `Object? raw`; **output:** DomainResult<int>, transactionAmountRequired /
  transactionAmountNotInteger / lỗi biên chung hoặc Success(amount).
- **Decision:** null; int; không phải String; trim rỗng; parse null;
  `<1` / `>1 tỷ` được phân tích tại validateVndAmount.
- **Biến chính:** `raw`, `value`, `amount`.
- **Phù hợp CFG/C1/C2:** if-return rõ cho từng loại input, không gộp lỗi thiếu,
  decimal và ngoài biên; TransactionAmountValidator chỉ là adapter gọi hàm này.
- **Data-flow:** raw → value → amount; p-use tại kiểm kiểu/rỗng/null;
  amount là c-use khi gọi helper trả kết quả.

### validateTransactionDate()

Source: [transaction_date_validator.dart](../lib/features/transactions/domain/transaction_date_validator.dart).

- **Mục đích:** yêu cầu ngày giao dịch không sau ngày hiện tại được truyền vào.
- **Input:** `CalendarDate? date`, `CalendarDate today`; **output:** Success(date)
  hoặc transactionDateRequired / transactionDateInFuture.
- **Decision:** date null; `comparison > 0`.
- **Biến chính:** `date`, `today`, `comparison`.
- **Phù hợp CFG/C1/C2:** hai guard và một return hợp lệ; không tự đọc thời gian.
  Ngày bằng today được chấp nhận. Ngày calendar không hợp lệ được chặn riêng
  bởi parseTransactionDate/CalendarDate.create, trước khi gọi hàm này.
- **Data-flow:** date và today → comparison → predicate; date → Success.
  Có thể dùng FixedClock ở caller để truyền today quanh UTC 17:00 của Việt Nam.

### validateTransactionNote()

Source: [transaction_note_validator.dart](../lib/features/transactions/domain/transaction_note_validator.dart).

- **Mục đích:** kiểm note tùy chọn và giữ nguyên nội dung.
- **Input:** `String? raw`; **output:** Success('') khi null, Success(raw) khi
  hợp lệ, hoặc transactionNoteTooLong.
- **Decision:** raw null; `length > 255`.
- **Biến chính:** `raw`, `length`; length tính bởi public transactionNoteLength,
  dùng Unicode code points theo cách đếm đã có.
- **Phù hợp CFG/C1/C2:** nhánh optional/null hiện tường minh, tách khỏi biên
  255/256; không trim whitespace hoặc đổi nội dung note.
- **Data-flow:** raw → length → p-use; raw → Success, giúp kiểm tra đầu vào được
  giữ nguyên qua các đường đi với newline/emoji/whitespace.

### validateCategoryForTransaction()

Source: [transaction_category_validator.dart](../lib/features/transactions/domain/transaction_category_validator.dart).

- **Mục đích:** kiểm category tồn tại, đúng owner và đúng loại giao dịch.
- **Input:** `Category? category`, `String ownerId`, `TransactionType transactionType`;
  **output:** Success(category) hoặc transactionCategoryNotFound /
  permissionDenied / transactionCategoryTypeMismatch.
- **Decision:** category null; owner khác; switch income/expense; so sánh
  category.type trong từng case. Raw type không hợp lệ được validator type chặn trước.
- **Biến chính:** category, category.ownerId, category.type, ownerId, transactionType.
- **Phù hợp CFG/C1/C2:** guard owner đứng trước switch; hai case có nhánh match/mismatch
  riêng. Source đã phù hợp nên giữ cấu trúc này.
- **Data-flow:** category.ownerId/type là p-use; category là c-use trong Success.
  OwnerId ở caller lấy từ session, không lấy từ TextField.

## Recurring

### isDue()

Source: [recurring_occurrence_validator.dart](../lib/features/recurring_transactions/domain/recurring_occurrence_validator.dart).

- **Mục đích:** xác định occurrence đã đến hạn.
- **Input:** CalendarDate `today`, `dueDate`; **output:** bool.
- **Decision:** `comparison < 0` trả false; còn lại true (today >= dueDate).
- **Biến chính:** today, dueDate, comparison.
- **Phù hợp CFG/C1/C2:** một decision; bool phù hợp vì đây chỉ là một predicate,
  không thay thế result đa trạng thái của processor.
- **Data-flow:** today/dueDate → comparison → p-use; so sánh bằng và quá hạn
  đều giữ output true.

### isWithinSchedule()

Source: [recurring_occurrence_validator.dart](../lib/features/recurring_transactions/domain/recurring_occurrence_validator.dart).

- **Mục đích:** kiểm dueDate nằm trong endDate tùy chọn.
- **Input:** CalendarDate dueDate, CalendarDate? endDate; **output:** bool.
- **Decision:** endDate null → true; comparison > 0 → false; còn lại true.
- **Biến chính:** dueDate, endDate, comparison.
- **Phù hợp CFG/C1/C2:** tách “không có hạn cuối” và “sau hạn cuối”; equal end
  vẫn hợp lệ; không đọc Clock.
- **Data-flow:** endDate là p-use của null guard; dueDate/endDate → comparison,
  comparison là p-use. Nhánh null không định nghĩa/sử dụng comparison.

### calculateNextDueDate()

Source: [recurring_date_calculator.dart](../lib/features/recurring_transactions/domain/recurring_date_calculator.dart).

- **Mục đích:** chọn phép tính ngày kế tiếp theo frequency.
- **Input:** CalendarDate currentDueDate, RecurringFrequency frequency,
  optional DateRecurrencePolicy policy; **output:** DomainResult<CalendarDate>.
- **Decision:** switch day / week / month. DAY gọi addRecurringDays(...,1), WEEK
  gọi (...,7), MONTH gọi policy.nextMonth. Frequency raw được validate ở chức năng save.
- **Biến chính:** currentDueDate, frequency, policy; trong helper: current/days/next.
- **Phù hợp CFG/C1/C2:** switch có ba return rõ; public addRecurringDays cho phép
  phân tích try/ArgumentError riêng. MONTH policy cũng public và được cô lập.
- **Data-flow:** currentDueDate → addRecurringDays/policy → CalendarDate kết quả;
  days → DateTime.utc → next.year/month/day. Không dùng DateTime.now.

ClampToMonthEndPolicy giữ nguyên quyết định kỹ thuật cũ: sang tháng sau, ngày
không tồn tại được clamp về ngày cuối; lần sau dùng ngày đã clamp. Các decision
riêng là month > 12, day > lastDay và ArgumentError. Không coi lựa chọn này là
một rule File 1 mới.

### RecurringTransactionProcessor.processOccurrence()

Source: [recurring_transaction_processor.dart](../lib/features/recurring_transactions/domain/recurring_transaction_processor.dart).

- **Mục đích:** orchestration xử lý đúng một occurrence, chỉ commit khi mọi kiểm tra pass.
- **Input:** RecurringSchedule schedule; dependency constructor:
  schedules/occurrences/categories/session/Clock/validator/dates. **Output:**
  Future<DomainResult<OccurrenceOutcome>>, phân biệt paused, notDue,
  alreadyProcessed, expired, created và Failure(code).
- **Decision theo thứ tự source:** uid null; owner khác; không active; chưa due;
  processed lookup Failure; đã processed; ngoài endDate; checked category Failure;
  next date Failure; session đổi. Cuối cùng gọi atomic commit và trả kết quả của repository.
- **Biến chính:** schedule, uid, processed, result, checked, next, transaction.
- **Phù hợp CFG/C1/C2:** if-return tuần tự, không có predicate ghép active/due/end/category;
  fake repository và FixedClock dựng các outcome mà không cần Flutter UI/Firebase.
  Đây là orchestration có side effect qua port, không được mô tả là pure function.
- **Data-flow:** uid được định nghĩa trước await, p-use ở owner và check phiên cuối;
  processed/result/checked/next là def từ dependency, p-use chọn Failure/Success;
  checked.value + schedule → transaction → commit. next.value là c-use tại commit.

Public validateRecurringCategoryLookup giữ các nhánh lỗi lookup/notFound,
ID mismatch rồi ownership/type. Public buildRecurringOccurrenceTransaction
chỉ map template, dueDate và tên category mới sang TransactionDraft; phù hợp
def-use của template → các field output. Atomic/idempotent save vẫn do repository
chịu trách nhiệm; source domain không tự ghi marker hay tạo partial state.

## Budget

### validateBudgetLimit()

Source: [budget_validation.dart](../lib/features/budgets/domain/budget_validation.dart).

- **Mục đích:** parse integer hạn mức và kiểm biên hệ thống.
- **Input:** Object? raw; **output:** DomainResult<int>, budgetLimitRequired /
  budgetLimitNotInteger / lỗi biên chung hoặc Success(amount).
- **Decision:** null; int; không String; trim rỗng; parse null. Min/max tại validateVndAmount.
- **Biến chính:** raw, value, amount.
- **Phù hợp CFG/C1/C2:** mỗi lỗi có một if-return; không đồng thời kiểm scope,
  month/year hoặc đọc storage.
- **Data-flow:** raw → value → amount → helper; các p-use kiểm kiểu/rỗng/null
  và c-use của amount được tách rõ.

### calculateBudgetStatus()

Source: [budget_calculator.dart](../lib/features/budgets/domain/budget_calculator.dart).

- **Mục đích:** phân loại mức dùng ngân sách.
- **Input:** int limit, spent (limit đã validate); **output:** BudgetStatus.
- **Decision:** percentage < 80 → normal; < 100 → nearLimit;
  == 100 → exhausted; còn lại exceeded. Không đổi ngưỡng hoặc chặn expense.
- **Biến chính:** limit, spent, percentage.
- **Phù hợp CFG/C1/C2:** ba if-return riêng và một return cuối, không nested ternary;
  đã có test spent 799999/800000/999999/1000000/1000001 với limit 1 triệu.
- **Data-flow:** limit/spent → calculateUsagePercentage → percentage;
  percentage là p-use tại cả ba decision.

### calculateUsagePercentage()

Source: [budget_calculator.dart](../lib/features/budgets/domain/budget_calculator.dart).

- **Mục đích:** tính `spent / limit * 100`.
- **Input:** int limit, spent; **output:** double percentage.
- **Decision:** không có if/switch nghiệp vụ; giữ assertion `limit > 0` đã có.
  App phải gọi validateBudgetLimit trước. Không thêm phòng vệ/clamp/new error ở đây.
- **Biến chính:** limit, spent, percentage.
- **Phù hợp CFG/C1/C2:** đường tính toán tuyến tính phù hợp C1; không tự thêm
  branch để làm cho hàm có C2. Assertion cần phân biệt theo build có bật asserts.
- **Data-flow:** limit là p-use tại assert và c-use ở mẫu số; spent/limit →
  percentage → return. Không cộng dồn, không làm tròn và vẫn có thể >100%.

## Dashboard

### calculateTotalIncome()

Source: [dashboard_calculator.dart](../lib/features/dashboard/domain/dashboard_calculator.dart).

- **Mục đích:** cộng income hợp lệ của user trong kỳ.
- **Input:** named Iterable<FinancialTransaction> transactions, String ownerId,
  DashboardPeriod period; **output:** int total.
- **Decision:** vòng for có/không còn item. Các decision lọc nằm tại public
  selectDashboardTransactions, gọi với type income, không giấu trong private helper.
- **Biến chính:** transactions, ownerId, period, item, total.
- **Phù hợp CFG/C1/C2:** accumulator ngắn, một vòng lặp; phân tích selector riêng
  để bao phủ owner/type/date/amount/duplicate mà không sao chép logic lọc.
- **Data-flow:** total def=0 → mỗi `total += item.draft.amount` là use + re-def
  → return; item.amount là c-use. Tập rỗng trả 0 sau khi load đã thành công.

### calculateTotalExpense()

Source: [dashboard_calculator.dart](../lib/features/dashboard/domain/dashboard_calculator.dart).

- **Mục đích:** cộng expense hợp lệ của user trong kỳ, không đọc contributions/schedules.
- **Input:** named transactions, ownerId, period như income; **output:** int total.
- **Decision:** vòng for; selector nhận type expense và xử lý eligibility riêng.
- **Biến chính:** transactions, ownerId, period, item, total.
- **Phù hợp CFG/C1/C2:** vòng cộng ngắn có đường không lặp và có lặp; giữ
  một hàm một mục tiêu thay vì gộp thu/chi/balance/category trong hàm lớn.
- **Data-flow:** total=0 → use/re-def khi cộng → return; item.amount là c-use;
  data-flow tập eligibility đi qua selector public.

Selector selectDashboardTransactions có decision: còn item trong for; owner
khác; type khác; ngoài khoảng inclusive; amount invalid; seen chứa ID. Biến
`seen` def là tập rỗng, p-use tại contains, re-def tại add; `item` dùng ở guard
và yield. Hàm `sync*` phải được consume (ví dụ toList/for) để thực thi; mỗi lần
gọi có seen riêng nên reload không cộng trùng. Đây là ứng viên bổ trợ tốt cho
CFG và def-use cùng hai hàm tổng.

### calculateMonthComparison()

Source: [dashboard_calculator.dart](../lib/features/dashboard/domain/dashboard_calculator.dart).

- **Mục đích:** so sánh currentExpense với previousExpense.
- **Input:** named int currentExpense, previousExpense; **output:** MonthComparison
  gồm totals, difference, state và percentageChange nullable.
- **Decision:** previousExpense == 0; trong nhánh đó currentExpense == 0
  chọn noExpenses/noBaseline và percentage null. Nếu có mẫu số: difference > 0,
  difference < 0, còn lại unchanged; percentage = difference/previousExpense*100.
- **Biến chính:** currentExpense, previousExpense, difference, percentage, state.
- **Phù hợp CFG/C1/C2:** decision rõ; một return chung để xem giá trị nào đi qua
  từng nhánh; tránh trả object dài lặp lại ở các nhánh zero-baseline.
- **Data-flow:** current/previous → difference; previous là p-use guard và c-use
  mẫu số; difference là p-use phân loại và c-use tính percentage. state/percentage
  có nhiều definition ở các nhánh, cùng được use tại constructor trả về.

## Reports

### validateReportFilter()

Source: [report_filter_validator.dart](../lib/features/reports/domain/report_filter_validator.dart).

- **Mục đích:** validation thuần các field của ReportInput, trước bước đọc category.
- **Input:** ReportInput (fromDate/toDate/format/type/categoryId raw);
  **output:** DomainResult<ReportFilter>, parsed filter hoặc mã lỗi required range /
  format/date/range/type. Success này xác nhận field; quyền category/login được
  kiểm riêng bởi ReportFilterValidator.validate trước khi export.
- **Decision:** from null; from trim rỗng; to null; to trim rỗng; format Failure;
  checked filter fields Failure. validateReportFormat switch csv/pdf/default;
  validateTransactionFilterFields tách parse from, parse to, range và optional type.
- **Biến chính:** input, format, checked, filter.
- **Phù hợp CFG/C1/C2:** pure function gọi trực tiếp không Firebase/session; thứ tự
  lỗi required range → format → from → to → range → type được giữ nguyên.
- **Data-flow:** input → format/checked → filter → ReportFilter output;
  format/checked là p-use của type test, `.value` là c-use dựng filter.

Các bước ownership không bị bỏ qua: ReportFilterValidator lấy uid từ session,
gọi hàm thuần, rồi validateSelection với UID đã capture. CategoryRepository
được DI; public validateTransactionFilterCategory phân biệt lookup failure,
notFound, owner mismatch, ID mismatch; cuối await kiểm tra session. Không yêu cầu
type của category trùng type filter, vì AND không có kết quả vẫn là filter hợp lệ.

### escapeCsvValue()

Source: [csv_cells.dart](../lib/features/reports/domain/csv_cells.dart).

- **Mục đích:** escape một ô CSV với comma delimiter và quote `"`.
- **Input:** String value, named bool alwaysQuote=false; **output:** String field
  giữ nguyên hoặc quote/escape. Sanitize formula là hàm riêng sanitizeCsvCell.
- **Decision:** needsQuotes ban đầu lấy alwaysQuote; nếu false gọi public
  requiresCsvQuotes; nếu vẫn false trả value; nếu true thay `"` bằng `""` rồi wrap quote.
- **Biến chính:** value, alwaysQuote, needsQuotes, escapedValue.
- **Phù hợp CFG/C1/C2:** quyết định quote nằm trong source project thay vì chỉ
  gọi library; helper predicate public có if-return riêng cho marker `'\t`, comma,
  LF, CR, quote, leading/trailing ASCII space. Giữ cùng output encoder trước đây.
- **Data-flow:** alwaysQuote → needsQuotes; requiresCsvQuotes có thể re-def needsQuotes;
  needsQuotes là p-use ở hai guard. value → escapedValue → return quoted field;
  nhánh không quote trả nguyên value. Chuỗi rỗng và tiếng Việt vẫn giữ nguyên.

Không gộp formula sanitization vào escaping: generator vẫn gọi sanitizeCsvCell
cho danh mục/note, rồi escapeCsvValue(alwaysQuote:true). CSV package vẫn dùng
ở adapter/decoder; không thay cột, BOM, integer amount hoặc cách xuống dòng file.

## Helper public và test source cần đọc cùng

| Helper/source | Phạm vi bổ trợ | Test hiện có / regression |
| --- | --- | --- |
| core/utils/money_validation.dart: validateVndAmount | Hai biên chung, int → typed result | domain_validation_test.dart, savings_validation_test.dart, transaction_validators_test.dart, budget_calculator_test.dart, savings_contributions_test.dart |
| recurring_date_calculator.dart: addRecurringDays, ClampToMonthEndPolicy.nextMonth | Calendar arithmetic, MONTH policy và exception representability | recurring_processor_test.dart |
| recurring_occurrence_validator.dart: validateRecurringCategoryLookup | Lỗi lookup, ID trước owner/type | recurring_mapping_test.dart, recurring_processor_test.dart |
| recurring_transaction_processor.dart: buildRecurringOccurrenceTransaction | Chỉ map template/dueDate/name → draft | recurring_mapping_test.dart; integration/business_flows_test.dart |
| dashboard_calculator.dart: selectDashboardTransactions | Eligibility/deduplication, lazy iteration | dashboard_calculator_test.dart |
| transactions/domain/validate_transaction_filter_use_case.dart: validateTransactionFilterFields, validateTransactionFilterCategory, validateSelection | Field validation → ownership result → session check | transaction_filters_test.dart, report_filter_test.dart, export_report_use_case_test.dart |
| reports/domain/csv_cells.dart: requiresCsvQuotes, sanitizeCsvCell | Quote decision và formula text safety riêng | report_csv_test.dart |

Các test use case/integration vẫn dùng fake repository với dữ liệu thật và
FixedClock. Bước này thêm **15 regression tests** để bảo vệ semantic của API
public đã tách: filter/error precedence, mapping recurring, selection dashboard,
và output CSV so với encoder cũ. Không tạo test exception giả hay sửa requirement
để chạy vào nhánh chưa cover. Các bộ test biên tiền/ngày/note/status đang có giữ nguyên.

## Xác minh và coverage

```powershell
flutter analyze --no-pub
flutter test --coverage --no-pub --reporter expanded
```

Kết quả: analyze không có issue, **421/421 tests pass**, gồm toàn bộ 22 fake
integration tests của bước audit. Output coverage tại
[coverage/lcov.info](../coverage/lcov.info), do Flutter tạo sau test.

LCOV hiện có SF/DA/LF/LH (file, line và số lần chạy), không có BRDA cho branch.
Đây là **line coverage quan sát được**, không tự động tương đương statement C1,
branch C2, hoặc def-use coverage. Chưa có CFG và tập test-path được gán node/edge
trong tài liệu này; các phân tích đó sẽ thực hiện sau từ source.

Firestore rules/data layer không đổi, nên không chạy lại emulator chỉ vì refactor
domain; lần audit trước đã ghi kết quả riêng tại requirements_traceability.md.
Không tuyên bố chạy lại emulator hoặc kiểm thử thiết bị thật ở bước này.

## File tạo/sửa trong bước chuẩn bị

Tạo:

- `docs/white_box_candidates.md`
- `test/unit/report_filter_test.dart`, `test/unit/recurring_mapping_test.dart`
- `coverage/lcov.info` (output sinh bởi flutter test --coverage)

Sửa domain:

- Savings: `savings_validation.dart`, `contribution_validation.dart`, `savings_progress.dart`
- Transaction: `transaction_validation.dart`, `transaction_date_validator.dart`,
  `transaction_note_validator.dart`, `validate_transaction_filter_use_case.dart`
- Recurring: `recurring_occurrence_validator.dart`, `recurring_date_calculator.dart`,
  `recurring_transaction_processor.dart`
- Budget: `budget_validation.dart`, `budget_calculator.dart`
- Dashboard: `dashboard_calculator.dart`
- Reports: `report_filter_validator.dart`, `csv_cells.dart`

Sửa tests/docs:

- `test/unit/report_csv_test.dart`, `test/unit/dashboard_calculator_test.dart`
- `README.md`

validateCategoryForTransaction giữ nguyên vì đã có null/owner/switch/mismatch
tách rõ. calculateNextDueDate giữ switch/policy, chỉ đổi helper cộng ngày từ
private sang public. Không viết lại hàm đã phù hợp chỉ để tạo thêm diff hoặc branch.
