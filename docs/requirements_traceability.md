# Requirements traceability — Personal Expense Manager

Audit ngày 09/10/2026. Không thêm feature hoặc đổi công thức, biên tiền,
trạng thái, hay quy tắc nghiệp vụ.

**Nguồn yêu cầu:** File 1 gốc chưa có trong workspace. Cột “File 1 requirement”
dưới đây dùng nội dung người dùng đã trích/cung cấp trong chat cho từng module.
Các mã F1-* là mã truy vết nội bộ, không phải số mục trong tài liệu gốc.
Chưa thể xác nhận những nội dung File 1 chưa được cung cấp. File 2 gốc cũng chưa
có; các hàm được thiết kế để dựng CFG/C1/C2/def-use, chưa tuyên bố 100% coverage.

## Kết quả audit và sửa lỗi

Nguồn tài chính duy nhất là `users/{uid}/transactions`. Budget/dashboard/report
đọc snapshot đầy đủ mới từ repository. CRUD và processor cùng ghi collection
này; savings contributions được lưu riêng và không đi vào các calculator tài chính.

Các lỗi được sửa trong bước audit:

1. `OperationController` từng giữ lỗi của tài khoản trước khi đổi user. Hiện reset
   state theo UID và dùng session version để phản hồi muộn không ghi lại lỗi cũ.
2. Dialog danh mục chưa đóng khi đổi tài khoản. Hiện editor/delete confirmation
   đóng theo auth state; các handler lưu/xóa danh mục, giao dịch, mục tiêu,
   budget và recurring kiểm tra UID của ngữ cảnh form trước khi gọi use case.
3. Tạo danh mục/mục tiêu/đóng góp từng tạo ID mới ở lần retry API. Hiện mỗi form
   giữ requestId cho một hành động; repository dùng deterministic document/entry ID,
   đọc bản ghi hiện có trong transaction và trả conflict nếu cùng ID có payload khác.
   Retry đúng payload không reset savedAmount và không cộng đóng góp lần nữa.
   Form đóng hoặc lần đóng góp mới sau success dùng ID mới, nên vẫn cho phép
   người dùng chủ động tạo các bản ghi có nội dung giống nhau.

Đây là sửa lỗi kỹ thuật về isolation/idempotency, không phải ràng buộc tài chính mới.
Các tham số requestId mới là tùy chọn để giữ tương thích API cũ; UI production
luôn truyền ID cho những thao tác create/add này. Không thêm collection hoặc đổi
Firestore schema/rules. Giới hạn ledger/document do Firestore vẫn là giới hạn kỹ thuật
đã ghi trong [savings_contributions.md](savings_contributions.md).

## 12 luồng tích hợp bắt buộc

Fake integration dùng một `FakeTransactionRepository` chung cho tất cả consumer,
một `FakeRecurringRepository` commit vào chính store đó và một savings ledger riêng.
Tests gọi use case/controller production; không thay thế calculator bằng mock trả
kết quả sẵn. Đọc CSV dùng generator production và parse bytes thực.

| File 1 requirement / luồng audit | Dart class/function và đường liên kết | Unit test | Fake integration và emulator |
| --- | --- | --- | --- |
| FLOW-01 Add expense → list/budget/dashboard/report | `CreateTransactionUseCase`, `GetTransactionsUseCase.watch`, `TransactionMutationController.mutate`, `calculateSpent`, `GetDashboardUseCase`, `ExportReportUseCase` | [transaction_use_cases_test.dart](../test/unit/transaction_use_cases_test.dart), [budget_calculator_test.dart](../test/unit/budget_calculator_test.dart), [dashboard_use_case_test.dart](../test/unit/dashboard_use_case_test.dart), [export_report_use_case_test.dart](../test/unit/export_report_use_case_test.dart) | [business_flows_test.dart](../test/integration/business_flows_test.dart) FLOW-01; [provider_lifecycle_test.dart](../test/integration/provider_lifecycle_test.dart) controller wiring; [system_integration.test.mjs](../test/integration/system_integration.test.mjs) FLOW-01/02/03/04 |
| FLOW-02 Edit amount → các consumer dùng số mới | `UpdateTransactionUseCase`, repository update tại cùng ID; các calculator tính lại snapshot | [transaction_use_cases_test.dart](../test/unit/transaction_use_cases_test.dart), [budget_use_cases_test.dart](../test/unit/budget_use_cases_test.dart) | business_flows FLOW-02; provider_lifecycle controller edit; system_integration CRUD |
| FLOW-03 Edit ngày/category → rời nhóm cũ/vào nhóm mới, không tính hai lần | `SearchTransactionsUseCase`, `calculateSpent`, `groupExpensesByCategory`, `filterReportTransactions` | [transaction_filters_test.dart](../test/unit/transaction_filters_test.dart), [dashboard_calculator_test.dart](../test/unit/dashboard_calculator_test.dart), [report_csv_test.dart](../test/unit/report_csv_test.dart) | business_flows FLOW-03: chuyển tháng 10/food sang tháng 9/travel, exact-date AND; system_integration edit persisted date/category |
| FLOW-04 Delete → không còn trong mọi consumer | `DeleteTransactionUseCase`, `FirestoreTransactionRepository.delete`, immutable request receipt | [transaction_use_cases_test.dart](../test/unit/transaction_use_cases_test.dart) | business_flows FLOW-04 cả retry sau delete; provider_lifecycle controller delete; [transaction_rules.test.mjs](../test/integration/transaction_rules.test.mjs) fresh source/receipt; system_integration CRUD |
| FLOW-05 Recurring → transaction thường, ngày = dueDate | `RecurringTransactionProcessor.processOccurrence`, `FirestoreRecurringRepository.commitOccurrence` | [recurring_processor_test.dart](../test/unit/recurring_processor_test.dart) | business_flows FLOW-05 gồm edit/delete record sinh ra; provider_lifecycle processor refresh; system_integration occurrence |
| FLOW-06 Cùng occurrence hai lần → một transaction | `occurrenceKey`, `isProcessed`, atomic `commitOccurrence` | recurring_processor_test | business_flows FLOW-06 gọi đồng thời và gọi lại; [recurring_rules.test.mjs](../test/integration/recurring_rules.test.mjs), system_integration FLOW-05/06/12 |
| FLOW-07 Save recurring fail → không processed/không partial | `commitOccurrence`: financial + receipt + marker + schedule trong một Firestore transaction | recurring_processor_test | business_flows FLOW-07/07b fail trước commit và lost acknowledgement; recurring_rules thiếu từng phần commit; system_integration FLOW-07 |
| FLOW-08 Contribution → progress tăng, thu/chi/budget không đổi | `AddContributionUseCase`, `SavingsProgressCalculator`, `GetGoalProgressUseCase`; không gọi TransactionRepository | [savings_contributions_test.dart](../test/unit/savings_contributions_test.dart) | business_flows FLOW-08 đọc lại ba lần + CSV giữ nguyên; [savings_contribution_rules.test.mjs](../test/integration/savings_contribution_rules.test.mjs), system_integration FLOW-08 |
| FLOW-09 Switch account → không còn dữ liệu trước | UID dependency ở các provider, check session sau await; dialog owner guard | auth_profile_test, transaction_use_cases_test, dashboard_use_case_test, export_report_use_case_test | business_flows FLOW-09 cùng document ID; provider_lifecycle tất cả provider và delayed response; [session_and_save_retry_test.dart](../test/widget/session_and_save_retry_test.dart); system_integration access matrix |
| FLOW-10 Logout → reset provider dữ liệu user | `SignOutUseCase`, auth streams, `OperationController`, `ReportController.clear` | [auth_profile_test.dart](../test/unit/auth_profile_test.dart), [route_guard_test.dart](../test/unit/route_guard_test.dart) | provider_lifecycle FLOW-10 giữ subscriptions đang sống + late failure; [app_flow_test.dart](../test/widget/app_flow_test.dart); system_integration anonymous reads denied |
| FLOW-11 Storage failure → error thật, không fake zero/empty/success | `DomainResult`, repository error mapping; các provider truyền Failure | transaction_use_cases_test, budget_use_cases_test, dashboard_use_case_test, export_report_use_case_test, savings_contributions_test | business_flows FLOW-11; provider_lifecycle load error/retry; system_integration rejected atomic writes |
| FLOW-12 Retry/repeated Save → không duplicate ngoài ý muốn | transaction receipt; recurring occurrence key; form requestId cho category/goal/contribution; `OperationController.run` khóa submit | [request_id_test.dart](../test/unit/request_id_test.dart), transaction_use_cases_test, recurring_processor_test | business_flows FLOW-12/12b/12c; provider_lifecycle pending submit; session_and_save_retry widgets; [savings_contribution_ui_test.dart](../test/widget/savings_contribution_ui_test.dart); transaction_rules concurrent create; system_integration repeated commits |

## Mapping các yêu cầu từng module

Đường dẫn `domain` là `lib/features/<feature>/domain`, trừ khi nêu rõ `core`/data.
Tên test trong bảng là file tại `test/unit`; liên kết fake/emulator ở phần trên.
Không có integration test mới cho một rule chỉ validation nếu unit test hiện có
đã trực tiếp bao phủ rule đó; ghi rõ phạm vi thay vì giả định đã kiểm tra end-to-end.

| Mã / File 1 requirement đã cung cấp | Dart class/function | Unit test file | Integration tương ứng |
| --- | --- | --- | --- |
| F1-CORE-01 VND, integer tiền 1..1.000.000.000 cho transaction/budget/target/contribution | `core/utils/money_validation.dart`, `validateVndAmount`, `validateTransactionAmount`, `validateBudgetLimit`, `validateSavingsTarget`, `validateContributionAmount` | domain_validation_test.dart, transaction_validators_test.dart, budget_calculator_test.dart, savings_validation_test.dart, savings_contributions_test.dart | transaction_rules, budget_rules, savings_goal_rules, savings_contribution_rules |
| F1-CORE-02 Ngày hợp lệ và hôm nay Việt Nam; không gọi now trong domain | `CalendarDate.create`, `VietnamClock`, `FixedClock`, constructor Clock injection | domain_validation_test.dart, transaction_validators_test.dart | business_flows dùng FixedClock; transaction_rules today/yesterday/tomorrow |
| F1-AUTH-01 Đăng ký email/password, đăng nhập, reset password, logout | `RegisterUseCase`, `SignInUseCase`, `ResetPasswordUseCase`, `SignOutUseCase`, `FirebaseAuthRepository` | auth_profile_test.dart | app_flow_test; system_integration AUTH |
| F1-AUTH-02 Theo dõi phiên và route guard nghiệp vụ | `authStateProvider`, `authRedirect`, `routerProvider` | route_guard_test.dart | app_flow_test, provider_lifecycle FLOW-09/10 |
| F1-PROFILE-01 Email chỉ hiển thị, displayName sửa được | `UpdateDisplayNameUseCase`, `FirebaseProfileRepository`, `ProfilePage` | auth_profile_test.dart | app_flow_test profile switch, forms_test widget; system_integration AUTH profile/lookup |
| F1-CAT-01 CRUD danh mục, type income/expense, tên bắt buộc không có cap tự đặt | `CategoryRepository`, Create/Update/Delete/GetCategoriesUseCase, `validateCategoryName`, `validateCategoryType` | category_use_cases_test.dart | app_flow_test CRUD, session_and_save_retry; firestore_rules.test.mjs |
| F1-CAT-02 Owner lấy từ phiên, không đọc/sửa/xóa user khác | `FirestoreCategoryRepository`, `GetCategoriesUseCase` | category_use_cases_test.dart | provider_lifecycle, firestore_rules, system_integration collection matrix |
| F1-GOAL-01 CRUD mục tiêu; tên/target bắt buộc; optional deadline không thêm hạn | Create/Update/Delete/GetSavingsGoal(s)UseCase, `validateGoalName`, `validateSavingsTarget`, `validateGoalDeadline` | savings_validation_test.dart, savings_goal_use_cases_test.dart, savings_goal_codec_test.dart | savings_goals_test widget, savings_goal_rules.test.mjs |
| F1-GOAL-02 Tiền đã đạt và progress = saved/target*100, có thể vượt target | `calculateSavingsProgress`, `SavingsProgressCalculator`, `GetGoalProgressUseCase` | savings_validation_test.dart, savings_contributions_test.dart | business_flows FLOW-08, savings_contribution_ui_test |
| F1-GOAL-03 Xóa goal cùng contribution, không orphan, không transaction mới | `FirestoreSavingsGoalRepository.delete` atomic goal + ledger | savings_goal_use_cases_test.dart, savings_contributions_test.dart | business_flows FLOW-08; savings_contribution_rules và system_integration FLOW-08 |
| F1-CONTRIB-01 Login, goal tồn tại/own, amount integer dương trong biên, invalid không lưu | `AddContributionUseCase`, `validateContributionAmount`, `canContributeToGoal` | savings_contributions_test.dart | savings_contribution_rules, business_flows failures |
| F1-CONTRIB-02 saved = tổng entries, 0/50/100%, reload không cộng trùng | `calculateSavedAmount`, `SavingsProgressCalculator`; ledger riêng + summary atomic | savings_contributions_test.dart | business_flows FLOW-08/12c, savings_contribution_ui_test, savings_contribution_rules |
| F1-TX-01 CRUD transaction Thu/Chi; type chỉ income/expense | TransactionRepository, Create/Update/Delete/GetTransaction(s)UseCase, `validateTransactionType` | transaction_use_cases_test.dart, transaction_validators_test.dart | business_flows FLOW-01..04, transactions_test widget, transaction_rules |
| F1-TX-02 Amount integer và đúng biên; category bắt buộc/tồn tại/own/matching type | TransactionFieldsValidator, TransactionAmountValidator, TransactionCategoryValidator, `validateCategoryForTransaction` | transaction_validators_test.dart, transaction_use_cases_test.dart | transaction_rules validation + category deletion cùng commit |
| F1-TX-03 transactionDate bắt buộc, không sau hôm nay VN | TransactionDateValidator, `validateTransactionDate(date,today)` | transaction_validators_test.dart | transaction_rules ngày hợp lệ và key mismatch |
| F1-TX-04 Note optional, tối đa 255 ký tự, không trim nội dung | TransactionNoteValidator, `validateTransactionNote` | transaction_validators_test.dart, transaction_codec_test.dart | transaction_rules 255/256 bao gồm emoji |
| F1-TX-05 Invalid/save failure không partial và không success; repeated create idempotent | `FirestoreTransactionRepository.create`, `TransactionCodec.receipt`, `sameTransactionRequest`, `OperationController.run` | transaction_use_cases_test.dart, transaction_codec_test.dart | business_flows FLOW-11/12, transactions_test lost acknowledgement, transaction_rules atomic receipt/concurrent create |
| F1-SEARCH-01 Note case-insensitive/partial, blank không lọc | `matchesKeyword` | transaction_filters_test.dart | transaction_filters_test widget; pure rule unit test |
| F1-SEARCH-02 From/to optional độc lập, from<=to, inclusive, type/category optional, AND | TransactionFilter, ValidateTransactionFilterUseCase, `validateDateRange`, `matchesDate/Type/Category`, SearchTransactionsUseCase | transaction_filters_test.dart | business_flows FLOW-03; transaction_filters_test widget |
| F1-SEARCH-03 Category own, invalid không query, empty khác load error, latest filter only | ValidateTransactionFilterUseCase, family `transactionSearchProvider` | transaction_filters_test.dart | provider_lifecycle stale session, transaction_filters_test widget latest request/refresh/load failure |
| F1-REC-01 Một module day/week/month, active/paused, CRUD/pause/resume/next due | SaveRecurringScheduleUseCase, ChangeRecurringStatusUseCase, DeleteRecurringScheduleUseCase, RecurringSchedule | recurring_use_cases_test.dart | recurring_test widget, recurring_rules |
| F1-REC-02 Active + due + unprocessed + due<=end; kiểm tra category | `isScheduleActive`, `isDue`, `isOccurrenceAlreadyProcessed`, `isWithinSchedule`, `validateRecurringCategory`, `processOccurrence` | recurring_processor_test.dart | business_flows FLOW-05..07, recurring_rules |
| F1-REC-03 Save atomic/exactly once và tính next due sau success | `occurrenceKey`, `calculateNextDueDate`, DateRecurrencePolicy, `commitOccurrence` | recurring_processor_test.dart | business_flows FLOW-06/07/07b, recurring_rules, system_integration |
| F1-REC-04 Processor chạy sau login/resume/refresh transaction | `RecurringLifecycleAdapter`, RecurringProcessingController, TransactionsPage refresh | recurring_processor_test.dart (core) | recurring_test widget lifecycle/refresh; provider_lifecycle processor refresh |
| F1-BUD-01 Tháng/năm hợp lệ, scope bắt buộc allExpenses/category Chi own; không hạn quá khứ/tương lai | `validateBudgetPeriod`, BudgetScopeValidator, BudgetLimitValidator, SaveBudgetUseCase | budget_calculator_test.dart, budget_use_cases_test.dart | budgets_test widget, budget_rules.test.mjs |
| F1-BUD-02 spent chỉ expense đúng user/tháng/scope, không income/contribution/duplicate | `calculateSpent`, BudgetCalculator, GetBudgetProgressUseCase | budget_calculator_test.dart, budget_use_cases_test.dart | business_flows FLOW-01..08; provider_lifecycle; system_integration source |
| F1-BUD-03 remaining=limit-spent, usage=spent/limit*100; normal<80, nearLimit<100, exhausted=100, exceeded>100 | `calculateRemaining`, `calculateUsagePercentage`, `calculateBudgetStatus` | budget_calculator_test.dart (799999/800000/999999/1000000/1000001) | budgets_test widget cards/warnings; business_flows dùng tính lại |
| F1-BUD-04 Cảnh báo không chặn expense | BudgetCard presentation; Transaction use case không phụ thuộc Budget | budget_calculator_test.dart, transaction_use_cases_test.dart | business_flows financial-only writes; budgets_test widget warning |
| F1-DASH-01 Default tháng hiện tại VN hoặc range inclusive; dùng transactionDate | validateDashboardFilter, GetDashboardUseCase | dashboard_use_case_test.dart, dashboard_calculator_test.dart | dashboard_test widget filters; business_flows FLOW-03 |
| F1-DASH-02 Thu/chi/chênh lệch âm, expense by category, zero expense không chia zero | `calculateTotalIncome/TotalExpense/Difference`, `groupExpensesByCategory`, `calculateCategoryShare` | dashboard_calculator_test.dart | business_flows FLOW-01..08; dashboard_test widget empty/error |
| F1-DASH-03 So tháng hiện tại/trước, previous=0 xử lý riêng | `calculateMonthComparison`, DashboardCalculator | dashboard_calculator_test.dart | dashboard_test widget; previous=0 noBaseline không có percentageChange |
| F1-DASH-04 Latest filter/current user; mutation/recurring phản ánh ở lần tải sau; error không fake zero | family dashboardProvider, financialDataRevisionProvider | dashboard_use_case_test.dart | provider_lifecycle, dashboard_test widget latest request/switch/error |
| F1-REP-01 Login, date hợp lệ/category own/type optional, AND, full data, không metadata bí mật | ReportFilterValidator, ReportDataBuilder, `filterReportTransactions`, ExportReportUseCase | export_report_use_case_test.dart, report_csv_test.dart | business_flows FLOW-01..09/11, reports_test widget, provider_lifecycle artifact reset |
| F1-REP-02 CSV exact 5 columns, UTF-8, integer amount, escaping, formula text, empty header | CsvReportGenerator, `sanitizeCsvCell`, `escapeCsvValue` | report_csv_test.dart | business_flows parse CSV thực; reports_test preview/share widget |
| F1-REP-03 PDF title/range/totals/table, Vietnamese, pagination, no-data message, retry | PdfReportGenerator, AssetReportFontLoader, `buildReportSummary`, splitPdfCell/buildPdfTableRows | report_pdf_test.dart | reports_test widget; tool/verify_report_pdf.py kiểm PDF fixtures 2.000 record |
| F1-REP-04 Create/share/open error thật và current-user-only file | Export/ShareReportUseCase, PlatformReportArtifactRepository, ReportController, ReportPreviewPage | export_report_use_case_test.dart, report_artifact_repository_test.dart | provider_lifecycle artifact cleanup; reports_test widget retry/session |

Policy MONTH đang dùng ClampToMonthEndPolicy đã được cô lập từ bước recurring;
đó là quyết định triển khai cho ngày không tồn tại, không đổi trong audit này.
Không thể khẳng định đây là rule trong File 1 khi tài liệu gốc chưa có.

## Firestore rules: mọi collection

Profile nằm trong Firebase Auth, dashboard/report không có collection riêng.
Các document `users/{uid}` cấp gốc và mọi đường dẫn không triển khai đều bị deny.
Mọi repository lấy UID từ session, query owner và kiểm tra owner khi decode;
mọi allow trong rules bắt đầu từ auth UID khớp path UID hoặc trả false.

| Collection `users/{uid}/...` | Data adapter | Rules/invariant | Emulator test |
| --- | --- | --- | --- |
| categories | FirestoreCategoryRepository | CRUD own, owner immutable, name/type đúng | firestore_rules.test.mjs + system_integration access matrix |
| savingsGoals | FirestoreSavingsGoalRepository | Own CRUD; target int/biên; summary không sửa tùy ý; delete phải xóa ledger | savings_goal_rules.test.mjs, savings_contribution_rules.test.mjs + access matrix |
| savingsContributions | FirestoreSavingsContributionRepository | Own ledger; append-only entries; ledger/summary atomic; delete cùng goal | savings_contribution_rules.test.mjs + access matrix |
| transactions | FirestoreTransactionRepository / FirestoreRecurringRepository | Own CRUD; money/date/category/note; create cùng immutable receipt; recurring cùng marker | transaction_rules.test.mjs, recurring_rules.test.mjs + access matrix |
| transactionRequests | FirestoreTransactionRepository / FirestoreRecurringRepository | Get own, create cùng transaction; không update/delete/list | transaction_rules.test.mjs + access matrix |
| recurringSchedules | FirestoreRecurringRepository | Own CRUD; revision/status/date/frequency/category; advance có marker | recurring_rules.test.mjs + access matrix |
| recurringOccurrences | FirestoreRecurringRepository | Own get/list; create cùng financial/receipt/schedule; không update/delete | recurring_rules.test.mjs + access matrix |
| budgets | FirestoreBudgetRepository | Own CRUD, period/scope/category/limit; owner immutable | budget_rules.test.mjs + access matrix |

Trong access matrix mới: với mỗi collection, user khác/anonymous đều bị chặn
get/query/create/update/delete. Default-deny được thử ở reports/profile/unknown
và document users cấp gốc. Rules không cần thay đổi vì các assertion đều pass.
Không deploy Firebase production trong audit.

## Chạy test và giới hạn xác nhận

```powershell
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
firebase emulators:exec --config firebase.audit.json --project demo-personal-expense --only firestore,auth "node --test test/integration/*.test.mjs"
```

`firebase.audit.json` dùng cùng `firestore.rules` và cổng 8180/9199 để tránh xung
đột với emulator/app đang dùng 8080/9099; không thay cấu hình production.
Node tests chỉ chạy qua lệnh riêng với emulator hosts localhost. Dart integration
không cần Firebase SDK khởi tạo/network/emulator, nên `flutter test` chạy độc lập.

Kết quả cuối bước: analyze sạch, **406 Flutter tests pass** (gồm **22 fake
integration**, **6 unit request-ID mới**, **5 widget retry/session mới**) và
**58 Auth/Firestore emulator tests pass** (51 có trước + 7 mới, tính cả parent test).

Fake tests xác nhận orchestration/provider/calculator/generator production.
Emulator tests dùng REST/Auth token thực để xác nhận rules và dữ liệu persisted,
không giả vờ là UI hay FlutterFire SDK end-to-end trên thiết bị thật.
Không đo coverage C1/C2 toàn dự án hoặc thử OS share sheet trong bước audit này.

## File tạo/sửa trong bước audit

Tạo:

- `docs/requirements_traceability.md`, `firebase.audit.json`
- `lib/core/utils/request_id.dart`
- `test/support/business_integration_fixture.dart`, `test/support/emulator_client.mjs`
- `test/integration/business_flows_test.dart`, `provider_lifecycle_test.dart`, `system_integration.test.mjs`
- `test/unit/request_id_test.dart`, `test/widget/session_and_save_retry_test.dart`

Sửa:

- `lib/core/state/operation_controller.dart`
- `lib/features/transactions/domain/transaction_request_validation.dart`
- `lib/features/transactions/presentation/transaction_dialogs.dart`
- `lib/features/categories/domain/category_repository.dart`, `category_use_cases.dart`
- `lib/features/categories/data/firestore_category_repository.dart`
- `lib/features/categories/presentation/category_controller.dart`, `categories_page.dart`
- `lib/features/savings_goals/domain/savings_goal_repository.dart`, `savings_goal_use_cases.dart`, `savings_contribution_repository.dart`, `add_contribution_use_case.dart`
- `lib/features/savings_goals/data/firestore_savings_goal_repository.dart`, `firestore_savings_contribution_repository.dart`
- `lib/features/savings_goals/presentation/savings_goal_controller.dart`, `savings_goal_dialogs.dart`, `contribution_controller.dart`, `contribution_section.dart`
- `lib/features/budgets/presentation/budgets_page.dart`
- `lib/features/recurring_transactions/presentation/recurring_page.dart`
- `test/support/fakes.dart`, `fake_savings_goal_repository.dart`, `fake_savings_contribution_repository.dart`
- `test/widget/savings_contribution_ui_test.dart`, `README.md`

Các hàm phù hợp white-box của phần sửa: `validateDocumentRequestId` (if-return
rõ ràng), orchestration create/add use cases, nhánh existing/conflict/new record
tại repositories, và `OperationController.run` (busy/session-version/failure/success).
Các hàm domain tài chính và ứng viên chính `processOccurrence`/`calculateNextDueDate`
giữ nguyên quy tắc và tiếp tục được test qua các luồng liên kết.

## Hoàn thiện demo và UI (09/10/2026)

Không thay đổi domain rules; navigation/DatePicker/khả năng phục hồi được hoàn thiện.
Chi tiết inventory và các quyết định triển khai nằm ở [demo_readiness.md](demo_readiness.md).

| Requirement được cung cấp | Dart class/function | Widget/unit test | Integration tương ứng |
| --- | --- | --- | --- |
| Auth → Dashboard; 5 tab Dashboard/Transactions/Budgets/Savings/Settings | authRedirect, routerProvider, AppShell, SettingsPage | route_guard_test.dart; demo_happy_path_test.dart; ui_readiness_test.dart | provider_lifecycle_test.dart |
| 16 bước demo liên kết từ login đến logout | toàn bộ controllers/use cases và nguồn financial chung | demo_happy_path_test.dart, fixture FullAppFixture | business_flows_test.dart; system_integration.test.mjs |
| Loading/error/retry khi Firebase chưa sẵn sàng | AppBootstrap | ui_readiness_test.dart bootstrap case | không đọc repository trước khi init thành công |
| DatePicker và keyboard; optional deadline không bị thêm giới hạn | DateInputField và validators hiện có | ui_readiness_test.dart DatePicker/deadline; forms tests từng feature | validators/use cases unit tests |
| Account switch không lộ dữ liệu/modal cũ, kể cả picker lồng | closeSessionModal, session providers/controllers | ui_readiness_test.dart 3 regression cases; session_and_save_retry_test.dart | provider_lifecycle_test.dart |
| Responsive/accessibility cơ bản, confirmation delete | sliver lists, FormPanel, ErrorNotice, progress semantics, dialogs | ui_readiness_test.dart 320/1280px ×1,8; tap-target/label guidelines; CRUD widget tests | business_flows_test.dart delete assertions |
| CSV/PDF export thật qua UI | CsvReportGenerator, PdfReportGenerator, AssetReportFontLoader | demo_happy_path_test.dart; report_csv_test.dart; report_pdf_test.dart | business_flows_test.dart export assertions |
| Seed/debug chỉ development; không fake fallback production | debug named Firebase app, tool/seed_emulator.mjs | ui_readiness_test.dart error state; test-only FullAppFixture | development_seed.test.mjs localhost guard, rules, rerun preservation |

Các tên test file trong bảng: widget ở `test/widget`, unit ở `test/unit`, integration
ở `test/integration`. Kết quả mới nhất: 583/583 Flutter test pass và 60/60 Auth/Firestore
emulator test pass. Các số liệu ở phần audit cũ phía trên là snapshot bước đó.
