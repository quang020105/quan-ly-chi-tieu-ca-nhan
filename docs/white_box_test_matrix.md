# White-box unit test matrix

Đối chiếu source thực tế sau refactor ngày 09/10/2026. Bộ test mới nằm trong
`test/unit/white_box/`. Source `lib/`, business rules, UI, Firebase data layer
và rules không thay đổi trong bước viết test. Mỗi test có tên gồm function,
hành vi và điều kiện; một row bên dưới tương ứng một `test(...)` thực sự được đăng ký.

`test/support/white_box_cases.dart` chứa input/expected/nhãn decision tường minh,
không gọi hoặc mock hàm nghiệp vụ để tạo expected. Các pure tests gọi trực tiếp
function production; expected amount, error code, trạng thái, ngày và CSV đều cố định.
Riêng processor sử dụng fake repository/session/Clock qua đúng constructor DI;
validator, date calculator, policy MONTH và draft mapper vẫn là code production.

Các nhãn decision chỉ giúp đối chiếu source và test, không phải sơ đồ CFG hoàn chỉnh.
T/F mô tả predicate trong source (đặc biệt P3/P4/P7 là predicate phủ định).
Branch của switch là từng case, exception edge là normal/catch, không ép chúng
thành một biểu thức true/false không tồn tại trong code.

## Decision dictionary và nguồn code

### 1. validateSavingsTarget, validateTransactionAmount, validateBudgetLimit

Source: [Savings](../lib/features/savings_goals/domain/savings_validation.dart),
[Transaction](../lib/features/transactions/domain/transaction_validation.dart),
[Budget](../lib/features/budgets/domain/budget_validation.dart).

Các hàm có cùng hình dạng nhưng trả mã required/notInteger riêng; A1..A5 là nhãn
cục bộ của từng hàm, không phải một function chung được mock.

| Decision | Predicate source | True | False |
| --- | --- | --- | --- |
| A1 | raw == null | Failure required | kiểm tra kiểu |
| A2 | raw is int | gọi validateVndAmount(raw) | kiểm tra String |
| A3 | raw is! String | Failure notInteger | trim String |
| A4 | value.isEmpty | Failure required | int.tryParse |
| A5 | amount == null | Failure notInteger | gọi validateVndAmount(amount) |
| M1 (helper) | amount < 1 | amountBelowMinimum | kiểm max |
| M2 (helper) | amount > 1000000000 | amountAboveMaximum | Success(amount) |

M1/M2 nằm ở public [validateVndAmount](../lib/core/utils/money_validation.dart).
Không nhầm M1/M2 là if trực tiếp trong ba wrapper. Test chạy helper thật qua
cả đường int và đường parse String; không round 1.0/1.5 thành integer.

### 2. validateContributionAmount

Source: [contribution_validation.dart](../lib/features/savings_goals/domain/contribution_validation.dart).

| Decision | Predicate source | True | False |
| --- | --- | --- | --- |
| C1 | result is Failure<int> | kiểm code | trả Success nguyên |
| C2 | result.code == amountRequired | contributionAmountRequired | kiểm notInteger |
| C3 | result.code == amountNotInteger | contributionAmountNotInteger | truyền code biên nguyên |

Result được định nghĩa bởi lời gọi validateSavingsTarget(raw) thật; A/M trong
row Contribution là nhánh ở helper Savings, không phải decision local C.

### 3. validateTransactionDate

Source: [transaction_date_validator.dart](../lib/features/transactions/domain/transaction_date_validator.dart).

TD1: `date == null` → T required / F so sánh. TD2: `comparison > 0` → T
transactionDateInFuture / F Success(date). Equal today và before today đều F
nhưng khác giá trị comparison, được tách thành hai test. `today=2026-10-08`
là input cố định, không lấy ngày máy. Calendar invalid được kiểm bởi parser/
CalendarDate.create trước function này; không dựng CalendarDate sai bằng mock.

### 4. validateCategoryForTransaction

Source: [transaction_category_validator.dart](../lib/features/transactions/domain/transaction_category_validator.dart).

TC1 category null: T notFound/F tiếp tục. TC2 owner khác: T denied/F switch.
Switch income/expense có hai case hợp lệ. TC3 (income case) type != income:
T mismatch/F break. TC4 (expense case) type != expense: T mismatch/F break.
Test owner khác còn chọn type mismatch để xác nhận owner error có ưu tiên.
Không có case “enum khác” hoặc default trong source; raw type validation ở hàm khác.

### 5. processOccurrence

Source: [recurring_transaction_processor.dart](../lib/features/recurring_transactions/domain/recurring_transaction_processor.dart).

| Decision | Predicate source | True | False |
| --- | --- | --- | --- |
| P1 | uid == null | unauthenticated | kiểm owner |
| P2 | schedule.ownerId != uid | permissionDenied | kiểm active |
| P3 | !validator.active(status) | paused | kiểm due |
| P4 | !validator.due(today,dueDate) | notDue | isProcessed lookup |
| P5 | processed is Failure<bool> | truyền lookup error | kiểm marker value |
| P6 | validator.processed(processed.value) | alreadyProcessed | kiểm endDate |
| P7 | !validator.within(dueDate,endDate) | expired | category lookup |
| P8 | checked is Failure<Category> | category error | tính next date |
| P9 | next is Failure<CalendarDate> | date error | kiểm phiên sau await |
| P10 | session.currentUser?.id != uid | unauthenticated | build draft + atomic commit |

Các nhánh helper chạy thật:

- Due comparison <0: chưa đến hạn; =0: hôm nay; >0: quá hạn.
- W1=endDate null: T within; W2=due>end: T outside/F within, gồm equal end.
- RC1=lookup Failure: T kiểm RC2=code notFound (T map notFound/F truyền code);
  F kiểm RC3=category ID mismatch; sau đó dùng validateCategoryForTransaction.
- Commit Failure/Success là output từ repository, không phải một if mới ở
  cuối thân processOccurrence. Fake atomic commit kiểm các record cùng nhau.

Assertion của processor không chỉ kiểm enum/code: nhánh trước lookup không gọi
occurrence/category; nhánh dừng trước commit có commitAttempts=0; save fail có
attempt=1 nhưng transaction/receipt/marker trống, dueDate/revision không đổi.
Success kiểm requestId/owner/amount/type/name/note/date và next date/revision.
Replay/concurrent kiểm một transaction, một receipt và một marker.

P9 được kiểm bằng ngày thật lớn nhất DateTime hỗ trợ `275760-09-13`, frequency
DAY, Clock fixture cho today=due. Calculator thật trả invalidDate khi cộng ngày
vượt representability. Đây là biên kỹ thuật đã có, không thêm business year limit
và không mock pure calculator/policy chỉ để ép vào nhánh Failure.

### 6. calculateNextDueDate

Source: [recurring_date_calculator.dart](../lib/features/recurring_transactions/domain/recurring_date_calculator.dart).

N là switch frequency: day → addRecurringDays(...,1), week → (...,7), month →
policy.nextMonth. Không có default enum ngoài day/week/month. AD có normal và
ArgumentError catch. Policy MONTH thật có MP1 month>12 (T month=1/year++),
MP2 day>lastDay (T clamp), và normal/ArgumentError catch.
Test December và January 31 thực thi cả T/F của MP1/MP2; non-leap/leap giữ
policy clamp đã có. Ngày maximum kiểm exception tự nhiên của DAY/WEEK/MONTH.

### 7. calculateBudgetStatus

Source: [budget_calculator.dart](../lib/features/budgets/domain/budget_calculator.dart).

B1 percentage<80: T normal/F tiếp. B2 percentage<100: T nearLimit/F tiếp.
B3 percentage==100: T exhausted/F exceeded. limit cố định 1.000.000 đã validate;
spent dùng 0/799999/800000/999999/1000000/1000001. Không thêm invalid limit
vào status để ép assertion: limit=0 được kiểm ở validateBudgetLimit.

### 8. calculateMonthComparison

Source: [dashboard_calculator.dart](../lib/features/dashboard/domain/dashboard_calculator.dart).

D1 previousExpense==0: T baseline zero/F có mẫu số. Trong D1=T,
D2 currentExpense==0: T noExpenses/F noBaseline, percentage=null.
Trong D1=F, D3 difference>0: T increased/F kiểm D4 difference<0:
T decreased/F unchanged. Mọi branch đi đến một constructor return chung.
Test kiểm cả state, difference, percentage và hai input totals.

### 9. validateReportFilter

Source: [report_filter_validator.dart](../lib/features/reports/domain/report_filter_validator.dart).

| Decision | Predicate source | True | False |
| --- | --- | --- | --- |
| R1 | input.fromDate == null | rangeRequired | kiểm blank from |
| R2 | fromDate.trim().isEmpty | rangeRequired | kiểm to null |
| R3 | input.toDate == null | rangeRequired | kiểm blank to |
| R4 | toDate.trim().isEmpty | rangeRequired | validate format |
| R5 | format is Failure<ReportFormat> | format error | field validation |
| R6 | checked is Failure<TransactionFilter> | field error | build ReportFilter |

RF helper là switch csv/pdf/default. Trong validateTransactionFilterFields,
F1=from parse Failure, F2=to parse Failure, F3=range Failure,
F4=transactionType!=null, F5=type validation Failure. Cả T/F khả thi của các
decision này từ ReportInput đều có data. Các null branches của parseOptionalFilterDate/
validateDateRange không thể được đến **qua report** sau R1..R4; không mock để vượt guard.
Transaction filter tests riêng vẫn kiểm optional dates.

Pure validateReportFilter chỉ xác nhận fields. Login/category ownership thuộc
ReportFilterValidator.validate/validateSelection, tiếp tục được kiểm bởi
export_report_use_case_test.dart và fake integration tests. Kết hợp income filter
với expense category có thể hợp lệ và không có kết quả; không thêm type-match rule.

### 10. escapeCsvValue

Source: [csv_cells.dart](../lib/features/reports/domain/csv_cells.dart).

E1=`!needsQuotes` trước gọi helper: T gọi requiresCsvQuotes/F giữ forced quote.
E2=`!needsQuotes` sau helper: T trả nguyên/F replace quotes + wrap.
Helper Q1..Q7 lần lượt là startsWith apostrophe+tab marker, contains comma,
contains LF, contains CR, contains quote, startsWith space, endsWith space;
mỗi T trả true, mỗi F đi tiếp, cuối false.
Chuỗi cho mỗi Qn tránh các Q trước để thực sự đi tới đúng decision.
Formula sanitization là function riêng; marker fixture là text đã sanitize,
không dùng mock sanitizer hoặc đổi nhiệm vụ của escapeCsvValue.

## C1/C2 witness và phạm vi

Matrix bên dưới cho toàn bộ test data, thay vì chỉ một ca chung chứa nhiều assert
mà không xác định nhánh. Có thể dùng các witness tối thiểu sau để lập CFG sau:

| Decision set | True/case witness | False/other case witness |
| --- | --- | --- |
| A1/A2/A3/A4/A5 | null / int min / double 1.5 / whitespace / "abc" | int min / String min / String min / String min / String min |
| M1/M2 | 0 / 1000000001, cả int và String | min (M1=F,M2=F) |
| C1/C2/C3 | null / null / 1.5 | min / 0 / 0 |
| TD1/TD2 | null / tomorrow | today / today và yesterday |
| TC1/TC2/TC3/TC4 | null / foreign owner / expense-for-income / income-for-expense | own matching category; both switch cases |
| P1..P10 | noLogin, foreignOwner, paused, notDue, readFailure, processed, expired, missingCategory, nextDateFailure, sessionChanged | today success đi qua tất cả F |
| N/AD/MP | day/week/month; max range catch; December wrap; Jan31 clamp | normal day/week/month; ordinary day/month |
| B1/B2/B3 | spent=799999 / 800000 / 1000000 | spent=800000 / 1000000 / 1000001 |
| D1/D2/D3/D4 | previous=0 / both=0 / 600 vs400 / 200 vs400 | previous=400 / 600 vs0 / 400 vs400 / 400 vs400 |
| R1..R6 | null from, whitespace from, null to, blank to, xls, bad date | valid csv/pdf filter |
| F1..F5 | bad from, bad to, reversed range, type income, type other | valid fields; null type cho F4=F |
| RF | csv, pdf, unsupported format | switch không có T/F |
| E1/E2 | unforced plain text | forced quote hoặc comma; E1=F khi forced |
| Q1..Q7 | marker / comma / LF / CR / quote / leading space / trailing space | plain Vietnamese text đi qua mọi Q=F |

C1 design: toàn bộ return/call/assignment trong 12 hàm được chọn có witness;
hai break của category switch và constructor chung month comparison cũng có
test. C2 design: mọi T/F khả thi của decision local có witness, switch có đủ
case hợp lệ. Helper được phân tích riêng như dictionary, không cộng nhầm vào
CFG local. Không gọi đây là đo C1/C2 tự động chỉ dựa trên LCOV line coverage.

## Def-use paths quan trọng hỗ trợ All-p-use

Đây là các đường definition → predicate có thể dùng khi phân tích source.
T/F được gắn theo cạnh predicate, không chỉ theo “Success/Failure” của output.
Điều kiện đường đi phải thỏa tất cả guard trước nó. Biến final không bị re-def;
biến mutable cần xét kill bởi definition sau.

| Function | Definition → p-use / c-use | Test data/path witness | Lưu ý tính khả thi |
| --- | --- | --- | --- |
| validateSavingsTarget | raw(entry)→A1/A2/A3; value=raw.trim→A4; amount=int.tryParse→A5; amount→M1/M2 qua helper | null, int min, double1.5, whitespace, malformed, String "0"/" 1 "/"1000000001" | String amount definition chỉ có sau A4=F; M2 chỉ sau M1=F |
| validateContributionAmount | result=validateSavingsTarget→C1; Failure result.code→C2/C3 | null: C1T,C2T; decimal: C1T,C2F,C3T; 0/above: C1T,C2F,C3F; min: C1F | Success không thể đến C2/C3; không ép output helper bằng mock |
| validateTransactionAmount | raw(entry)→A1/A2/A3; value→A4; parsed amount→A5→M1/M2 | cùng dataset nhưng prefix validateTransactionAmount và mã lỗi transaction riêng | cả int direct và String parsed đi tới helper; parser null không đi helper |
| validateTransactionDate | date(entry)→TD1; comparison=date.compareTo(today)→TD2 | null; tomorrow (comparison>0); today (=0); yesterday (<0) | comparison không được định nghĩa trên TD1=T; today là c-use trong compareTo |
| validateCategoryForTransaction | category(entry)→TC1; owner/type fields→TC2/TC3/TC4; transactionType(entry)→switch | null; foreign; matching/mismatching income và expense | denied không đến switch; category được trả nguyên trên success |
| processOccurrence | uid=session ID→P1/P2/P10 | noLogin; foreignOwner; sessionChanged/sessionLoggedOut; today | uid capture không bị re-def; compare sau await vẫn dùng uid đầu |
| processOccurrence | processed=await isProcessed→P5/P6 | readFailure; processed/processedOverdue; today | Failure không được cast Success để kiểm P6 |
| processOccurrence | result=category lookup→RC helper; checked=helper result→P8 | missing/loadFailure/wrongID/foreign/wrongType vs today | result là c-use trong helper; checked mới là p-use local P8 |
| processOccurrence | next=dates.next→P9; checked.value/schedule→transaction→commit | max calendar vs today; success checks dueDate/fresh name/amount/note/next | next.value/transaction là c-use tại commit; P9=T không được ghi data |
| calculateNextDueDate | frequency(entry)→N cases; month=current.month+1→MP1; day=current.day,lastDay→MP2 | DAY/WEEK/MONTH; December vs October; Jan31 vs day8 | month=1 sau wrap và day=lastDay sau clamp chỉ còn c-use vào create, không có p-use sau re-def |
| validateBudgetLimit | raw(entry)→A1/A2/A3; value→A4; parsed amount→A5→M1/M2 | null/decimal/blank/malformed/int & parsed min/max/outside | Money-case names prefix validateBudgetLimit; error namespace budget |
| calculateBudgetStatus | percentage=usage(limit,spent)→B1/B2/B3 | 799999/800000/999999/1000000/1000001, limit1e6 | một definition không bị kill; B3 chỉ khi B1F,B2F |
| calculateMonthComparison | previous(entry)→D1; current(entry)→D2; difference=current-previous→D3/D4 | both0/new baseline; increase/decrease/equal with previous400 | difference không đến D3/D4 khi previous=0 |
| calculateMonthComparison | state/percentage defined trong các nhánh→constructor return | noExpenses/null, noBaseline/null, increased/50, decreased/-50, unchanged/0 | đây là c-use/output join, không gọi là p-use vì không còn predicate đọc hai biến |
| validateReportFilter | input.from/to→R1..R4; format=validateFormat→R5; checked=fields→R6 | missing/blank; xls vs csv/pdf; invalid date/range/type vs valid | fields/format failure return trước definition filter; filter/value là c-use dựng output |
| escapeCsvValue | needsQuotes def0=alwaysQuote→E1; def0→E2 khi E1F | alwaysQuote false/true; forced quote đi E1F,E2F | def0=false bị kill khi helper re-def, không thể dùng def0 ở E2 trên đường E1T |
| escapeCsvValue | needsQuotes def1=requiresCsvQuotes→E2 | plain text helper=false→E2T; comma helper=true→E2F | cả T/F của def1→E2 có witness; escapedValue chỉ c-use trong return |

Không đồng nhất All-p-use với mọi tổ hợp input hoặc line hit. Mỗi predicate-use
khả thi từ một definition cần cạnh tương ứng; các cặp bị early return, type
guard hoặc re-definition loại trừ phải đánh dấu infeasible thay vì tạo test giả.
Các witness trên hỗ trợ việc lập def-use graph, không tuyên bố có data-flow
instrumentation tự động hoặc All-p-use coverage đã được máy chứng nhận.

## Test data matrix

151 test cases. T=True, F=False; `..` means all labels in that inclusive range. Labels are local to the function/helper listed below, not CFG node numbers.

### validateSavingsTarget

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsRequired_whenInputIsNull` | `null` | `Failure(amountRequired)` | `A1=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsRequired_whenStringIsEmpty` | `String ""` | `Failure(amountRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsRequired_whenStringIsWhitespace` | `String " \t "` | `Failure(amountRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsNotInteger_whenInputIsDecimal` | `double 1.5` | `Failure(amountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsNotInteger_whenDoubleHasWholeValue` | `double 1.0` | `Failure(amountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsNotInteger_whenInputIsBoolean` | `bool true` | `Failure(amountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsNotInteger_whenStringIsDecimal` | `String "1.5"` | `Failure(amountNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsNotInteger_whenStringIsMalformed` | `String "abc"` | `Failure(amountNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsBelowMinimum_whenAmountIsZero` | `int 0` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsBelowMinimum_whenAmountIsNegative` | `int -1` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsValid_atMinimum` | `int 1` | `Success(1)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsValid_atMaximum` | `int 1000000000` | `Success(1000000000)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsAboveMaximum_whenAmountExceedsMaximum` | `int 1000000001` | `Failure(amountAboveMaximum)` | `A1=F,A2=T; M1=F,M2=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsBelowMinimum_whenParsedAmountIsZero` | `String "0"` | `Failure(amountBelowMinimum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=T` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsValid_whenMinimumStringHasWhitespace` | `String " 1 "` | `Success(1)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsValid_whenMaximumIsString` | `String "1000000000"` | `Success(1000000000)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateSavingsTarget` | `A1..A5 + M1/M2` | `validateSavingsTarget_returnsAboveMaximum_whenParsedAmountExceedsMaximum` | `String "1000000001"` | `Failure(amountAboveMaximum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=T` |

### validateContributionAmount

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsRequired_whenInputIsNull` | `null` | `Failure(contributionAmountRequired)` | `C1=T,C2=T; called savings: A1=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsRequired_whenStringIsEmpty` | `String ""` | `Failure(contributionAmountRequired)` | `C1=T,C2=T; called savings: A1=F,A2=F,A3=F,A4=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsRequired_whenStringIsWhitespace` | `String " \t "` | `Failure(contributionAmountRequired)` | `C1=T,C2=T; called savings: A1=F,A2=F,A3=F,A4=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsNotInteger_whenInputIsDecimal` | `double 1.5` | `Failure(contributionAmountNotInteger)` | `C1=T,C2=F,C3=T; called savings: A1=F,A2=F,A3=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsNotInteger_whenDoubleHasWholeValue` | `double 1.0` | `Failure(contributionAmountNotInteger)` | `C1=T,C2=F,C3=T; called savings: A1=F,A2=F,A3=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsNotInteger_whenInputIsBoolean` | `bool true` | `Failure(contributionAmountNotInteger)` | `C1=T,C2=F,C3=T; called savings: A1=F,A2=F,A3=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsNotInteger_whenStringIsDecimal` | `String "1.5"` | `Failure(contributionAmountNotInteger)` | `C1=T,C2=F,C3=T; called savings: A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsNotInteger_whenStringIsMalformed` | `String "abc"` | `Failure(contributionAmountNotInteger)` | `C1=T,C2=F,C3=T; called savings: A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsBelowMinimum_whenAmountIsZero` | `int 0` | `Failure(amountBelowMinimum)` | `C1=T,C2=F,C3=F; called savings: A1=F,A2=T; M1=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsBelowMinimum_whenAmountIsNegative` | `int -1` | `Failure(amountBelowMinimum)` | `C1=T,C2=F,C3=F; called savings: A1=F,A2=T; M1=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsValid_atMinimum` | `int 1` | `Success(1)` | `C1=F; called savings: A1=F,A2=T; M1=F,M2=F` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsValid_atMaximum` | `int 1000000000` | `Success(1000000000)` | `C1=F; called savings: A1=F,A2=T; M1=F,M2=F` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsAboveMaximum_whenAmountExceedsMaximum` | `int 1000000001` | `Failure(amountAboveMaximum)` | `C1=T,C2=F,C3=F; called savings: A1=F,A2=T; M1=F,M2=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsBelowMinimum_whenParsedAmountIsZero` | `String "0"` | `Failure(amountBelowMinimum)` | `C1=T,C2=F,C3=F; called savings: A1=F,A2=F,A3=F,A4=F,A5=F; M1=T` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsValid_whenMinimumStringHasWhitespace` | `String " 1 "` | `Success(1)` | `C1=F; called savings: A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsValid_whenMaximumIsString` | `String "1000000000"` | `Success(1000000000)` | `C1=F; called savings: A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateContributionAmount` | `C1..C3 + A/M helper` | `validateContributionAmount_returnsAboveMaximum_whenParsedAmountExceedsMaximum` | `String "1000000001"` | `Failure(amountAboveMaximum)` | `C1=T,C2=F,C3=F; called savings: A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=T` |

### validateTransactionAmount

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsRequired_whenInputIsNull` | `null` | `Failure(transactionAmountRequired)` | `A1=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsRequired_whenStringIsEmpty` | `String ""` | `Failure(transactionAmountRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsRequired_whenStringIsWhitespace` | `String " \t "` | `Failure(transactionAmountRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsNotInteger_whenInputIsDecimal` | `double 1.5` | `Failure(transactionAmountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsNotInteger_whenDoubleHasWholeValue` | `double 1.0` | `Failure(transactionAmountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsNotInteger_whenInputIsBoolean` | `bool true` | `Failure(transactionAmountNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsNotInteger_whenStringIsDecimal` | `String "1.5"` | `Failure(transactionAmountNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsNotInteger_whenStringIsMalformed` | `String "abc"` | `Failure(transactionAmountNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsBelowMinimum_whenAmountIsZero` | `int 0` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsBelowMinimum_whenAmountIsNegative` | `int -1` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsValid_atMinimum` | `int 1` | `Success(1)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsValid_atMaximum` | `int 1000000000` | `Success(1000000000)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsAboveMaximum_whenAmountExceedsMaximum` | `int 1000000001` | `Failure(amountAboveMaximum)` | `A1=F,A2=T; M1=F,M2=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsBelowMinimum_whenParsedAmountIsZero` | `String "0"` | `Failure(amountBelowMinimum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=T` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsValid_whenMinimumStringHasWhitespace` | `String " 1 "` | `Success(1)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsValid_whenMaximumIsString` | `String "1000000000"` | `Success(1000000000)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateTransactionAmount` | `A1..A5 + M1/M2` | `validateTransactionAmount_returnsAboveMaximum_whenParsedAmountExceedsMaximum` | `String "1000000001"` | `Failure(amountAboveMaximum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=T` |

### validateBudgetLimit

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsRequired_whenInputIsNull` | `null` | `Failure(budgetLimitRequired)` | `A1=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsRequired_whenStringIsEmpty` | `String ""` | `Failure(budgetLimitRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsRequired_whenStringIsWhitespace` | `String " \t "` | `Failure(budgetLimitRequired)` | `A1=F,A2=F,A3=F,A4=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsNotInteger_whenInputIsDecimal` | `double 1.5` | `Failure(budgetLimitNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsNotInteger_whenDoubleHasWholeValue` | `double 1.0` | `Failure(budgetLimitNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsNotInteger_whenInputIsBoolean` | `bool true` | `Failure(budgetLimitNotInteger)` | `A1=F,A2=F,A3=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsNotInteger_whenStringIsDecimal` | `String "1.5"` | `Failure(budgetLimitNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsNotInteger_whenStringIsMalformed` | `String "abc"` | `Failure(budgetLimitNotInteger)` | `A1=F,A2=F,A3=F,A4=F,A5=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsBelowMinimum_whenAmountIsZero` | `int 0` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsBelowMinimum_whenAmountIsNegative` | `int -1` | `Failure(amountBelowMinimum)` | `A1=F,A2=T; M1=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsValid_atMinimum` | `int 1` | `Success(1)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsValid_atMaximum` | `int 1000000000` | `Success(1000000000)` | `A1=F,A2=T; M1=F,M2=F` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsAboveMaximum_whenAmountExceedsMaximum` | `int 1000000001` | `Failure(amountAboveMaximum)` | `A1=F,A2=T; M1=F,M2=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsBelowMinimum_whenParsedAmountIsZero` | `String "0"` | `Failure(amountBelowMinimum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=T` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsValid_whenMinimumStringHasWhitespace` | `String " 1 "` | `Success(1)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsValid_whenMaximumIsString` | `String "1000000000"` | `Success(1000000000)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F` |
| `validateBudgetLimit` | `A1..A5 + M1/M2` | `validateBudgetLimit_returnsAboveMaximum_whenParsedAmountExceedsMaximum` | `String "1000000001"` | `Failure(amountAboveMaximum)` | `A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=T` |

### validateTransactionDate

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateTransactionDate` | `TD1,TD2` | `validateTransactionDate_returnsRequired_whenDateIsNull` | `date=null,today=2026-10-08` | `Failure(transactionDateRequired)` | `TD1=T` |
| `validateTransactionDate` | `TD1,TD2` | `validateTransactionDate_returnsFutureError_whenDateIsTomorrow` | `date=2026-10-9,today=2026-10-08` | `Failure(transactionDateInFuture)` | `TD1=F,TD2=T` |
| `validateTransactionDate` | `TD1,TD2` | `validateTransactionDate_returnsValid_whenDateIsToday` | `date=2026-10-8,today=2026-10-08` | `Success(original date)` | `TD1=F,TD2=F (comparison=0)` |
| `validateTransactionDate` | `TD1,TD2` | `validateTransactionDate_returnsValid_whenDateIsBeforeToday` | `date=2026-10-7,today=2026-10-08` | `Success(original date)` | `TD1=F,TD2=F (comparison<0)` |

### validateCategoryForTransaction

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsNotFound_whenCategoryIsNull` | `category=null,categoryOwner=a,session=a,type=income` | `Failure(transactionCategoryNotFound)` | `TC1=T` |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsDenied_beforeTypeCheck_whenOwnerDiffers` | `category=expense,categoryOwner=b,session=a,type=income` | `Failure(permissionDenied)` | `TC1=F,TC2=T` |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsValid_whenIncomeCategoryMatchesIncome` | `category=income,categoryOwner=a,session=a,type=income` | `Success(original category)` | `TC1=F,TC2=F; switch=income,TC3=F` |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsTypeMismatch_whenExpenseCategoryUsedForIncome` | `category=expense,categoryOwner=a,session=a,type=income` | `Failure(transactionCategoryTypeMismatch)` | `TC1=F,TC2=F; switch=income,TC3=T` |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsValid_whenExpenseCategoryMatchesExpense` | `category=expense,categoryOwner=a,session=a,type=expense` | `Success(original category)` | `TC1=F,TC2=F; switch=expense,TC4=F` |
| `validateCategoryForTransaction` | `TC1,TC2,switch,TC3/TC4` | `validateCategoryForTransaction_returnsTypeMismatch_whenIncomeCategoryUsedForExpense` | `category=income,categoryOwner=a,session=a,type=expense` | `Failure(transactionCategoryTypeMismatch)` | `TC1=F,TC2=F; switch=expense,TC4=T` |

### processOccurrence

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsUnauthenticated_withoutOccurrenceRead_whenNoLogin` | `session=null; active due schedule` | `Failure(unauthenticated); no partial writes` | `P1=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsDenied_withoutOccurrenceRead_whenScheduleOwnerDiffers` | `session=a,owner=b` | `Failure(permissionDenied); no partial writes` | `P1=F,P2=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsPaused_withoutOccurrenceRead_whenScheduleIsPaused` | `paused,due today` | `Success(paused); state assertions in test` | `P1=F,P2=F,P3=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsNotDue_withoutOccurrenceRead_whenDueDateIsTomorrow` | `active,today=08/10/2026,due=09/10` | `Success(notDue); state assertions in test` | `P1..P3=F,P4=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsReadError_withoutCategoryRead_whenOccurrenceLookupFails` | `isProcessed=Failure(networkFailure)` | `Failure(networkFailure); no partial writes` | `P1..P4=F,P5=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsAlreadyProcessed_withoutCategoryRead_whenMarkerExists` | `isProcessed=Success(true)` | `Success(alreadyProcessed); state assertions in test` | `P1..P5=F,P6=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsAlreadyProcessed_withoutCategoryRead_whenOverdueMarkerExists` | `today=08/10,due=07/10,marker for 07/10 exists` | `Success(alreadyProcessed); state assertions in test` | `P1..P5=F,P6=T; positive due comparison` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsExpired_withoutCategoryRead_whenDueExceedsEndDate` | `due=08/10,end=07/10` | `Success(expired); state assertions in test` | `P1..P6=F,P7=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCategoryNotFound_withoutCommit_whenCategoryIsMissing` | `category lookup=Failure(notFound)` | `Failure(transactionCategoryNotFound); no partial writes` | `P1..P7=F,P8=T; RC1=T,RC2=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCategoryReadError_withoutCommit_whenCategoryLoadFails` | `category lookup=Failure(networkFailure)` | `Failure(networkFailure); no partial writes` | `P1..P7=F,P8=T; RC1=T,RC2=F` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsInvalidData_withoutCommit_whenCategoryIdDiffers` | `lookup ID=wrong,expected=e` | `Failure(invalidData); no partial writes` | `P1..P7=F,P8=T; RC1=F,RC3=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsDenied_withoutCommit_whenCategoryOwnerDiffers` | `lookup ID=e,owner=b,session=a` | `Failure(permissionDenied); no partial writes` | `P1..P7=F,P8=T; RC1=F,RC3=F; TC2=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsTypeMismatch_withoutCommit_whenCategoryIsIncomeForExpense` | `income category,expense schedule` | `Failure(transactionCategoryTypeMismatch); no partial writes` | `P1..P7=F,P8=T; RC1=F,RC3=F; TC4=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsInvalidDate_withoutCommit_whenNextDateIsUnrepresentable` | `today=due=275760-09-13,DAY` | `Failure(invalidDate); no partial writes` | `P1..P8=F,P9=T; AD=ArgumentError catch` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsUnauthenticated_withoutCommit_whenSessionChangesAfterCategoryRead` | `captured uid=a,session becomes b after lookup` | `Failure(unauthenticated); no partial writes` | `P1..P9=F,P10=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsUnauthenticated_withoutCommit_whenSessionLogsOutAfterCategoryRead` | `captured uid=a,session becomes null after lookup` | `Failure(unauthenticated); no partial writes` | `P1..P9=F,P10=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsSaveError_withoutPartialState_whenAtomicCommitFails` | `commit=Failure(networkFailure)` | `Failure(networkFailure); no partial writes` | `P1..P10=F; commit Failure` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCreated_andCommitsDueDate_whenDueIsToday` | `today=due=08/10,amount=100` | `Success(created); state assertions in test` | `P1..P10=F; commit Success` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCreated_withOriginalDueDate_whenOccurrenceIsOverdue` | `today=08/10,due=07/10` | `Success(created); state assertions in test` | `P1..P10=F; due comparison>0` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCreated_whenDueIsBeforeEndDate` | `due=08/10,end=09/10` | `Success(created); state assertions in test` | `P1..P10=F; W1=F,W2=F` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCreated_whenDueEqualsEndDate` | `due=end=08/10` | `Success(created); state assertions in test` | `P1..P10=F; W1=F,W2=F (comparison=0)` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsCreated_whenEndDateIsNull` | `due=08/10,end=null` | `Success(created); state assertions in test` | `P1..P10=F; W1=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_returnsAlreadyProcessed_andDoesNotDuplicate_whenSameOccurrenceRunsTwice` | `same schedule object processed twice` | `Success(alreadyProcessed); state assertions in test` | `first P1..P10=F; second P1..P5=F,P6=T` |
| `processOccurrence` | `P1..P10 + called helpers` | `processOccurrence_createsOneTransaction_whenSameOccurrenceRunsConcurrently` | `two concurrent calls, same occurrence key` | `[Success(created),Success(alreadyProcessed)], any order; one transaction/receipt/marker` | `P1..P10=F; atomic commit created/alreadyProcessed` |

### calculateNextDueDate

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_returnsNextDay_whenFrequencyIsDay` | `2026-10-8,day` | `Success(2026-10-9)` | `N=day; AD=normal` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_crossesYear_whenDayIsDecember31` | `2026-12-31,day` | `Success(2027-1-1)` | `N=day; AD=normal` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_returnsSevenDaysLater_whenFrequencyIsWeek` | `2026-10-28,week` | `Success(2026-11-4)` | `N=week; AD=normal` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_keepsDay_whenNextMonthHasThatDay` | `2026-10-8,month` | `Success(2026-11-8)` | `N=month; MP1=F,MP2=F` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_crossesYear_whenMonthIsDecember` | `2026-12-8,month` | `Success(2027-1-8)` | `N=month; MP1=T,MP2=F` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_clampsToFebruary28_inNonLeapYear` | `2026-1-31,month` | `Success(2026-2-28)` | `N=month; MP1=F,MP2=T` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_clampsToFebruary29_inLeapYear` | `2028-1-31,month` | `Success(2028-2-29)` | `N=month; MP1=F,MP2=T` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_returnsInvalidDate_whenNextDayExceedsCalendarRange` | `275760-9-13,day` | `Failure(invalidDate)` | `N=day; AD=ArgumentError catch` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_returnsInvalidDate_whenNextWeekExceedsCalendarRange` | `275760-9-13,week` | `Failure(invalidDate)` | `N=week; AD=ArgumentError catch` |
| `calculateNextDueDate` | `N switch + AD/MP` | `calculateNextDueDate_returnsInvalidDate_whenNextMonthExceedsCalendarRange` | `275760-9-13,month` | `Failure(invalidDate)` | `N=month; MP1=F; MP=ArgumentError catch` |

### calculateBudgetStatus

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsNormal_whenSpentIsZero` | `limit=1000000,spent=0` | `BudgetStatus.normal` | `B1=T` |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsNormal_below80Percent` | `limit=1000000,spent=799999` | `BudgetStatus.normal` | `B1=T` |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsNearLimit_at80Percent` | `limit=1000000,spent=800000` | `BudgetStatus.nearLimit` | `B1=F,B2=T` |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsNearLimit_below100Percent` | `limit=1000000,spent=999999` | `BudgetStatus.nearLimit` | `B1=F,B2=T` |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsExhausted_at100Percent` | `limit=1000000,spent=1000000` | `BudgetStatus.exhausted` | `B1=F,B2=F,B3=T` |
| `calculateBudgetStatus` | `B1,B2,B3` | `calculateBudgetStatus_returnsExceeded_above100Percent` | `limit=1000000,spent=1000001` | `BudgetStatus.exceeded` | `B1=F,B2=F,B3=F` |

### calculateMonthComparison

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsNoExpenses_whenBothMonthsAreZero` | `current=0,previous=0` | `noExpenses,difference=0,percentage=null` | `D1=T,D2=T` |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsNoBaseline_whenPreviousIsZeroAndCurrentIsPositive` | `current=600,previous=0` | `noBaseline,difference=600,percentage=null` | `D1=T,D2=F` |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsIncreased_whenCurrentExceedsPrevious` | `current=600,previous=400` | `increased,difference=200,percentage=50.0` | `D1=F,D3=T` |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsDecreased_whenCurrentIsBelowPrevious` | `current=200,previous=400` | `decreased,difference=-200,percentage=-50.0` | `D1=F,D3=F,D4=T` |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsUnchanged_whenNonzeroMonthsAreEqual` | `current=400,previous=400` | `unchanged,difference=0,percentage=0.0` | `D1=F,D3=F,D4=F` |
| `calculateMonthComparison` | `D1,D2,D3,D4` | `calculateMonthComparison_returnsDecreased_whenCurrentIsZeroAndPreviousIsPositive` | `current=0,previous=400` | `decreased,difference=-400,percentage=-100.0` | `D1=F,D3=F,D4=T` |

### validateReportFilter

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsRangeRequired_whenFromIsNull` | `from=null,to=2026-10-31,csv` | `Failure(reportDateRangeRequired)` | `R1=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsRangeRequired_whenFromIsWhitespace` | `from=" \t ",to=2026-10-31,csv` | `Failure(reportDateRangeRequired)` | `R1=F,R2=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsRangeRequired_whenToIsNull` | `from=2026-10-01,to=null,csv` | `Failure(reportDateRangeRequired)` | `R1=F,R2=F,R3=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsRangeRequired_whenToIsEmpty` | `from=2026-10-01,to="",csv` | `Failure(reportDateRangeRequired)` | `R1=F,R2=F,R3=F,R4=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsInvalidFormat_whenFormatIsUnsupported` | `2026-10-01..31,format=xls` | `Failure(invalidReportFormat)` | `R1..R4=F,R5=T; RF=default` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsInvalidDate_whenFromCalendarIsInvalid` | `from=2026-02-30,to=2026-10-31,csv` | `Failure(invalidDate)` | `R1..R5=F,R6=T; F1=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsInvalidDate_whenToCalendarIsInvalid` | `from=2026-10-01,to=2026-10-32,csv` | `Failure(invalidDate)` | `R1..R5=F,R6=T; F1=F,F2=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsReversedRange_whenFromExceedsTo` | `from=2026-10-09,to=2026-10-08,csv` | `Failure(reversedDateRange)` | `R1..R5=F,R6=T; F1=F,F2=F,F3=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsInvalidType_whenTypeIsUnsupported` | `2026-10-01..31,csv,type=other` | `Failure(invalidTransactionType)` | `R1..R5=F,R6=T; F1..F3=F,F4=T,F5=T` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsValid_whenOptionalFiltersAreNull` | `2026-10-01..31,csv,type/category=null` | `Success(parsed fields, no ownership lookup)` | `R1..R6=F; RF=csv; F1..F4=F` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsValid_whenDatesAreEqualAndFormatIsPdf` | `2026-10-08..08,pdf` | `Success(parsed fields, no ownership lookup)` | `R1..R6=F; RF=pdf; F1..F4=F` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_preservesCategoryAndIncomeType_whenFieldsAreValid` | `2026-10-01..31,csv,income,expense-category` | `Success(parsed fields, no ownership lookup)` | `R1..R6=F; F1..F3=F,F4=T,F5=F` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_preservesExpenseType_whenFieldsAreValid` | `2026-10-01..31,pdf,expense` | `Success(parsed fields, no ownership lookup)` | `R1..R6=F; F1..F3=F,F4=T,F5=F` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsRangeRequired_beforeInvalidCalendarAndFormat` | `from=bad,to=null,format=xls` | `Failure(reportDateRangeRequired)` | `R1=F,R2=F,R3=T; later checks not reached` |
| `validateReportFilter` | `R1..R6 + RF/F helpers` | `validateReportFilter_returnsInvalidFormat_beforeInvalidDate` | `from=bad,to=2026-10-31,format=xls` | `Failure(invalidReportFormat)` | `R1..R4=F,R5=T; F not reached` |

### escapeCsvValue

| Function | Decision | Test case | Input | Expected | Branch exercised |
| --- | --- | --- | --- | --- | --- |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_returnsEmpty_whenValueIsEmptyAndNotForced` | `String "",alwaysQuote=false` | `""` | `E1=T,E2=T; Q1..Q7=F` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_returnsUnchanged_whenPlainVietnameseTextNeedsNoQuotes` | `String "Tiền điện",alwaysQuote=false` | `Tiền điện` | `E1=T,E2=T; Q1..Q7=F` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_returnsQuoted_whenAlwaysQuoteIsTrue` | `String "Tiền điện",alwaysQuote=true` | `"Tiền điện"` | `E1=F,E2=F; Q not called` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_returnsQuotedEmpty_whenAlwaysQuoteIsTrue` | `String "",alwaysQuote=true` | `""` | `E1=F,E2=F; Q not called` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueContainsComma` | `String "a,b",alwaysQuote=false` | `"a,b"` | `E1=T,E2=F; Q1=F,Q2=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueContainsNewline` | `String "a\nb",alwaysQuote=false` | `"a\nb"` | `E1=T,E2=F; Q1=F,Q2=F,Q3=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueContainsCarriageReturn` | `String "a\rb",alwaysQuote=false` | `"a\rb"` | `E1=T,E2=F; Q1..Q3=F,Q4=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_doublesQuotes_whenValueContainsQuote` | `String "a\"b",alwaysQuote=false` | `"a""b"` | `E1=T,E2=F; Q1..Q4=F,Q5=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueHasLeadingSpace` | `String " text",alwaysQuote=false` | `" text"` | `E1=T,E2=F; Q1..Q5=F,Q6=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueHasTrailingSpace` | `String "text ",alwaysQuote=false` | `"text "` | `E1=T,E2=F; Q1..Q6=F,Q7=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_quotesCell_whenValueHasSanitizedFormulaMarker` | `String "'\t=1+2",alwaysQuote=false` | `"'\t=1+2"` | `E1=T,E2=F; Q1=T` |
| `escapeCsvValue` | `E1,E2 + Q1..Q7` | `escapeCsvValue_doublesQuotes_whenForcedEvenWithoutDelimiter` | `String "a\"b",alwaysQuote=true` | `"a""b"` | `E1=F,E2=F; Q not called` |

## Tái lập và kết quả chạy

```powershell
flutter analyze
flutter test
flutter test --coverage
dart run tool/generate_white_box_test_matrix.dart
```

Để chỉ xem test data mới: `flutter test test/unit/white_box --reporter expanded`.
Generated table dùng chung fixtures với tests, giúp tên/input/expected không lệch
khi cập nhật. Decision dictionary và def-use notes vẫn cần review lại nếu source đổi.

Kết quả chạy và LF/LH được cập nhật ở cuối bước. LCOV nằm tại
[coverage/lcov.info](../coverage/lcov.info). Flutter LCOV là line hits, không có
BRDA cho branch trong cấu hình này, nên matrix/source reasoning được dùng để
giải thích cạnh T/F; không diễn giải line percentage thành C2/All-p-use percentage.

Source production không sửa để test pass. Không chạy lại Firebase emulator
ở bước chỉ bổ sung unit tests; suite vẫn độc lập emulator và network Firebase.

Trong snapshot coverage của bước này, recurring_transaction_processor.dart
còn một line chưa hit: line 126 trong processDue(), nhánh xử lý lỗi đọc lại
schedule sau occurrence. Nó nằm ngoài thân processOccurrence() được ưu tiên.
Không thêm test vào chức năng khác chỉ để đổi 63/64 thành 64/64; các dòng
instrumented trong processOccurrence() đều được thực thi bởi tập test hiện có.

File tạo/sửa trong bước này:

- Tạo `test/support/white_box_cases.dart`.
- Tạo `test/unit/white_box/amount_validators_test.dart`, `transaction_validators_test.dart`,
  `calculators_test.dart`, `reports_test.dart`, `recurring_dates_test.dart`, `process_occurrence_test.dart`.
- Tạo `tool/generate_white_box_test_matrix.dart`, `docs/white_box_test_matrix.md`.
- Sửa `README.md` thêm liên kết; tái tạo `coverage/lcov.info` (ignored generated artifact).
- Các business rule và function production đã có được kiểm tra, không triển khai rule mới.

## Kết quả xác minh cuối bước

- `flutter test`: **572 tests pass**.
- `flutter test --coverage`: **572 tests pass**.

Các count trên đọc từ log chạy test thực tế. Analyze và kiểm tra source hash được báo trong kết quả cuối task.

| Source file (gồm cả helper/hàm khác trong file) | Line hit / line instrumented |
| --- | --- |
| [savings_validation.dart](../lib/features/savings_goals/domain/savings_validation.dart) | 22 / 22 |
| [contribution_validation.dart](../lib/features/savings_goals/domain/contribution_validation.dart) | 8 / 8 |
| [transaction_validation.dart](../lib/features/transactions/domain/transaction_validation.dart) | 10 / 10 |
| [transaction_date_validator.dart](../lib/features/transactions/domain/transaction_date_validator.dart) | 18 / 18 |
| [transaction_category_validator.dart](../lib/features/transactions/domain/transaction_category_validator.dart) | 13 / 13 |
| [recurring_transaction_processor.dart](../lib/features/recurring_transactions/domain/recurring_transaction_processor.dart) | 63 / 64 |
| [recurring_date_calculator.dart](../lib/features/recurring_transactions/domain/recurring_date_calculator.dart) | 25 / 25 |
| [budget_validation.dart](../lib/features/budgets/domain/budget_validation.dart) | 10 / 10 |
| [budget_calculator.dart](../lib/features/budgets/domain/budget_calculator.dart) | 32 / 32 |
| [dashboard_calculator.dart](../lib/features/dashboard/domain/dashboard_calculator.dart) | 60 / 60 |
| [report_filter_validator.dart](../lib/features/reports/domain/report_filter_validator.dart) | 46 / 46 |
| [csv_cells.dart](../lib/features/reports/domain/csv_cells.dart) | 30 / 30 |
| [money_validation.dart](../lib/core/utils/money_validation.dart) | 4 / 4 |

LF/LH ở cấp file, không phải phần trăm branch hay phần trăm def-use của mỗi function. Không yêu cầu 100% cho các hàm ngoài phạm vi; không thêm test để che số line còn thiếu.
