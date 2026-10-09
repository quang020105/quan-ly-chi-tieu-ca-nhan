# Transaction CRUD

Nguồn yêu cầu: 16 rule lưu giao dịch được người dùng cung cấp trực tiếp trong chat.
Áp dụng đúng các rule đó; không suy ra luật ngân sách hoặc công thức dashboard
chưa được đặc tả. File 1 đầy đủ chưa có trong workspace.

## Chức năng và quy tắc

- Tab Giao dịch có danh sách, thêm Thu/Chi, chi tiết, sửa và xóa có xác nhận.
- type bắt buộc, chỉ nhận income/expense; amount phải là int VND từ 1 đến
  1.000.000.000, không làm tròn decimal hoặc chấp nhận string số mũ/hexadecimal.
- Category bắt buộc, tồn tại, thuộc current user và cùng loại với giao dịch.
- Transaction date bắt buộc, hợp lệ và không sau hôm nay tại Asia/Ho_Chi_Minh.
  Không thêm giới hạn ngày quá khứ hoặc năm nếu chưa có đặc tả.
- Note optional, không trim hoặc cắt mất nội dung; tối đa 255 Unicode code points.
  Đếm code point là quyết định triển khai khi tài liệu không quy định cách đếm
  ký tự. Domain và Firestore RE2 regex dùng cùng cách đếm, đã kiểm thử với emoji.
- Owner lấy từ session trong repository; không có input ownerId/userId ở form.
- Validation sai không write transaction hoặc receipt. Database lỗi trả typed
  Failure; form giữ input và không thông báo thành công.
- VND/ngày chỉ format ở presentation. Domain tiền vẫn int, ngày CalendarDate.

## Domain và orchestration

TransactionAmountValidator, TransactionDateValidator, TransactionNoteValidator
và TransactionCategoryValidator là các class nhỏ dùng pure functions riêng.
TransactionFieldsValidator gọi lần lượt type → amount → category selection →
date → note. TransactionCategoryResolver đọc category và kiểm tra tồn tại, owner,
type. Create/Update use case chỉ orchestration: session, validators, đọc category,
kiểm tra phiên vẫn đúng rồi gọi repository. Delete use case yêu cầu session.

Clock được inject qua constructor. VietnamClock dùng production, FixedClock
dùng test. Form cũng gọi Clock khi validate ngày, tránh giữ ngày “hôm nay” cũ
nếu người dùng để form mở qua nửa đêm. Không gọi DateTime.now trong domain.

Core helper cũ chỉ kiểm tra year/month/day được đổi tên thành
validateCalendarDateParts để không nhầm với validateTransactionDate(date, today)
có quy tắc cấm ngày tương lai mới được đặc tả.

## Storage và idempotency

- Financial records: `users/{uid}/transactions/{requestId}`.
- Receipts: `users/{uid}/transactionRequests/{requestId}` với ownerId,
  transactionId và payload đầu vào chuẩn hóa.
- UUID sinh một lần khi mở hành động Create; form và controller giữ cùng key
  khi retry. Pending request khóa field/nút Save và không cho đóng form.
- Repository đọc receipt trước. Cùng key/cùng payload trả Success mà không
  write lại; cùng key/payload khác trả idempotencyConflict.
- Khi chưa có receipt, transaction đọc category ở server, kiểm tra lại owner/type,
  rồi ghi financial record + receipt trong cùng commit. Thay đổi category đồng
  thời khiến Firestore retry; rules kiểm tra category sau commit bằng getAfter.
- Receipt giữ nguyên sau edit/delete. Retry Create cũ không ghi đè bản đã sửa
  hoặc tạo lại bản đã xóa. Receipt chỉ dùng cho idempotency, không tham gia tổng
  Thu/Chi. Hai hành động mới có key khác nhau vẫn được lưu, kể cả input giống nhau.
- Snapshot categoryName là lựa chọn hiển thị để lịch sử vẫn đọc được khi danh mục
  đổi tên/xóa sau đó; categoryName không tham gia so sánh payload retry. Không
  thêm luật cấm xóa danh mục đã được dùng vì người dùng chưa đặc tả luật đó.
- Transaction date lưu map year/month/day và dateKey để đọc/sắp xếp. Không dùng
  Timestamp làm ngày lịch để tránh nhầm múi giờ hoặc tự đặt giới hạn năm.

Firestore rules giới hạn UID/owner, type/int/bounds/note/date/category và buộc
create record/receipt cùng commit. Receipts không được sửa/xóa qua client.
Phần ngày server lấy request.time UTC rồi cộng 7 giờ để so ngày Việt Nam.
Tham khảo API chính thức: [Timestamp](https://firebase.google.com/docs/reference/rules/rules.Timestamp_),
[String/RE2](https://firebase.google.com/docs/reference/rules/rules.String).

## Nguồn đọc cho budget/dashboard

TransactionRepository.getAll dùng Source.server; watchAll theo dõi snapshot mới.
GetTransactionsUseCase xác minh owner và phiên trước khi trả kết quả.

financialTransactionsSnapshotProvider là nguồn refresh chung. Nó quan sát UID
và financialDataRevisionProvider, được tăng sau add/edit/delete thành công.
Nguồn này chỉ đọc transactions; không đọc savingsContributions hay receipts.
Budgets/dashboard có thể inject GetTransactionsUseCase vào domain service hoặc
watch provider này trong presentation, và invalidate khi người dùng refresh.

```dart
final data = ref.watch(financialTransactionsSnapshotProvider);
// Render AsyncLoading/Failure explicitly; do not show previous-user data on reload.
// A manual refresh:
ref.invalidate(financialTransactionsSnapshotProvider);
```

Không triển khai UI ngân sách/dashboard hoặc đặt công thức thống kê trong bước
Transaction này. Test đã chứng minh nguồn chung đọc được dữ liệu mới sau CRUD.

## Đơn vị kiểm thử hộp trắng

| Đơn vị | C1/C2 | Def-use |
|---|---|---|
| validateTransactionType | thiếu / income / expense / loại khác | raw type → enum → draft |
| validateTransactionAmount | null / int / kiểu sai / string rỗng / parse lỗi / biên | raw → parsed int → validateVndAmount → giá trị lưu |
| validateTransactionDate | thiếu / sau today / hợp lệ | date và today → compareTo → output date |
| parseTransactionDate | thiếu / sai format / year overflow / CalendarDate | raw → parts → year/month/day → CalendarDate |
| validateTransactionNote | <=255 / >255 | raw → note giữ nguyên → code point count → Success/Failure |
| validateCategoryForTransaction | thiếu / owner khác / income match/mismatch / expense match/mismatch | category/ownerId/type → quyết định và category hợp lệ |
| TransactionFieldsValidator.validate | lỗi từng validator / tất cả hợp lệ | các checked result chỉ truyền vào draft sau Success |
| validateTransactionRequestId | rỗng / path sai / hợp lệ | key giữ nguyên tới document/receipt ID |
| sameTransactionRequest | từng field khác / toàn bộ bằng nhau | payload gốc và payload retry → quyết định no-op hoặc conflict |
| Create/Update/DeleteTransactionUseCase | phiên thiếu/đổi, validation/category lỗi, save | UID chụp từ session; draft/category/ID tới repository |
| TransactionCodec | storage sai / encode-decode hợp lệ | int/calendar/note giữ nguyên; dateKey khớp ngày |

Không tuyên bố đạt 100% coverage C1/C2/def-use toàn dự án.

## Kiểm thử đã chạy

- flutter analyze: không có vấn đề.
- flutter test: 146/146 pass (120 unit, 26 widget), 41 test mới ở bước này.
- Unit: 0/1/1 tỷ/1 tỷ+1; âm/blank/decimal/type sai; category thiếu/khác user/khác
  loại; today/tomorrow và UTC 17:00; note 255/256 gồm emoji; DB failure;
  response mất sau commit; concurrent create; khác key/cùng input; retry sau edit/delete.
- Widget: form validation, Thu/Chi CRUD, chi tiết, pending save, giữ key khi retry,
  giữ input khi lỗi, đổi user/logout và nguồn financial snapshot sau mutation.
- Emulator: 36/36 Node test pass (32 nhóm tình huống + 4 test cha). Có kiểm tra
  không partial receipt/record, category bị xóa trong cùng commit, biên Unicode,
  ngày Việt Nam, duplicate/concurrent writes, ownership và CRUD refresh.
- Bộ auth/category/savings/contribution test trước đó cũng pass. Đóng góp vẫn
  không làm thay đổi Transaction hoặc totalIncome/totalExpense.
- Rules mới chưa deploy production; chưa chạy Firebase SDK đầu cuối trên thiết bị thật.

## File tạo/sửa ở bước này

- Tạo domain trong `lib/features/transactions/domain/`: `financial_transaction.dart`,
  `transaction_repository.dart`, `transaction_type_validator.dart`,
  `transaction_date_validator.dart`, `transaction_note_validator.dart`,
  `transaction_category_validator.dart`, `transaction_fields_validator.dart`,
  `transaction_request_validation.dart`, `transaction_use_cases.dart`.
- Sửa `transaction_validation.dart` để kiểm tra raw/int và cung cấp TransactionAmountValidator.
- Tạo data: `transaction_codec.dart`, `firestore_transaction_repository.dart`.
- Tạo presentation: `transaction_providers.dart`, `transaction_controller.dart`,
  `transaction_form.dart`, `transaction_dialogs.dart`, `transaction_formatting.dart`,
  `transaction_load_error.dart`, `transactions_page.dart`, `transaction_detail_page.dart`.
- Sửa `lib/app/router.dart`, `lib/app/app_shell.dart`,
  `lib/core/errors/domain_result.dart`, `lib/core/errors/error_message.dart`,
  `lib/core/time/calendar_date.dart`.
- Sửa `CategoryRepository` và `FirestoreCategoryRepository` để có get category
  theo session; cập nhật `firestore.rules`, `README.md`, `docs/implementation_decisions.md`.
- Tạo `test/support/fake_transaction_repository.dart`,
  `test/unit/transaction_validators_test.dart`, `test/unit/transaction_use_cases_test.dart`,
  `test/unit/transaction_codec_test.dart`, `test/widget/transactions_test.dart`,
  `test/integration/transaction_rules.test.mjs`, `docs/transactions.md`.
- Sửa `test/support/fakes.dart` và `test/unit/domain_validation_test.dart`.
