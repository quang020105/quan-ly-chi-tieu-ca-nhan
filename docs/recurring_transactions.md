# Ghi nhận giao dịch định kỳ đến hạn

Một module dùng chung tại lib/features/recurring_transactions; không có bản Tuấn/Quang riêng.
Các quy tắc dựa trên nội dung người dùng cung cấp trực tiếp cho File 1 trong chat.

## Chức năng và business rule

- Tạo, danh sách, sửa, xóa lịch; pause/resume; hiển thị nextDueDate.
- RecurringFrequency chỉ day/week/month; RecurringStatus chỉ active/paused.
- ownerId lấy từ AuthSession, không có input ownerId. Repository chỉ đọc collection của current user; domain và provider kiểm tra owner/session trước khi công bố kết quả.
- processOccurrence kiểm tra tuần tự: session -> owner -> active -> today >= dueDate -> chưa processed -> dueDate <= endDate nếu có -> category tồn tại, đúng owner và type -> tính ngày tiếp -> commit.
- paused, notDue, alreadyProcessed, expired là các outcome riêng, không tạo giao dịch. Lỗi category/storage/session trả typed Failure.
- Transaction sinh ra có transactionDate chính xác bằng dueDate, kể cả ngày quá hạn; dùng amount int, VND 1..1.000.000.000, note tùy chọn tối đa 255 ký tự và type/category của lịch.
- Khi server từ chối lưu: transaction, transaction receipt, occurrence marker và nextDueDate không thay đổi phần nào.
- Occurrence thành công được đánh dấu processed và nextDueDate tiến lên trong cùng atomic commit. Không dùng một thao tác save transaction rồi một thao tác mark riêng.
- Giao dịch được ghi thẳng vào collection transactions hiện có, có receipt như CRUD thông thường. Nguồn đọc chung cho transaction/budget/dashboard/report sẽ thấy chúng, không phải cộng thêm một nguồn dữ liệu định kỳ riêng.
- Processor chạy sau đăng nhập/khôi phục session, khi app resume, khi refresh màn hình giao dịch. UI lịch cũng gọi processor sau save/resume và khi bấm xử lý đến hạn.

## Atomic và idempotency

Khóa kỹ thuật: recurring_{scheduleId}_{YYYYMMDD}, với ngày mã hóa bằng year * 10000 + month * 100 + day.

Một Firestore transaction đọc lại occurrence, schedule, financial record/receipt và category rồi ghi đồng thời:

1. users/{uid}/transactions/{occurrenceKey}
2. users/{uid}/transactionRequests/{occurrenceKey}
3. users/{uid}/recurringOccurrences/{occurrenceKey}
4. users/{uid}/recurringSchedules/{scheduleId}: nextDueDate, nextDueKey, lastOccurrenceKey, revision

Marker và receipts bất biến. Revision bảo vệ lịch bị sửa/pause trong lúc processor chạy; lịch bị xóa cũng khiến commit thất bại. Nếu hai thiết bị xử lý đồng thời, Firestore retry callback và lần sau thấy marker, không ghi transaction thứ hai.

Nếu mất phản hồi sau khi server đã commit, client vẫn báo lỗi mạng. Retry đọc marker và trả alreadyProcessed; không ghi lại transaction. Đây là commit thành công nhưng acknowledgement thất lạc, khác với server từ chối save; test bao phủ cả hai trường hợp.

Rules ràng buộc đủ bốn thành phần, active/due/endDate, payload theo lịch, category hợp lệ, ngày tiếp và ownership. Thiếu bất kỳ thành phần nào làm toàn bộ commit bị từ chối. Prefix recurring_ dành cho khóa occurrence nội bộ; khóa tạo giao dịch thủ công của UI là UUID.

## Quyết định triển khai, không phải business rule mới

- Lịch chứa template Thu/Chi, amount, category, note, frequency, ngày đến hạn tiếp theo và endDate tùy chọn. Không thêm tên lịch bắt buộc hoặc giới hạn độ dài mới. Mặc định form chọn DAY; lịch mới ACTIVE.
- nextDueDate được nhập theo yyyy-MM-dd, có thể trong tương lai. Không áp dụng quy tắc ngày giao dịch không được sau hôm nay cho ngày trên schedule. Không thêm ràng buộc endDate >= nextDueDate; lịch có nextDueDate sau endDate được xử lý bằng outcome expired.
- DateRecurrencePolicy được inject qua constructor; production dùng ClampToMonthEndPolicy. MONTH: ngày không tồn tại được lấy ngày cuối tháng kế tiếp, ví dụ 31/01/2026 -> 28/02/2026; bước sau dùng ngày kết quả, nên -> 28/03/2026. Đây chỉ là lựa chọn kỹ thuật cho phần File 1 chưa quy định. Rules có phép tính tương ứng và emulator test xác nhận; thay policy production phải cập nhật rules tương ứng.
- DAY/WEEK cộng 1/7 ngày lịch, không cộng giờ theo timezone thiết bị. today luôn lấy từ Clock; production VietnamClock, unit test FixedClock. Không gọi DateTime.now trong domain.
- processDue xử lý tuần tự các occurrence còn quá hạn của mỗi lịch, từ nextDueDate tới hôm nay hoặc endDate. Mỗi occurrence là một atomic commit độc lập; không đặt giới hạn số lần bù thành business rule. Lịch lỗi dừng trong lượt đó và báo issue; lịch khác vẫn có thể chạy.
- Không thêm trạng thái completed/expired vào enum status. Nếu ngày tiếp sau endDate, giữ ngày đó và processor trả expired.
- Xóa schedule dừng các lần sinh sau; giữ các giao dịch đã ghi nhận và immutable receipt/marker làm lịch sử/idempotency. Không tự xóa dữ liệu tài chính đã sinh. Nếu người dùng sửa ngày về occurrence đã processed, processor trả alreadyProcessed và không tái tạo dù template đã đổi.
- Lifecycle adapter chỉ truyền sự kiện vào processor. Các trigger đồng thời cùng session được gộp một run; khóa occurrence vẫn bảo vệ nhiều thiết bị. Kết quả từ session cũ không cập nhật state session mới.
- financialDataRevisionProvider được cập nhật sau processing, kể cả lỗi acknowledgement, để nguồn đọc kiểm tra lại dữ liệu server; lỗi vẫn hiển thị. Chưa thêm Workmanager hoặc cam kết chạy khi ứng dụng đóng.
- Rules đã kiểm thử cục bộ; chưa deploy Firebase production.

## Kiểm thử hộp trắng

Hai ứng viên chính:

- RecurringTransactionProcessor.processOccurrence(): các if-return tuần tự, outcome riêng, category result, ngày tiếp, session và atomic commit. Có thể dựng CFG C1/C2 rõ ràng; def-use cho uid, schedule/dueDate, processed, category, next và transaction.
- calculateNextDueDate(): switch DAY/WEEK/MONTH và DateRecurrencePolicy tách biệt. Có thể kiểm thử các nhánh tần suất và dữ liệu currentDueDate -> ngày kế tiếp, rollover tháng/năm, năm nhuận, clamp.

Các đơn vị nhỏ bổ sung: isScheduleActive, isDue, isOccurrenceAlreadyProcessed, isWithinSchedule, validateRecurringCategory, validateRecurringFrequency, validateOccurrenceCommit, sameRecurringDraft.

## Test đã chạy

- flutter analyze: không có issue.
- flutter test: toàn bộ 226 test pass. Thêm 43 unit test domain/codec/CRUD và 3 test controller/UI; test hiện có được inject fake background runner.
- Firebase Emulator + node --test: toàn bộ 45 test rules pass, gồm 9 test mới (8 ca và nhóm cha).
- Bao phủ PAUSED, ACTIVE chưa đến hạn, hôm nay/quá hạn, đã processed, trước/bằng/sau endDate; DAY/WEEK/MONTH và clamp/năm nhuận; category thiếu/khác owner/sai type; save failure không partial; chạy hai lần/đồng thời; lost acknowledgement; pause/delete cạnh tranh; catch-up/reload; nguồn transaction bình thường; các trigger login/resume/refresh; form validation, storage failure/retry, CRUD và hiển thị nextDueDate.
- Chưa đo phần trăm C1/C2 hay thực hiện báo cáo def-use chính thức; các hàm và ca test đã sẵn sàng cho bước đó.

## File tạo/sửa trong bước này

Tạo:

- lib/features/recurring_transactions/domain/recurring_schedule.dart
- lib/features/recurring_transactions/domain/recurring_repository.dart
- lib/features/recurring_transactions/domain/recurring_occurrence_validator.dart
- lib/features/recurring_transactions/domain/recurring_date_calculator.dart
- lib/features/recurring_transactions/domain/recurring_commit_validation.dart
- lib/features/recurring_transactions/domain/recurring_transaction_processor.dart
- lib/features/recurring_transactions/domain/recurring_use_cases.dart
- lib/features/recurring_transactions/data/recurring_codec.dart
- lib/features/recurring_transactions/data/firestore_recurring_repository.dart
- lib/features/recurring_transactions/presentation/recurring_providers.dart
- lib/features/recurring_transactions/presentation/recurring_controller.dart
- lib/features/recurring_transactions/presentation/recurring_lifecycle_adapter.dart
- lib/features/recurring_transactions/presentation/recurring_form.dart
- lib/features/recurring_transactions/presentation/recurring_page.dart
- test/support/fake_recurring_repository.dart
- test/support/fake_recurring_runner.dart
- test/unit/recurring_processor_test.dart
- test/unit/recurring_use_cases_test.dart
- test/widget/recurring_test.dart
- test/integration/recurring_rules.test.mjs
- docs/recurring_transactions.md

Sửa:

- lib/core/errors/domain_result.dart
- lib/core/errors/error_message.dart
- lib/app/app.dart
- lib/app/router.dart
- lib/app/app_shell.dart
- lib/features/transactions/presentation/transactions_page.dart
- firestore.rules
- README.md
- test/unit/route_guard_test.dart
- test/widget/app_flow_test.dart
- test/widget/transactions_test.dart
- test/widget/savings_goals_test.dart
- test/widget/savings_contribution_ui_test.dart
- test/widget/transaction_filters_test.dart
