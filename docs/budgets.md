# Lập và theo dõi ngân sách

Triển khai tiếp trên project hiện tại, theo các quy tắc người dùng cung cấp cho File 1.

## Chức năng và business rule

- Tạo, xem cards, sửa, xóa ngân sách theo tháng/năm; scope bắt buộc: tất cả Chi hoặc một danh mục Chi.
- month/year hợp lệ; không so với ngày hiện tại để cấm ngân sách quá khứ hoặc tương lai.
- Danh mục khi tạo/sửa phải tồn tại, đúng ID, thuộc current user và có type expense.
- limitAmount là int trong 1..1.000.000.000 VND; raw string phải parse được thành số nguyên, không chấp nhận decimal/double.
- ownerId luôn lấy từ AuthSession. Firestore truy cập users/{uid}/budgets và truy vấn theo ownerId; domain/provider kiểm tra owner và session trước khi trả kết quả.
- spent chỉ cộng transaction expense hợp lệ, đúng owner, đúng cả tháng và năm, đúng categoryId khi scope category. Income, user khác, tháng/năm khác, danh mục khác bị loại.
- Đóng góp tiết kiệm không nằm trong nguồn financial transactions và không ảnh hưởng spent. Test gọi AddContributionUseCase thực tế với fake storage rồi đọc lại ngân sách để xác nhận.
- Mỗi transaction ID chỉ cộng một lần trong một ngân sách. Hai transaction có ID khác nhau vẫn là hai giao dịch độc lập.
- Không có accumulator hoặc cached spent trên budget document. Reload tính lại từ snapshot hiện tại; sửa/xóa transaction và transaction do recurring sinh ra được phản ánh như dữ liệu giao dịch bình thường.

## Công thức và trạng thái

spent = tổng expense hợp lệ

remaining = limit - spent

usagePercentage = spent / limit * 100

| usagePercentage | Status |
| --- | --- |
| < 80 | normal |
| >= 80 và < 100 | nearLimit |
| == 100 | exhausted |
| > 100 | exceeded |

calculateBudgetStatus sử dụng if/else rõ ràng, kiểm tra lần lượt <80, <100, ==100, else exceeded. Không dựa trên phần trăm đã làm tròn để quyết định status.

Remaining được giữ âm khi vượt; usagePercentage được giữ lớn hơn 100%. UI chỉ giới hạn chiều dài progress bar trong 0..1, đồng thời hiển thị số tiền, phần trăm thực tế và status. Cảnh báo chỉ thông báo; không có budget dependency hoặc điều kiện chặn trong Create/UpdateTransactionUseCase hay recurring processor. Test vẫn lưu được expense sau khi vượt hạn mức.

## Quyết định triển khai

- BudgetPeriod sử dụng tháng 1..12 và năm int; kiểm tra ngày đầu tháng bằng CalendarDate hiện có. Không chọn khoảng năm nghiệp vụ như 1900..2100 hoặc 1..9999. Giới hạn kỹ thuật chỉ là ngày Dart DateTime biểu diễn được; rules phản ánh cùng điều kiện này để dữ liệu lưu luôn decode được.
- Form mặc định tháng/năm hiện tại từ Clock; người dùng có thể thay đổi sang quá khứ/tương lai. Không gọi DateTime.now trong domain ngân sách.
- Scope lưu bằng enum allExpenses/category. Scope allExpenses không sử dụng categoryId; representation chuẩn là null. Category name lưu làm nhãn snapshot; định danh và phép tính dùng categoryId.
- Không tự thêm quy tắc mỗi tháng/scope chỉ có một ngân sách. Có thể lập nhiều ngân sách có phạm vi giao nhau; mỗi card tính độc lập, không cộng các cards thành một tổng chi tiêu mới.
- Create sử dụng ID UUID giữ cố định khi retry; cùng ID/cùng input là no-op, cùng ID/nội dung khác là idempotencyConflict. UI khóa Save khi đang lưu. Update và create đọc category trong Firestore transaction để category đổi/xóa đồng thời không gây save sai.
- Số tổng hợp không lưu trong database: budget document chỉ chứa owner, period, scope, category label và limit. Xóa budget không xóa transaction.
- calculateSpent khử trùng theo document ID sau khi kiểm tra owner/type/period/scope/amount; tổng local mới được tạo mỗi lần gọi. Repository production trả snapshot nhất quán, mỗi document một lần; đối với input bị lặp, giữ lần hợp lệ đầu tiên của cùng ID.
- BudgetCalculator nhận budget limit đã validate. Các hàm phần trăm/status có precondition limit > 0; budget codec và use case ngăn limit invalid tới phép tính.
- budgetProgressProvider ghép budgetsProvider với financialTransactionsSnapshotProvider chung. Các mutation giao dịch/recurring cập nhật financialDataRevisionProvider để đọc lại dữ liệu; nút Làm mới ngân sách cũng invalidates cả hai nguồn. Loading/error không dùng lại card cũ để giả vờ dữ liệu đã cập nhật.
- VND, nhãn status, warning và làm tròn phần trăm chỉ ở presentation; số tiền domain là int. Status dựa trên phần trăm chưa làm tròn.
- Rules đã kiểm thử cục bộ, chưa deploy lên Firebase production.

## Đơn vị kiểm thử hộp trắng

| Hàm/service | C1/C2 và đường dữ liệu phù hợp |
| --- | --- |
| validateBudgetLimit / BudgetLimitValidator | null, raw int/string, blank, không nguyên, hai giới hạn; raw -> parsed -> amount result |
| validateBudgetMonth / validateBudgetPeriod | parse lỗi, tháng ngoài khoảng, CalendarDate invalid, success; month/year -> period |
| validateBudgetScope / BudgetScopeValidator | scope bắt buộc/không hợp lệ/all/category, thiếu category, owner/ID/type; selection/category -> validated scope |
| calculateSpent | từng nhánh continue và nhánh thêm tổng; owner/type/date/category/amount/seen -> total |
| calculateRemaining | limit/spent -> số dư, gồm số dư âm |
| calculateUsagePercentage | limit/spent -> double percentage; đầu vào limit đã validate |
| calculateBudgetStatus | bốn nhánh normal/nearLimit/exhausted/exceeded, không nested ternary |
| SaveBudgetUseCase.call | session, từng validator, category lookup, session đổi, repository result |
| GetBudgetProgressUseCase | scope owner của snapshots, load failure, reload và tính toán thuần |

Ứng viên chính cho CFG C1/C2 là calculateBudgetStatus và calculateSpent; def-use phù hợp với total/seen trong calculateSpent và limit/spent/percentage trong calculateBudgetStatus. Chưa đo tỷ lệ coverage hoặc dựng báo cáo def-use chính thức.

## Test đã chạy

- flutter analyze: No issues found.
- flutter test: toàn bộ 282 test pass. Bổ sung 47 unit test và 9 widget test ngân sách.
- Firebase Emulator + node --test: toàn bộ 51 test rules pass, gồm 6 test mới (5 ca và nhóm cha).
- Các biên limit: 0, 1, 1 tỷ, 1 tỷ+1; thêm negative/blank/invalid/decimal.
- Với limit 1.000.000, spent: 799999 -> normal; 800000 và 999999 -> nearLimit; 1000000 -> exhausted; 1000001 -> exceeded.
- Kiểm tra loại income, user khác, tháng/năm khác, category khác, amount không hợp lệ và savings contribution; duplicate ID; reload không tích lũy; transaction add/edit/delete/recurring; expense tiếp tục lưu sau khi exceeded.
- UI kiểm tra cả năm biên, progress bar, remaining âm, phần trăm/status/warning, form validation, category expense only, CRUD, storage failure/retry, load error và auth isolation.
- Rules kiểm tra quyền đọc/query/write theo owner, dữ liệu hợp lệ, category scope, giới hạn int, kỳ quá khứ/tương lai, nhiều ngân sách cùng kỳ và atomic category validation.

## File tạo/sửa trong bước này

Tạo:

- lib/features/budgets/domain/budget.dart
- lib/features/budgets/domain/budget_period_validator.dart
- lib/features/budgets/domain/budget_scope_validator.dart
- lib/features/budgets/domain/budget_calculator.dart
- lib/features/budgets/domain/budget_repository.dart
- lib/features/budgets/domain/budget_use_cases.dart
- lib/features/budgets/data/budget_codec.dart
- lib/features/budgets/data/firestore_budget_repository.dart
- lib/features/budgets/presentation/budget_providers.dart
- lib/features/budgets/presentation/budget_controller.dart
- lib/features/budgets/presentation/budget_formatting.dart
- lib/features/budgets/presentation/budget_form.dart
- lib/features/budgets/presentation/budget_card.dart
- lib/features/budgets/presentation/budgets_page.dart
- test/support/fake_budget_repository.dart
- test/unit/budget_calculator_test.dart
- test/unit/budget_use_cases_test.dart
- test/widget/budgets_test.dart
- test/integration/budget_rules.test.mjs
- docs/budgets.md

Sửa:

- lib/features/budgets/domain/budget_validation.dart
- lib/core/errors/domain_result.dart
- lib/core/errors/error_message.dart
- lib/app/router.dart
- lib/app/app_shell.dart
- firestore.rules
- test/unit/route_guard_test.dart
- README.md
