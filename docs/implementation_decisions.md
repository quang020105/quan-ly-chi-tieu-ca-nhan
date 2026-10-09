# Phạm vi đã xác minh

Chưa có File 1 (đặc tả) và File 2 (mẫu kiểm thử) trong workspace.
Chưa thể đối chiếu các quy tắc chi tiết chưa có trong tin nhắn yêu cầu.
Đã triển khai authentication, profile và Category CRUD theo yêu cầu tiếp theo
của người dùng. Xem [phạm vi và kiểm thử](auth_profile_categories.md).
Đã triển khai CRUD mục tiêu tiết kiệm và hiển thị tiến độ. Xem
[quyết định triển khai và kiểm thử hộp trắng](savings_goals.md).
Đã bổ sung CRUD Transaction Thu/Chi theo 16 rule lưu giao dịch được cung cấp:
ngày không sau today Việt Nam, note tối đa 255 ký tự, category phù hợp và
idempotency. Xem [Transaction và kiểm thử](transactions.md).
Đã hoàn thiện UI cho tất cả module trong phạm vi tin nhắn yêu cầu. Inventory,
navigation và kết quả kiểm tra cuối xem [bàn giao demo](demo_readiness.md).

## Quy tắc từ tin nhắn yêu cầu

- Tiền nguyên VND: giao dịch, giới hạn ngân sách và đích tiết kiệm đều
  trong khoảng đóng 1..1.000.000.000.
- Ngày lịch hợp lệ; bộ lọc ngày bao gồm hai đầu, cho phép cùng ngày.
- Clock production dùng Asia/Ho_Chi_Minh; FixedClock dùng cho unit test.
- Transaction có luật cấm ngày tương lai theo đặc tả mới. Savings deadline
  không có giới hạn tương tự. Không tự áp đặt giới hạn năm, quy tắc đóng góp,
  trạng thái ngân sách hoặc công thức thống kê khi chưa có đặc tả.

## Quyết định triển khai

- CalendarDate biểu diễn ngày lịch, bỏ phần giờ; kiểm tra đối chiếu sau
  khi Dart chuẩn hóa ngày để phát hiện 31/04, 29/02 sai năm, tháng 0/13.
- DomainResult dùng Success/Failure và enum mã lỗi, không throw String.
- Các validator riêng gọi hàm kiểm tra tiền chung để giữ nhất quán biên.
- FixedClock nhận một thời điểm rồi chuyển sang múi giờ Việt Nam.
- Giao diện Material 3 đã thay màn hình counter; Firebase Auth và repository
  Firestore đã nối qua Riverpod. Không triển khai luật tài chính chưa có nguồn.

## Đơn vị kiểm thử hộp trắng

`validateVndAmount`: nhánh dưới min, trên max, hợp lệ.
`CalendarDate.create`: lỗi dựng ngày, sai năm/tháng/ngày, hợp lệ.
`validateFilterDateRange`: đảo khoảng hoặc đúng thứ tự.
`isDateInInclusiveRange`: trước đầu, sau cuối, nằm trong khoảng.
`validateTransactionAmount`, `validateBudgetLimit`, `validateSavingsTarget`,
`validateCalendarDateParts`: kiểm thử đầu vào/đầu ra và truyền dữ liệu.

Test hiện có kiểm tra biên tiền, ngày sai, năm nhuận, hai đầu bộ lọc,
và thời điểm chuyển ngày tại Việt Nam. Chưa tuyên bố đạt 100% C1/C2 hoặc
def-use toàn dự án; cần lập CFG và đo coverage theo File 2 khi được cung cấp.
