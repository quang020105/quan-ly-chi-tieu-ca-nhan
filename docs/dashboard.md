# Dashboard thống kê

Tiếp tục project hiện tại, dùng các quy tắc người dùng cung cấp trong chat cho File 1. File 1/2 gốc chưa có trong workspace.

## Business rule đã triển khai

- Mặc định tháng hiện tại theo VietnamClock, không lấy ngày theo timezone thiết bị. Clock được inject; unit/widget dùng FixedClock.
- Bộ lọc tháng/năm hoặc khoảng fromDate/toDate hợp lệ; fromDate <= toDate và bao gồm cả hai đầu. Không thêm cấm kỳ quá khứ/tương lai.
- Chỉ dùng transactionDate. FinancialTransaction không đưa createdAt vào calculator; test đưa createdAt khác kỳ vào fake storage và xác nhận kết quả vẫn theo transactionDate.
- totalIncome = tổng transaction income trong kỳ, đúng current user. Không cộng expense, ngoài khoảng hoặc dữ liệu user khác.
- totalExpense = tổng transaction expense trong kỳ, đúng current user. Không cộng income, ngoài khoảng hoặc savings contribution.
- balanceDifference = totalIncome - totalExpense, giữ được số âm. UI gọi là Chênh lệch Thu – Chi, không gọi số dư ngân hàng.
- Expense by category nhóm theo categoryId; amount = tổng expense của category, share = amount / totalExpense * 100.
- totalExpense == 0: calculateCategoryShare trả 0 để tránh chia 0; không dựng pie chart và hiển thị Chưa có dữ liệu chi tiêu.
- Calculator chỉ nhận financial transactions đã tồn tại. Schedule chưa phát sinh transaction và contribution ledger không phải nguồn dữ liệu Dashboard. Transaction đã xóa không còn trong snapshot; recurring transaction đã lưu được tính như giao dịch thông thường.
- Khi đổi user, provider rebuild và bộ lọc reset; GetTransactionsUseCase và GetDashboardUseCase kiểm tra session/owner, không công bố dữ liệu sai user.
- FutureProvider.autoDispose.family dùng khóa filter bất biến; UI chỉ quan sát khóa hiện tại, loading không dùng lại tổng cũ. Riverpod loại kết quả build cũ khi auth/revision/refresh thay đổi cùng khóa. Success/error đến trễ của filter cũ không ghi đè filter mới.
- Transaction add/edit/delete/recurring cập nhật financialDataRevisionProvider; Dashboard đọc server khi tải lại. Refresh gọi query mới. Không giữ accumulator hoặc cache tổng ở database.
- Lỗi load giữ Failure và hiển thị error/retry; không chuyển lỗi thành success với các tổng 0. Zero/empty chỉ hiển thị sau một lượt đọc thành công.

## Phần so sánh tháng cần đối chiếu File 1

Đã hỏi người dùng về trích đoạn công thức và trường hợp tháng trước bằng 0; chưa nhận được thông tin thêm khi hoàn tất bước này. Không thể xác nhận phần này khớp hoàn toàn bản File 1 gốc.

Quyết định triển khai tạm, cô lập tại calculateMonthComparison:

- Chi tháng hiện tại và tháng trước theo lịch Việt Nam; January lùi về December của năm trước.
- Chênh lệch Chi = currentExpense - previousExpense.
- Nếu previousExpense > 0: percentageChange = (currentExpense - previousExpense) / previousExpense * 100; trạng thái increased/decreased/unchanged theo dấu chênh lệch.
- Nếu previousExpense == 0 và currentExpense == 0: noExpenses, percentageChange = null.
- Nếu previousExpense == 0 và currentExpense > 0: noBaseline, giữ tổng và chênh lệch tuyệt đối, percentageChange = null. UI thông báo không tính tỷ lệ thay đổi; không tạo 100% hoặc infinity giả.
- Tháng so sánh hiện tại lấy từ Clock, độc lập với kỳ của các cards/chart; caption hiển thị rõ hai tháng đang so sánh. Việc lựa chọn kỳ này ở GetDashboardUseCase, có thể chỉnh riêng khi có trích đoạn File 1.

Các quyết định trên không thêm hạn chế đầu vào hoặc thay đổi transaction/budget/savings. Khi có công thức chính thức khác, sửa calculateMonthComparison và lựa chọn kỳ so sánh, cùng các test cố định tương ứng.

## Kiến trúc và quyết định kỹ thuật

- Không tạo repository Firestore thứ hai hoặc collection Dashboard. GetDashboardUseCase inject TransactionRepository hiện có, AuthSession, Clock, DashboardCalculator; repository hiện có đọc server tại users/{uid}/transactions với ownerId hiện tại.
- Calculator thuần, không import Firebase/Firestore/Flutter, không đọc clock hoặc gọi DateTime.now. Lựa chọn kỳ và đọc dữ liệu nằm ngoài calculator.
- DashboardPeriod là khoảng ngày lịch, không dùng timestamp giờ. Bộ lọc range cần hai endpoint để tạo một kỳ hữu hạn; form khởi tạo khoảng đầu/cuối tháng hiện tại. Ngày nhập yyyy-MM-dd.
- Reuse validation tháng/năm và CalendarDate hiện có; giới hạn chỉ do khả năng biểu diễn ngày của Dart, không chọn khoảng năm nghiệp vụ mới.
- Tải toàn bộ financial snapshot của user để có dữ liệu kỳ đã chọn và hai tháng so sánh; lọc/tính trong domain. Đây là lựa chọn kỹ thuật đơn giản, có thể tối ưu queries sau nếu dữ liệu lớn.
- Khử trùng transaction ID sau khi kiểm tra owner/type/date/amount; mỗi lần tính tạo tổng mới. Amount không hợp lệ không được cộng; production transaction codec/rules đã bảo đảm int 1..1 tỷ.
- Nhóm category theo ID, dùng categoryName snapshot từ transaction làm nhãn. Tên trùng không gộp hai ID; tên rỗng dùng nhãn Danh mục ở presentation. Không tự sửa lịch sử khi danh mục đổi tên/xóa.
- Biểu đồ pie bằng fl_chart, chỉ được dựng khi có Chi; legend hiển thị VND và tỷ trọng. Số tiền domain là int; định dạng VND/phần trăm chỉ ở presentation.
- Route /dashboard được guard như các màn hình nghiệp vụ; ở bước hoàn thiện,
  Dashboard là trang sau login và tab đầu trong navigation 5 mục. Xem [bàn giao demo](demo_readiness.md).
- Không thay Firestore rules hoặc data adapter trong bước này: Dashboard dùng cùng read API/owner rules của transactions.

## Đơn vị kiểm thử hộp trắng

| Hàm | C1/C2 và đường dữ liệu phù hợp |
| --- | --- |
| calculateTotalIncome | vòng lặp dữ liệu income hợp lệ; amount -> total |
| calculateTotalExpense | vòng lặp dữ liệu expense hợp lệ; amount -> total |
| calculateDifference | income/expense -> chênh lệch, gồm âm và 0 |
| groupExpensesByCategory | nhóm mới/nhóm đã có, vòng lặp rỗng, sort; categoryId/amount -> totals/names/share |
| calculateCategoryShare | totalExpense == 0 và >0; categoryExpense/totalExpense -> tỷ trọng |
| calculateMonthComparison | previous 0, cả hai 0, tăng/giảm/không đổi; current/previous -> difference -> percentage/state |
| _selected | nhánh loại owner/type/range/amount/ID trùng; seen -> các transaction hợp lệ |
| validateDashboardFilter | month/range, ngày lỗi, range đảo, bằng nhau; raw -> period |
| GetDashboardUseCase.call | session, validation, tháng trước qua năm, load failure, session đổi, success |

Ứng viên chính cho kiểm thử dòng điều khiển là calculateMonthComparison, calculateCategoryShare và bộ lọc _selected. Def-use phù hợp với total, totals/names/seen và currentExpense/previousExpense/difference. Chưa dựng CFG hoặc báo cáo phần trăm coverage chính thức.

## Kiểm thử đã chạy

- flutter analyze: No issues found.
- flutter test: toàn bộ 316 test pass, gồm 27 unit test và 7 widget test Dashboard mới.
- Dataset cố định cho từng calculator: income 1500, expense 600, difference 900; Food 400/600, utilities 200/600; loại user/range/type sai; hai đầu khoảng; from == to; chênh lệch âm; group theo ID; denominator 0; tăng 50%, giảm 50%, giảm 100%, unchanged, noBaseline/noExpenses.
- Use case: UTC -> ngày Việt Nam qua ranh giới tháng/năm, invalid filter không query, no login/load failure, transactionDate khác createdAt, add/edit/delete, đổi user, adapter sai scope, recurring schedule trước/sau actual transaction, savings contribution.
- Widget: cards/chart/chênh lệch âm, loading không có tổng giả, error không có cards 0, empty/no-expense, retry, range validation, old success/error sau new response, auth switch trong lúc refresh, financial revision cập nhật dữ liệu.
- Không chạy lại emulator rules ở bước này vì không thay rules/data adapter hoặc thêm loại query mới. Các test Dashboard dùng fake repositories, không truy cập Firebase production.

## File tạo/sửa trong bước này

Tạo:

- lib/features/dashboard/domain/dashboard_models.dart
- lib/features/dashboard/domain/dashboard_filter_validator.dart
- lib/features/dashboard/domain/dashboard_calculator.dart
- lib/features/dashboard/domain/get_dashboard_use_case.dart
- lib/features/dashboard/presentation/dashboard_providers.dart
- lib/features/dashboard/presentation/dashboard_filter_panel.dart
- lib/features/dashboard/presentation/dashboard_summary_view.dart
- lib/features/dashboard/presentation/dashboard_page.dart
- test/unit/dashboard_calculator_test.dart
- test/unit/dashboard_use_case_test.dart
- test/widget/dashboard_test.dart
- docs/dashboard.md

Sửa:

- lib/core/errors/domain_result.dart
- lib/core/errors/error_message.dart
- lib/app/router.dart
- lib/app/app_shell.dart
- test/unit/route_guard_test.dart
- README.md
