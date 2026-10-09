# Bàn giao Personal Expense Manager

Snapshot hoàn thiện ngày 09/10/2026. Không thêm chức năng tài chính hoặc thay đổi
domain rules trong bước này. File 1/File 2 bản gốc chưa nằm trong workspace;
phạm vi đối chiếu là các yêu cầu File 1 được người dùng trích trực tiếp trong chat.
Không tuyên bố đã kiểm chứng những nội dung của tài liệu gốc chưa được cung cấp.

## Cây thư mục

```text
ChiTieuCaNhan/
├── lib/
│   ├── main.dart
│   ├── firebase_options.dart
│   ├── app/
│   │   ├── app.dart                 Material 3, localization tiếng Việt
│   │   ├── app_shell.dart           AppBar và 5 tab
│   │   ├── bootstrap.dart           khởi tạo/loading/error/retry
│   │   ├── providers.dart           dependency injection
│   │   ├── router.dart / route_guard.dart
│   │   └── widgets.dart             form/error và đóng modal theo session
│   ├── core/
│   │   ├── auth/                   AuthSession
│   │   ├── errors/                 typed results và mã lỗi
│   │   ├── presentation/           DateInputField
│   │   ├── state/                  OperationController
│   │   ├── time/                   CalendarDate, Clock/VietnamClock/FixedClock
│   │   └── utils/                  money/form/request ID
│   └── features/
│       ├── auth/                   data/domain/presentation
│       ├── categories/             data/domain/presentation
│       ├── transactions/           data/domain/presentation
│       ├── recurring_transactions/ data/domain/presentation
│       ├── savings_goals/          data/domain/presentation (cả contributions)
│       ├── budgets/                data/domain/presentation
│       ├── dashboard/              domain/presentation
│       ├── reports/                data/domain/presentation
│       └── profile/                data/domain/presentation (cả Settings)
├── assets/fonts/                   Noto Sans regular/bold + license
├── test/
│   ├── unit/                       31 Dart test files
│   │   └── white_box/              6 file, 151 case có decision/branch metadata
│   ├── widget/                     13 Dart test files
│   │   ├── demo_happy_path_test.dart
│   │   ├── ui_readiness_test.dart
│   │   └── …                       CRUD/error/retry/session tests từng feature
│   ├── integration/                2 Dart fake integration + 8 emulator .mjs
│   └── support/                    fake ports, fixed datasets, full-app fixture
├── tool/
│   ├── seed_emulator.mjs            opt-in development, localhost only
│   ├── generate_white_box_test_matrix.dart
│   └── verify_report_pdf.py
├── docs/
│   ├── requirements_traceability.md
│   ├── white_box_candidates.md
│   ├── white_box_test_matrix.md
│   ├── demo_readiness.md
│   └── …                           tài liệu từng module và implementation decisions
├── firestore.rules
├── firebase.json / firebase.audit.json
├── pubspec.yaml / pubspec.lock
└── android/ ios/ web/ windows/ macos/ linux/
```

Dashboard đọc TransactionRepository hiện có, nên không tạo data repository hoặc
collection thống kê thứ hai. Các thư mục platform là scaffold; cấu hình Firebase
hiện có Android/Web/Windows, chưa có iOS/macOS/Linux.

## Màn hình và navigation

Login/register thành công → **Dashboard**. Khôi phục phiên có loading riêng;
lỗi auth state có màn hình thử lại. Mọi route nghiệp vụ đều có auth guard.

Bottom navigation đúng thứ tự: **Dashboard → Giao dịch → Ngân sách → Tiết kiệm
→ Cài đặt**. Các màn hình con có nút quay lại; tab chính dùng `go`, màn hình con
dùng `push` khi cần giữ trang trước. Direct route vẫn có đường về trang cha.

| Màn hình/form | Class | Route/lối vào |
| --- | --- | --- |
| Đăng nhập, đăng ký, quên mật khẩu | AuthPage, AuthForm | /login, /register, /forgot-password |
| Tổng quan, chart, filter và so sánh tháng | DashboardPage | /dashboard, trang sau login |
| Danh sách giao dịch, search/filter | TransactionsPage, TransactionFilterBar/Dialog | /transactions |
| Thêm/sửa Thu hoặc Chi | TransactionForm + editor dialog | các nút Thêm Thu/Thêm Chi/Sửa |
| Chi tiết, xóa giao dịch | TransactionDetailPage | /transactions/:id |
| Lịch định kỳ, pause/resume, xử lý đến hạn | RecurringPage, RecurringForm | /recurring, từ Giao dịch |
| Danh sách/thêm/sửa/xóa ngân sách | BudgetsPage, BudgetForm, BudgetCard | /budgets |
| Danh sách/thêm/sửa/xóa mục tiêu | SavingsGoalsPage, SavingsGoalForm | /savings-goals |
| Chi tiết, tiến độ, thêm và lịch sử đóng góp | SavingsGoalDetailPage, ContributionSection | /savings-goals/:id |
| Cài đặt/đường dẫn tính năng hiện có | SettingsPage | /settings |
| Hồ sơ, email chỉ đọc, sửa displayName | ProfilePage, ProfileForm | /profile, từ Cài đặt |
| Danh mục Thu/Chi CRUD | CategoriesPage, CategoryForm | /categories, từ Cài đặt hoặc Giao dịch |
| Chọn filter/format, export, mở/chia sẻ | ReportsPage | /reports, Cài đặt/Reports hoặc AppBar |
| Xem CSV có phân trang / xem PDF | ReportPreviewPage | sau export, nút Mở file |
| Khởi tạo và thử lại Firebase | AppBootstrap | trước khi tạo app nghiệp vụ |

## Domain services / use cases

| Module | Class/service thực tế |
| --- | --- |
| Auth | RegisterUseCase, SignInUseCase, ResetPasswordUseCase, SignOutUseCase |
| Profile | UpdateDisplayNameUseCase |
| Categories | CreateCategoryUseCase, UpdateCategoryUseCase, DeleteCategoryUseCase, GetCategoriesUseCase |
| Transactions | TransactionAmountValidator, TransactionDateValidator, TransactionNoteValidator, TransactionCategoryValidator, TransactionFieldsValidator, TransactionCategoryResolver; Create/Update/DeleteTransactionUseCase, GetTransactionsUseCase, GetTransactionUseCase; ValidateTransactionFilterUseCase, SearchTransactionsUseCase |
| Recurring | RecurringTransactionProcessor, RecurringOccurrenceValidator, RecurringDateCalculator, DateRecurrencePolicy, ClampToMonthEndPolicy; SaveRecurringScheduleUseCase, ChangeRecurringStatusUseCase, DeleteRecurringScheduleUseCase |
| Savings | Create/Update/DeleteSavingsGoalUseCase, GetSavingsGoalsUseCase, GetSavingsGoalUseCase, AddContributionUseCase, GetGoalProgressUseCase, SavingsProgressCalculator |
| Budgets | BudgetLimitValidator, BudgetScopeValidator, BudgetFieldsValidator, BudgetCalculator, SaveBudgetUseCase, DeleteBudgetUseCase, GetBudgetProgressUseCase |
| Dashboard | DashboardCalculator, GetDashboardUseCase |
| Reports | ReportFilterValidator, ReportDataBuilder, ExportReportUseCase, ShareReportUseCase; data adapters CsvReportGenerator, PdfReportGenerator, AssetReportFontLoader, ShareReportFileActions |
| Core | Clock, VietnamClock, FixedClock, CalendarDate, AuthSession, DomainResult/Success/Failure |

Business logic nằm trong domain. Widget gọi validator và controller, không tự
tính số liệu tài chính. Data adapter mới gọi Firebase hoặc platform APIs.

## Repositories và data ports

| Port | Production implementation | Nguồn dữ liệu |
| --- | --- | --- |
| AuthRepository / AuthSession | FirebaseAuthRepository | Firebase Auth |
| ProfileRepository | FirebaseProfileRepository | Firebase Auth displayName/email |
| CategoryRepository | FirestoreCategoryRepository | users/{uid}/categories |
| TransactionRepository | FirestoreTransactionRepository | users/{uid}/transactions + transactionRequests |
| RecurringScheduleRepository + RecurringOccurrenceRepository | một FirestoreRecurringRepository | recurringSchedules/recurringOccurrences và atomic financial commit |
| SavingsGoalRepository | FirestoreSavingsGoalRepository | savingsGoals |
| SavingsContributionRepository | FirestoreSavingsContributionRepository | savingsContributions, summary update atomically |
| BudgetRepository | FirestoreBudgetRepository | budgets |
| ReportArtifactRepository | PlatformReportArtifactRepository | file local trên IO; bytes có owner trên web |
| ReportGenerator | CsvReportGenerator / PdfReportGenerator | bytes dựng từ report data đã lọc |
| ReportFontLoader | AssetReportFontLoader | font TTF bundle, không tải font mạng |
| ReportFileActions | ShareReportFileActions | chia sẻ/tải qua platform adapter |

Owner lấy từ session; mọi collection Firestore bị rules ràng buộc owner. Các
receipt/occurrence chỉ đọc theo ID theo API cho phép; không tự mở quyền list.
Test fakes chỉ có ở `test/support`, app production không import chúng.

## Pure functions cho kiểm thử hộp trắng

| Nhóm | Hàm public có thể kiểm thử trực tiếp |
| --- | --- |
| Savings | validateGoalName, validateSavingsTarget, validateGoalDeadline, validateGoalOwnership, validateContributionAmount, canContributeToGoal, calculateSavedAmount, calculateSavingsProgress |
| Transaction | validateTransactionType, validateTransactionAmount, parseTransactionDate, validateTransactionDate, transactionNoteLength, validateTransactionNote, validateTransactionCategorySelection, validateCategoryForTransaction, sameTransactionRequest |
| Search/filter | validateDateRange, matchesKeyword, matchesDate, matchesType, matchesCategory, parseOptionalFilterDate, validateTransactionFilterFields, validateTransactionFilterCategory |
| Recurring | isScheduleActive, isDue, isOccurrenceAlreadyProcessed, isWithinSchedule, validateRecurringCategory, validateRecurringCategoryLookup, validateRecurringFrequency, validateRecurringInput, calculateNextDueDate, addRecurringDays, validateOccurrenceCommit, sameRecurringDraft |
| Budget | validateBudgetMonth, validateBudgetPeriod, validateBudgetLimit, validateBudgetScopeType, validateBudgetScopeSelection, validateBudgetScope, calculateSpent, calculateRemaining, calculateUsagePercentage, calculateBudgetStatus, sameBudgetDraft |
| Dashboard | selectDashboardTransactions, calculateTotalIncome, calculateTotalExpense, calculateDifference, groupExpensesByCategory, calculateCategoryShare, calculateMonthComparison, dashboardMonthPeriod, validateDashboardFilter |
| Reports | validateReportFormat, validateReportFilter, filterReportTransactions, buildReportSummary, sanitizeCsvCell, requiresCsvQuotes, escapeCsvValue, validateReportArtifactOwner |
| Core/categories/auth | validateVndAmount, validateDocumentRequestId, validateCalendarDateParts, validateFilterDateRange, isDateInInclusiveRange, validateCategoryName, validateCategoryType, validateEmailInput, validatePasswordInput |

**processOccurrence()** là orchestration bất đồng bộ, không phải pure function:
test dùng fake repository/session/clock, giữ validator/calculator thật. Đây cùng
**calculateNextDueDate()** vẫn là hai ứng viên chính của phần Recurring.
Các hàm validation/status/comparison có quyết định rõ để lập CFG/C1/C2; các biến
amount/comparison/category/uid/dueDate/next/saved/spent/percentage phục vụ def-use.
Chi tiết decision và witness All-p-use ở [candidates](white_box_candidates.md)
và [test matrix](white_box_test_matrix.md), không tạo báo cáo CFG hoàn chỉnh ở bước này.

## Kiểm tra UI

| Tình huống | Cách xử lý / evidence |
| --- | --- |
| Loading | spinner/progress, không giả tổng 0 trước dữ liệu; bootstrap/feature/widget tests |
| Empty | thông báo riêng từng list; dashboard không có Chi; CSV header-only/PDF no-data |
| Error/retry | typed error → ErrorNotice và retry; lỗi DB không chuyển thành list rỗng hoặc success |
| Validation | lỗi ở field cho form CRUD; filter/report có lỗi typed; RecurringForm gọi validator từng field |
| Save/retry | nút vô hiệu trong request; request ID ổn định và repository idempotency bảo vệ retry mạng |
| Numeric keyboard | keyboard number cho int VND/tháng/năm; không tự xóa dấu âm/dấu thập phân để biến invalid thành số khác |
| Ngày | DateInputField có DatePicker tiếng Việt và nhập tay; ngày giao dịch picker không sau today Việt Nam |
| Optional deadline | để trống được; không thêm minimum/future/maximum year vào domain validation |
| Delete | confirmation cho category/transaction/schedule/budget/goal; goal và contribution ledger xóa atomic |
| Accessibility | label/tooltip, ErrorNotice liveRegion, progress label/value; Android tap-target và labeled-control guidelines pass ở Settings/navigation |
| Responsive | 320×640 và 1280×900, text scale 1,8; mọi route chính + 5 create forms không overflow; danh sách có header cuộn |
| Session đổi trong modal | form và DatePicker con đóng cùng nhau bằng result null, tránh pop bool vào picker DateTime? |
| Success notification | tạo mục tiêu/danh mục nằm ở header, không bị Snackbar che khi chuyển tab |
| PDF font | bộ nạp asset await từng font, xử lý cả Future/SynchronousFuture; happy path dùng adapter thật |

Các kiểm tra accessibility là mức cơ bản trên các màn hình đã nêu; không tuyên
bố đã kiểm toán toàn bộ tương phản hay sử dụng screen reader trên thiết bị thật.

## Happy path 16 bước

`test/widget/demo_happy_path_test.dart` đi qua UI/router/controllers thật, start
ở app production home `/dashboard`. Repository fake chia sẻ cùng financial
store, Savings dùng ledger riêng. Không mock pure functions, recurring processor,
CSV/PDF generator hoặc production font loader; chỉ fake Firebase, file storage và
native share ports. Mọi record do thao tác UI tạo từ store rỗng.

| Bước | Thao tác / assertion |
| --- | --- |
| 1 | login → /dashboard; đúng 5 destination, Thu/Chi ban đầu 0 |
| 2 | tạo danh mục Chi Điện sinh hoạt, owner=user-a |
| 3 | thêm Chi 200.000, note tiền điện; một financial record |
| 4 | search “ĐiỆn” khớp note; keyword không khớp có empty state |
| 5–6 | tạo budget 1.000.000 all expenses; spent=200.000 |
| 7 | Dashboard totalExpense=200.000, totalIncome=0 |
| 8–10 | goal target=1.000.000, contribution=500.000 → 50%; financial count=1, Thu/Chi/budget không đổi |
| 11–12 | tạo expense schedule 50.000 due=today; processor thật chạy sau save, marker=1, financial count=2; chạy lại không thêm record |
| 13 | Dashboard/budget expense=250.000 |
| 14 | CSV thật: đúng header, 2 record, amounts nguyên; mở preview và share port |
| 15 | PDF thật với font bundle: artifact bắt đầu %PDF, bytes có nội dung |
| 16 | logout → login, auth null, report artifact null, không còn navigation nghiệp vụ |

Tests từng feature/fake integration vẫn kiểm tra edit amount/date/category,
delete, biên tiền/note/ngày, lỗi storage, lost acknowledgement, stale responses,
session/logout và rules. PDF no-data/nhiều trang/dữ liệu tiếng Việt có unit tests
và script QA text/render đã có từ bước Reports.

## Test summary

| Lệnh/kiểm tra | Kết quả |
| --- | --- |
| flutter analyze | pass, No issues found |
| flutter test | 583/583 pass |
| flutter test --coverage | 583/583 pass, LCOV 4.114/5.134 dòng = 80,13% |
| Auth/Firestore emulator + node --test | 60/60 pass, rules hiện tại và seed development |
| flutter build web --release | pass, artifact build/web |
| Smoke test qua trình duyệt + Firebase SDK thật | login → Dashboard: Thu 10.000.000, Chi 450.000, chênh lệch 9.550.000; budget spent 450.000/limit 1.000.000 =45%; reload localhost giữ session/totals; logout về login, không còn tab nghiệp vụ |
| Responsive/accessibility | 320×640 và 1280×900, chữ ×1,8; labeled tap-target + Android tap-target guidelines pass |

Bộ Flutter có 46 Dart test files (31 unit, 13 widget, 2 fake integration),
thêm 11 test so với snapshot 572 của bước trước. Emulator có 8 `.test.mjs`,
60 test kể cả nhóm cha theo cách đếm Node TAP; thêm 2 seed tests.
Emulator audit dùng cổng 17180/19199; bản rules dùng cho cấu hình tạm được
đối chiếu SHA-256 giống hệt firestore.rules trong workspace.

`integration_test` chưa có package hoặc thư mục được cấu hình, nên không gọi
`flutter test integration_test` vào một đường dẫn không tồn tại. Fake integration
đã nằm trong `flutter test`; Auth/Firestore emulator chạy riêng, không làm suite
Flutter phụ thuộc Java, Firebase CLI hoặc service đang chạy.

Logs generated trong `.dart_tool`: final-analyze.log, final-all-tests.log,
final-coverage.log, final-emulator-tests.log. LCOV ở `coverage/lcov.info` (ignored).
Ảnh smoke test thật ở `.dart_tool/demo-dashboard.jpg` (generated, dữ liệu local
emulator); không đưa ảnh/seed vào production app bundle.
Line coverage không phải chứng nhận C2 hoặc All-p-use; không thêm test vô nghĩa
để ép 100%.

## Các yêu cầu File 1 đã đáp ứng trong phạm vi được cung cấp

| Yêu cầu | Nơi triển khai / xác nhận |
| --- | --- |
| Auth email/password, reset, logout, session, guard | FirebaseAuthRepository, AuthUseCases, router/guard; auth/form/session tests |
| Profile displayName, email chỉ đọc | FirebaseProfileRepository, ProfileForm; profile tests |
| Category CRUD income/expense, own user | CategoryUseCases/repository/rules; unit/widget/emulator |
| Transaction int VND 1..1 tỷ, category bắt buộc/đúng owner/type, ngày ≤today VN, note≤255 | validators/use cases/repository/rules; boundary tests + white-box matrix |
| CRUD và chống double-submit/retry, không partial save | stable request ID + atomic immutable receipt; fake/emulator integration |
| Search note case-insensitive/partial, date inclusive/independent optional, AND filters | filter validator/predicates/search use case; stale-response tests |
| Một recurring module active/due/end/unprocessed/valid category | processor if-return; atomic 4-record commit, deterministic occurrenceKey; unit/emulator |
| Giao dịch recurring dùng trong budget/dashboard/report | chung TransactionRepository/collection; business integration + demo bước 11–15 |
| Savings CRUD, target int 1..1 tỷ, optional deadline, own user | savings validators/use cases/rules; boundary tests |
| Contributions nguyên dương/biên tiền, atomic, tổng/progress không lặp | contribution repository/calculator, no orphan on delete; unit/fake/emulator |
| Contribution không tạo Transaction, không đổi Thu/Chi/budget | riêng ledger; integration và demo bước 8–10 |
| Budget tháng/năm/scope expense, công thức/status 80/100, chỉ warning | calculator/validators; boundary datasets, edit/delete/recurring reload tests |
| Dashboard current month/range, transactionDate, owner, âm được, category shares/zero | calculator + providers/filter; unit/widget/fake integration |
| CSV đúng 5 cột, UTF-8/int/escape/formula safety, header-only empty | CsvReportGenerator/csv cells; unit + demo |
| PDF title/range/totals/table/tiếng Việt/pages/no-data/retry | PdfReportGenerator + Noto asset fonts; unit + demo |
| Load/save failure là lỗi thật; account switch/logout reset | guarded repositories, versioned controllers, autoDispose/session providers; lifecycle/UI/modal tests |
| Owner security mọi collection | firestore.rules + system_integration.test.mjs; 60 emulator tests |
| UI loading/empty/error/retry/input/date/delete/responsive/navigation | widget suite và ui_readiness_test.dart |

Traceability đầy đủ từng requirement → source/test nằm ở
[requirements_traceability.md](requirements_traceability.md).

## Implementation decisions

Các lựa chọn dưới đây là quyết định triển khai vì File 1 được cung cấp chưa quy
định chi tiết, **không phải yêu cầu mới của tài liệu**. Không sửa biên tiền,
công thức/status đã được người dùng nêu.

1. MONTH dùng DateRecurrencePolicy/ClampToMonthEndPolicy: ngày không tồn tại
   được lấy cuối tháng kế tiếp, ví dụ 31/01 → 28/02 → 28/03. Policy cô lập, rules
   tương ứng; thay policy cần cập nhật đồng bộ. Catch-up xử lý từng occurrence
   tuần tự; chưa dùng platform scheduler khi app đóng.
2. So sánh tháng dùng `(currentExpense - previousExpense) / previousExpense * 100`
   khi previous>0; cả hai 0=noExpenses, previous=0/current>0=noBaseline không chia 0.
   So sánh tháng hôm nay VN với tháng trước, caption nêu rõ; tài liệu gốc chưa có
   đoạn công thức/kỳ so sánh để đối chiếu thêm. Đây là lựa chọn đã có từ bước Dashboard.
3. Lưu categoryName snapshot trong transaction; đổi/xóa category không tự viết lại
   lịch sử tiền. Ngân sách và dashboard tính mới từ financial snapshots, không
   lưu accumulator spent/totals. Export đọc toàn bộ nguồn hiện tại, không dùng
   page UI; có thể tối ưu query sau.
4. Contributions dùng một ledger document theo goal và update goal summary trong
   cùng transaction; xóa hai document cùng commit. Đây là cách tránh contribution
   mồ côi, không phải giới hạn nghiệp vụ số contribution. Vẫn chịu dung lượng
   document Firestore thực tế; storage error được báo, không fake success.
5. UUID/request ID cho thao tác create, receipt và occurrence key bất biến; retry
   cùng payload dùng cùng ID. UI khóa Save chỉ hỗ trợ, repository mới bảo vệ duplicate.
6. Material 3 với màu teal, nhãn tiếng Việt; 5 tab và các màn hình/form con. Create
   category/goal ở header để tránh Snackbar che nút. Form là modal có thể cuộn;
   màn hình lớn giới hạn chiều rộng nội dung; danh sách dài dùng sliver/lazy list.
7. DatePicker khởi tạo cửa sổ lịch 1..9999 và mở rộng cho ngày đã nhập bên ngoài;
   nhập tay vẫn dùng miền ngày CalendarDate/Dart hiện có. Không giới hạn deadline
   hoặc filter bằng khoảng năm nghiệp vụ mới. Chỉ transaction có lastDate=today
   theo rule có sẵn. Ngày lưu thuần lịch, không phụ thuộc giờ thiết bị.
8. Định dạng VND/phần trăm ở presentation và report adapters; progress bar clamp
   để đáp ứng API widget, số tiến độ domain vẫn giữ công thức kể cả >100%.
9. PDF dùng Noto Sans bundle có license, không tải font mạng. CSV sanitize nguy cơ
   formula bằng biểu diễn text; dữ liệu domain không bị sửa. Web giữ bytes có owner
   và tải/chia sẻ; IO lưu file dưới thư mục app và dọn artifact theo session.
10. Startup có loading/error/retry; không tự seed và không fake dữ liệu khi lỗi.
    Debug opt-in emulator dùng named Firebase app `personal-expense-emulator`,
    project demo-personal-expense, để tránh xung đột default app Android. Release
    bỏ qua dart-define emulator; các repository production vẫn dùng Firebase thật.
    Debug web chừa 24 px dưới app để warning banner của Auth Web Emulator không che
    nhãn navigation; production không thêm khoảng này.
    Frontend web demo dùng hostname localhost để SDK firebase_auth_web hiện tại
    khôi phục emulator đúng sau reload; backend vẫn dùng loopback 127.0.0.1.
11. Seed là script development ngoài app bundle, chỉ loopback emulator, authenticated
    writes qua rules, không admin bypass. Receipt ngăn seed chạy lại phục hồi record
    đã sửa/xóa. Không thêm một demo login tự động vào production.
12. Localization của Flutter 3.38.7 pin intl 0.20.2; dependency đã chọn đúng pin SDK.
    Test fixture dùng constructor/provider injection; focused feature tests chỉ định
    home riêng, full demo dùng home production. Không tạo `integration_test` scaffold
    chỉ để chạy lệnh khi dự án chưa cấu hình package đó.

## File tạo/sửa ở bước cuối

Tạo: `lib/app/bootstrap.dart`, `lib/core/presentation/date_input_field.dart`,
`lib/features/profile/presentation/settings_page.dart`, `test/support/full_app_fixture.dart`,
`test/widget/demo_happy_path_test.dart`, `test/widget/ui_readiness_test.dart`,
`tool/seed_emulator.mjs`, `test/integration/development_seed.test.mjs`, tài liệu này.

Sửa UI/startup: `lib/main.dart`, `lib/app/app.dart`, `app_shell.dart`, `router.dart`,
`route_guard.dart`, `widgets.dart`; category/savings/transaction list và dialogs;
TransactionForm/TransactionFilterBar, SavingsGoalForm/GoalDialogs, BudgetForm/BudgetsPage,
RecurringForm/RecurringPage, DashboardFilterPanel/DashboardSummaryView, ReportsPage.
Sửa adapter lỗi font: `features/reports/data/report_font_loader.dart`.

Sửa fixtures/navigation assertions của tests cũ: `fake_recurring_runner.dart`,
`route_guard_test.dart`, widget `app_flow`, `budgets`, `reports`, `savings_goals`,
`savings_contribution_ui`, `session_and_save_retry`, `transactions`, `transaction_filters`.
Sửa metadata tên hiển thị ở `android/app/src/main/AndroidManifest.xml`,
`web/index.html`, `web/manifest.json`, `windows/runner/main.cpp`, `Runner.rc`;
khai báo INTERNET cho Android release. Không đổi application ID/package name.
Sửa các cổng của `firebase.audit.json` sang 17180/19199 (hub 14450/logging 14550)
do cổng cũ không khả dụng; đây là các cổng đã kiểm tra cả rules và app SDK thực tế.
Sửa `pubspec.yaml/lock`, `README.md`, `docs/implementation_decisions.md`,
`docs/dashboard.md`, `docs/requirements_traceability.md`.
Generated LCOV/logs/build không phải source và không cần commit. Domain files và
business rules không đổi; firestore.rules nguyên vẹn, được chạy lại bằng emulator.

## Điều kiện vận hành

Android/Web/Windows có FirebaseOptions. Firebase thật cần bật Email/Password,
có Firestore `(default)` và triển khai rules đã review. Bước này kiểm thử rules
trên emulator, chưa deploy lên production hoặc tạo tài khoản thật. Cấu hình và
lệnh chạy emulator/seed nằm trong README. iOS/macOS/Linux chưa cấu hình Firebase;
bootstrap báo lỗi rõ và không mở app với dữ liệu giả.
Các browser/server/emulator tạm của smoke test đã được đóng; không để service
chạy ngầm sau bàn giao. Build Web release nằm tại build/web.
