# Quản lý mục tiêu tiết kiệm

Nguồn yêu cầu đã nhận: tin nhắn mô tả feature và 10 rule trong chat.
File 1 chưa có trong workspace nên chưa thể khẳng định đã đối chiếu toàn bộ
nội dung File 1. Các lựa chọn chưa được quy định bên dưới là quyết định
triển khai, không phải ràng buộc nghiệp vụ mới.

Đóng góp và tiến độ đã được bổ sung ở bước tiếp theo. Xem
[storage riêng, công thức phần trăm và kiểm thử](savings_contributions.md).

## Phạm vi và quy tắc

- Có tab Tiết kiệm: danh sách, tạo, chi tiết, sửa, xóa có xác nhận.
- Tên và số tiền đích bắt buộc; deadline tùy chọn và chỉ kiểm tra ngày hợp lệ.
- Tên trim đầu/cuối; không giới hạn độ dài, không bắt buộc duy nhất.
- Target lưu `int` VND trong khoảng đóng 1..1.000.000.000.
- Validator nhận `int` hoặc chuỗi nguyên hệ thập phân. Không làm tròn decimal,
  không nhận double, chuỗi dạng số mũ, phân cách tiền hoặc hexadecimal.
- Không thêm giới hạn deadline, không cấm ngày quá khứ hoặc xa trong tương lai.
- Owner luôn lấy từ phiên đăng nhập; caller/form không truyền ownerId.
- Chỉ user sở hữu được đọc/sửa/xóa; danh sách, chi tiết và dialog cũ được loại
  khỏi giao diện khi phiên đổi. Rules kiểm tra UID và ownerId trên server.
- Mục tiêu mới có savedAmount = 0 và chưa có ledger đóng góp. Sửa chỉ thay
  name/targetAmount/deadline, giữ nguyên savedAmount và contributions.
- Lỗi lưu trả typed Failure; form giữ input và không hiển thị lưu thành công.
- Feature ghi savingsGoals và savingsContributions; không tạo Transaction Thu/Chi.

## Các quyết định triển khai

**Tiến độ:** theo rule mới, `savedAmount / targetAmount * 100` là phần trăm,
ví dụ 25/100 × 100 = 25%.
Domain giữ nguyên giá trị vượt đích, không tự tạo trạng thái hoàn thành/quá hạn.
Với target không dương (đầu vào không hợp lệ), hàm trả 0 để tránh chia cho 0.
UI hiển thị phần trăm thật và chỉ clamp giá trị thanh ProgressIndicator vào
0..1 theo API Flutter. VND/percent/date formatting nằm ở presentation layer.

**Deadline:** form nhận chuỗi yyyy-MM-dd, không dùng date picker có giới hạn
năm tự đặt. Dữ liệu lưu map year/month/day, domain dùng CalendarDate.
Không dùng DateTime.now() trong logic feature vì không có luật so sánh deadline
với hiện tại được cung cấp ở bước này.

**Contribution và xóa nguyên tử:** lịch sử nằm trong document riêng tại
`users/{uid}/savingsContributions/{goalId}`. Xóa goal và ledger trong một transaction;
rules buộc xóa cùng nhau. Dữ liệu nhúng của bản cũ được chuyển nguyên tử khi thêm
đóng góp đầu tiên; xem tài liệu đóng góp để biết schema và các kiểm thử mới.

Repository dùng constructor DI, kết quả typed, đọc/ghi riêng theo UID; sửa/xóa
đọc owner và ghi trong cùng Firestore transaction. Snapshot pending chưa được
hiển thị là đã lưu. Stream transformer truyền cancel trực tiếp tới subscription.

## Đơn vị kiểm thử dòng điều khiển C1/C2

| Hàm | Nhánh cần dựng CFG/test |
|---|---|
| validateGoalName | tên rỗng sau trim / hợp lệ |
| validateSavingsTarget | thiếu / int / kiểu khác / chuỗi rỗng / parse thất bại / hợp lệ; gọi validateVndAmount |
| validateVndAmount | <1 / >1.000.000.000 / trong khoảng |
| calculateSavingsProgress | target <=0 / chia tỷ lệ |
| validateGoalDeadline | null / rỗng / sai định dạng / năm không parse được / kiểm tra CalendarDate |
| CalendarDate.create | lỗi dựng ngày / normalized year,month,day sai / hợp lệ |
| validateGoalOwnership | owner khác / cùng user |
| CreateSavingsGoalUseCase.call, UpdateSavingsGoalUseCase.call | thiếu phiên / sai tên / sai target / sai deadline / kết quả repository |
| DeleteSavingsGoalUseCase.call | thiếu phiên / kết quả repository |
| GetSavingsGoalsUseCase.call, GetSavingsGoalUseCase.call | thiếu phiên / phiên đổi / owner sai / dữ liệu hoặc lỗi hợp lệ |

Không tuyên bố đạt 100% C1/C2: chưa đo coverage toàn bộ nhánh hoặc lập CFG theo
File 2. Use case chỉ orchestration; không gom logic tiền/ngày/owner vào một hàm.

## Đơn vị kiểm thử dòng dữ liệu / def-use

- `validateGoalName`: value → name sau trim → điều kiện isEmpty → Success(name).
- `validateSavingsTarget`: raw → value → amount đã parse → validateVndAmount →
  đầu ra int giữ nguyên; test cả int/raw, parse sai và hai biên hợp lệ.
- `calculateSavingsProgress`: targetAmount dùng ở điều kiện và mẫu số;
  savedAmount dùng ở tử số; kiểm tra 0, một phần, đủ đích, vượt đích.
- Create/Update: checkedName/checkedAmount/checkedDeadline chỉ truyền sang
  SavingsGoalDraft sau các nhánh Success; không gọi storage nếu validation lỗi.
- `SavingsGoalCodec`: int và CalendarDate đi qua encode/decode không đổi giá trị;
  editableFields không có ownerId/savedAmount/contributions.
- Update/Delete: ID từ use case tới repository; savedAmount/contributions giữ
  nguyên khi sửa và khi delete thất bại; toàn bộ aggregate biến mất khi xóa thành công.
- Get: UID chụp từ session dùng so với owner từng goal và với phiên ở mỗi event.

## Kiểm thử đã chạy

- `flutter analyze`: không có vấn đề.
- `flutter test`: 79 test pass (63 unit, 16 widget), gồm 34 test mới cho tiết kiệm.
- Target 0, 1, 1.000.000.000, 1.000.000.001, âm, không nguyên, thiếu tên,
  khác owner, storage failure và success đều có test.
- Widget test: validation/form, VND + raw percentage, pending save, giữ input
  khi lỗi, detail/edit/delete/cancel, đổi user/logout và đóng dialog của phiên cũ.
- Emulator rules: 14 nhóm tình huống pass (7 category + 7 savings; Node đếm 16
  test gồm 2 test cha). Kiểm tra integer field thật, anonymous/foreign access,
  giả mạo owner, deadline hợp lệ, preserve contribution và nguyên tử khi xóa.
- Fixture contribution và transaction được seed bằng quyền admin trong emulator;
  CRUD mục tiêu không thay đổi snapshot collection Transaction.
- Chưa kiểm thử Firebase SDK đầu cuối trên thiết bị thật; rules chưa deploy production.

## File tạo/sửa ở bước này

- Sửa `lib/features/savings_goals/domain/savings_validation.dart`.
- Tạo domain: `savings_goal.dart`, `savings_goal_repository.dart`,
  `savings_goal_use_cases.dart`, `savings_progress.dart`.
- Tạo data: `firestore_savings_goal_repository.dart`, `savings_goal_codec.dart`.
- Tạo presentation: `savings_goal_providers.dart`, `savings_goal_controller.dart`,
  `savings_goals_page.dart`, `savings_goal_detail_page.dart`, `savings_goal_form.dart`,
  `savings_goal_dialogs.dart`, `savings_goal_progress.dart`,
  `savings_goal_formatting.dart`, `savings_goal_load_error.dart`.
- Sửa `lib/app/router.dart`, `lib/app/app_shell.dart`,
  `lib/core/errors/domain_result.dart`, `lib/core/errors/error_message.dart`,
  `firestore.rules`, `README.md`, `docs/implementation_decisions.md`.
- Tạo test: `test/support/fake_savings_goal_repository.dart`,
  `test/unit/savings_validation_test.dart`, `test/unit/savings_goal_use_cases_test.dart`,
  `test/unit/savings_goal_codec_test.dart`, `test/widget/savings_goals_test.dart`,
  `test/integration/savings_goal_rules.test.mjs`.
- Tạo tài liệu này: `docs/savings_goals.md`.
