# Đóng góp và tiến độ mục tiêu tiết kiệm

Nguồn yêu cầu: 15 rule trong tin nhắn triển khai đóng góp ở chat hiện tại.
File 1 chưa có trong workspace; không tự suy ra quy tắc ngoài nội dung đã nhận.

## Hành vi

- Trang Goal Detail có form đóng góp và lịch sử bên dưới thông tin mục tiêu.
- Session phải tồn tại; goal phải tồn tại và thuộc current user.
- Amount là int hoặc chuỗi nguyên VND, trong khoảng đóng 1..1.000.000.000.
  Blank, 0, âm, decimal, kiểu khác và vượt biên đều bị từ chối trước save.
- Không thêm luật cấm góp sau deadline, cấm vượt target hoặc giới hạn tổng saved.
- savedAmount bằng tổng contribution thuộc goal; progress bằng saved/target × 100.
  Không có khoản góp = 0%; đạt đúng target = 100%. Domain không clamp quá 100%.
- VND, ngày Việt Nam và phần trăm chỉ được format ở presentation. Tiền vẫn int.
- Lưu lỗi giữ input và hiển thị lỗi; pending save khóa nút/field để tránh gửi lại.
- Không tạo Transaction và không ghi totalIncome/totalExpense.

## Storage riêng và atomic write

Goal: `users/{uid}/savingsGoals/{goalId}`.
Lịch sử riêng: `users/{uid}/savingsContributions/{goalId}` gồm ownerId, goalId,
entries (map ID → amount/createdAt), totalAmount và lastContributionId.
Mỗi record có UUID riêng; document lịch sử tách khỏi document goal.

Lưu lịch sử của một goal trong một document riêng là quyết định triển khai để
thêm/xóa luôn chỉ có hai document tham gia transaction. Không tự đặt giới hạn
số record; giới hạn vật lý document của Firestore vẫn áp dụng. Khi backend
từ chối write, toàn bộ transaction thất bại, không giữ lại summary dở dang.

Repository nhận FirebaseFirestore/AuthSession/ID generator qua constructor.
AddContributionUseCase nhận repository goal, repository đóng góp, session và
Clock. Clock chỉ cung cấp timestamp để hiển thị lịch sử; không áp đặt luật ngày.

Add transaction đọc goal và ledger, kiểm tra owner/session, thêm record ID đã
được tạo một lần bên ngoài callback retry, tính tổng bằng calculateSavedAmount,
rồi ghi ledger và summary goal trong cùng commit. Firestore tự retry khi đọc
phiên bản bị thay đổi; ID ổn định không tạo hai record trong lần retry đó.

GetGoalProgressUseCase và SavingsProgressCalculator luôn tính lại từ snapshot
contribution, không cộng tiếp vào cached savedAmount hoặc cộng vào state cũ.
goalProgressProvider phối hợp goal và contribution streams, hủy dữ liệu user
trước khi UID đổi. Đọc/tải lại không có thao tác write.

Contribution cũ nhúng trong goal được đọc tương thích. Lần thêm đầu tiên
chuyển map cũ sang ledger riêng và xóa field contributions trong cùng transaction.
Ledger cũ và summary phải nhất quán trước save; dữ liệu sai bị trả invalidData,
không tự tạo một khoản đóng góp để bù sai số. Lịch sử cũ thiếu timestamp hiển thị
“Ngày chưa được ghi nhận”.

Xóa goal đọc cả hai document và xóa cùng transaction, kể cả ledger chưa tồn tại.
Rules dùng getAfter/existsAfter để từ chối chỉ xóa goal hoặc chỉ xóa ledger khi
cả hai tồn tại; không để lịch sử mồ côi. Sửa tên/target/deadline không sửa ledger.

## Các hàm dùng cho kiểm thử hộp trắng

| Đơn vị | Dòng điều khiển C1/C2 | Dòng dữ liệu / def-use |
|---|---|---|
| validateContributionAmount | thiếu / không nguyên / ngoài biên / hợp lệ | raw → parsed int → typed result; giữ giá trị biên |
| canContributeToGoal | user khác / cùng owner | currentUserId và goalOwnerId tới phép so sánh |
| calculateSavedAmount | rỗng / một hoặc nhiều vòng lặp | total định nghĩa bằng 0, cập nhật bằng amount, dùng ở return |
| calculateSavingsProgress | target không dương / tính phần trăm | target dùng ở guard/mẫu số; saved dùng ở tử số; nhân 100 |
| SavingsProgressCalculator.calculate | orchestrate hai hàm tính | entry.amount → saved → progress; không dùng cached goal.savedAmount |
| AddContributionUseCase.call | thiếu session / amount lỗi / goal lỗi / owner sai / phiên đổi / save | checked amount và Clock truyền đúng vào repository; không write khi invalid |
| GetGoalProgressUseCase.call/fromData | goal lỗi / contribution lỗi / owner hoặc goalId sai / phiên đổi | dữ liệu mới thay toàn bộ snapshot cũ, không cộng dồn |
| SavingsContributionCodec.decode | ledger thiếu / scope sai / amount sai / tổng không khớp | ID/amount/time qua decode không bị làm tròn, tổng khớp entries |

Chưa tuyên bố phần trăm coverage C1/C2/def-use toàn dự án. Business logic không
nằm trong Widget; form chỉ gọi validator, controller và hiển thị kết quả.

## Test

- `flutter analyze`: không có vấn đề.
- `flutter test`: 105/105 pass (85 unit, 20 widget), gồm 22 unit và 4 widget mới.
- Bao phủ no login, missing/foreign goal, blank/invalid/0/negative/decimal,
  1 và 1.000.000.000 hợp lệ, vượt max, storage failure, success,
  progress 0/50/100%, đọc lại/snapshot lặp không duplicate, migration.
- Widget test bao phủ input, lỗi/pending save, lịch sử theo giờ Việt Nam,
  rời rồi vào lại detail và đổi user/logout không để lại lịch sử cũ.
- Emulator: 26/26 test pass (23 nhóm tình huống + 3 test cha), kiểm tra write nguyên tử, malformed amount, replay/record edit,
  migration, xóa cùng goal, thao tác đồng thời và goal chưa có ledger.
- Assertion tích hợp seed Transaction Thu 1.000 VND/Chi 200 VND rồi góp vào goal:
  toàn bộ document Transaction và totalIncome = 1.000 / totalExpense = 200
  trước/sau đều giống nhau. Test dùng demo project/Emulator, không production.
- Rules chưa deploy lên Firebase production; chưa chạy Firebase SDK trên thiết bị thật.

Lệnh rules test:

```powershell
firebase emulators:exec --project demo-personal-expense --only firestore,auth "node --test test/integration/firestore_rules.test.mjs test/integration/savings_goal_rules.test.mjs test/integration/savings_contribution_rules.test.mjs"
```

## File tạo/sửa trong bước này

- Tạo domain: `savings_contribution.dart`, `savings_contribution_repository.dart`,
  `contribution_validation.dart`, `add_contribution_use_case.dart`,
  `get_goal_progress_use_case.dart`, `savings_progress_calculator.dart`.
- Tạo data: `savings_contribution_codec.dart`, `firestore_savings_contribution_repository.dart`.
- Tạo presentation: `contribution_controller.dart`, `contribution_section.dart`.
- Sửa domain: `savings_goal_repository.dart`, `savings_progress.dart`.
- Sửa data: `savings_goal_codec.dart`, `firestore_savings_goal_repository.dart`.
- Sửa presentation: `savings_goal_providers.dart`, `savings_goal_detail_page.dart`,
  `savings_goal_formatting.dart`.
- Sửa mã lỗi: `lib/core/errors/domain_result.dart`, `error_message.dart`.
- Sửa `firestore.rules`, `README.md`, `docs/savings_goals.md`.
- Tạo test: `test/support/fake_savings_contribution_repository.dart`,
  `test/unit/savings_contributions_test.dart`, `test/widget/savings_contribution_ui_test.dart`,
  `test/integration/savings_contribution_rules.test.mjs`.
- Sửa fake goal repository và các regression test: `savings_goals_test.dart`,
  `savings_goal_codec_test.dart`, `savings_goal_use_cases_test.dart`, `savings_validation_test.dart`.
- Tạo tài liệu này: `docs/savings_contributions.md`.
