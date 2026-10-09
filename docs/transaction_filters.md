# Tìm kiếm và lọc giao dịch

Triển khai trên project hiện tại theo các quy tắc người dùng cung cấp cho File 1.
File 1/2 gốc chưa có trong workspace; không bổ sung ràng buộc nghiệp vụ ngoài yêu cầu.

## Quy tắc đã triển khai

- Tìm trong note, không phân biệt hoa/thường, khớp một phần. Keyword rỗng không lọc note.
- fromDate/toDate độc lập, tùy chọn; ngày không hợp lệ bị từ chối. Hai ngày có giá trị phải có fromDate <= toDate; khoảng ngày bao gồm hai đầu.
- Chỉ fromDate: date >= fromDate; chỉ toDate: date <= toDate.
- type null không lọc; giá trị khác income/expense bị từ chối.
- category null không lọc; danh mục được chọn phải tồn tại, đúng ID và thuộc session hiện tại.
- Các điều kiện kết hợp bằng AND; không filter trả toàn bộ giao dịch của current user.
- Session bắt buộc; kiểm tra lại session sau các await và kiểm tra owner của mọi giao dịch trả về trước khi công bố kết quả. Adapter trả dữ liệu sai owner bị từ chối toàn bộ, kể cả khi keyword không khớp dữ liệu đó.
- Filter không hợp lệ không gọi repository giao dịch. Đọc danh mục để xác minh sự tồn tại/quyền sở hữu là bước validation, không phải query giao dịch.
- Danh sách rỗng là Success và hiển thị empty state. Lỗi repository giữ nguyên Failure và hiển thị error state, có thử lại.
- Danh mục của user khác không được đọc; adapter scoped có thể trả notFound thay vì tiết lộ danh mục tồn tại ở tài khoản khác.

## Quyết định triển khai

- TransactionFilterInput chứa input form; TransactionFilter chứa ngày/enum đã kiểm tra. Ngày nhập theo yyyy-MM-dd, trống được chuyển thành null.
- Repository hiện có đọc server collection users/{session.uid}/transactions với điều kiện ownerId. SearchTransactionsUseCase áp dụng các pure predicate trên dữ liệu này, giữ thứ tự repository. Không cần composite index mới; mỗi yêu cầu hợp lệ tải toàn bộ giao dịch của user. Đây là lựa chọn kỹ thuật đơn giản, có thể tối ưu query phía Firestore nếu lượng dữ liệu lớn.
- Keyword giữ nguyên khoảng trắng; không bỏ dấu tiếng Việt, không đặt giới hạn độ dài mới. Ngày tương lai trong filter được phép; bộ lọc không thay đổi validation ngày khi lưu giao dịch.
- Type và category là hai điều kiện độc lập. Chọn type income cùng category expense hợp lệ và trả empty state, không áp dụng quy tắc lưu giao dịch cho bộ lọc.
- FutureProvider.autoDispose.family dùng khóa TransactionFilterInput bất biến, so sánh theo giá trị. UI chỉ watch khóa hiện tại và hiển thị loading khi đổi input hoặc refresh; phản hồi khóa cũ không thể ghi đè kết quả khóa mới. Riverpod cũng loại kết quả lần build cũ khi invalidate cùng khóa.
- Provider phụ thuộc auth UID và financialDataRevisionProvider. Đổi user reset input/keyword; dialog đóng khi đổi danh tính. CRUD thành công cập nhật revision để kết quả lọc được đọc lại.
- UI Material 3: ô tìm note, dialog tùy chọn ngày/type/category, xóa bộ lọc, refresh, loading/error/empty. Các điều kiện được áp dụng khi thay đổi, không phải chỉ lúc đóng dialog.
- Không sửa Firestore rules: query tiếp tục dùng đúng collection và quyền read theo user đã có.

## Đơn vị kiểm thử hộp trắng

| Hàm | Dòng điều khiển C1/C2 | Dòng dữ liệu / def-use phù hợp |
| --- | --- | --- |
| validateDateRange | from/to null, bằng nhau, tăng, đảo ngược | from/to -> compareTo -> result |
| parseOptionalFilterDate | null/trống, parse lỗi, parse thành công | raw -> parsed CalendarDate -> output |
| matchesKeyword | keyword rỗng, contains true/false | note/keyword -> lowercase -> contains |
| matchesDate | từng đầu null, ngoài khoảng, hai biên, trong khoảng | date/from/to -> so sánh -> boolean |
| matchesType | null, khớp, khác | type/selected -> boolean |
| matchesCategory | null, khớp, khác | categoryId/selected -> boolean |
| ValidateTransactionFilterUseCase.call | session, lỗi từng validator, lỗi lookup, owner/ID sai, success | input -> parsed dates/type; uid/category -> ownership; filter output |
| SearchTransactionsUseCase.call | validation fail, session đổi, read fail, owner sai, từng continue, thêm kết quả | captured uid; validated filter; item -> từng predicate -> found |

Các test cung cấp đường đi để dựng CFG và phân tích def-use. Chưa xuất báo cáo coverage C1/C2 hoặc kết luận đạt 100% coverage.

## Kiểm thử

- Thêm 28 unit test: keyword điện/Điện, null/trống, các biên ngày, type/category, AND, không kết quả, không filter, future filter, danh mục sai user/ID, storage failure, adapter sai phạm vi; kiểm tra số lần đọc giao dịch bằng 0 khi validation lỗi.
- Thêm 6 widget test: success/error cũ đến sau success mới; invalid date không query; empty/error/reset; đổi session trong lúc tải; refresh cùng filter; ẩn kết quả trước khi kết quả mới tải xong.
- flutter analyze: không có issue.
- flutter test: toàn bộ 180 test pass (148 unit, 32 widget), gồm hồi quy CRUD/Auth/Savings.
- Không chạy lại Firebase Emulator trong bước này vì không thay đổi data adapter hoặc rules. Unit/widget dùng fake repository, không truy cập Firebase production.

## File tạo/sửa trong bước này

Tạo:

- lib/features/transactions/domain/transaction_filter.dart
- lib/features/transactions/domain/transaction_filter_predicates.dart
- lib/features/transactions/domain/validate_transaction_filter_use_case.dart
- lib/features/transactions/domain/search_transactions_use_case.dart
- lib/features/transactions/presentation/transaction_search_providers.dart
- lib/features/transactions/presentation/transaction_filter_bar.dart
- test/unit/transaction_filters_test.dart
- test/widget/transaction_filters_test.dart
- docs/transaction_filters.md

Sửa:

- lib/features/transactions/presentation/transactions_page.dart
- README.md
