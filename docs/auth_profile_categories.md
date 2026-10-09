# Authentication, Profile và Category CRUD

Nguồn yêu cầu: tin nhắn người dùng yêu cầu A/B/C trong chat hiện tại.
File 1 và File 2 chưa nằm trong workspace. Phần này chỉ triển khai phạm vi
được mô tả trực tiếp, không suy ra luật giao dịch/ngân sách.

## Hành vi

- Đăng ký, đăng nhập email/password; Firebase quản lý chính sách mật khẩu.
- Gửi email đặt lại mật khẩu; thông báo trung tính để không tiết lộ sự tồn tại
  của tài khoản. Lỗi mạng vẫn trả lỗi, không hiển thị thông báo gửi thành công.
- Đăng xuất; theo dõi `userChanges()` để cập nhật cả phiên và displayName.
- go_router chờ khôi phục phiên; các route nghiệp vụ đều yêu cầu đăng nhập.
- Hồ sơ hiển thị email bằng SelectableText; chỉ displayName có thể chỉnh sửa.
- Danh mục: thêm, xem danh sách, sửa, xóa có xác nhận; loại income/expense.
- Validation tên: trim đầu/cuối, từ chối chuỗi rỗng; không giới hạn độ dài,
  không cấm trùng tên. Đây là lựa chọn triển khai tối thiểu theo yêu cầu.
- Không thêm luật ngăn xóa danh mục có giao dịch khi chưa có đặc tả liên quan.

## Thiết kế và quyết định triển khai

- Widget chỉ giữ input và trạng thái giao diện. Validation gọi hàm domain.
- Riverpod controllers chạy use case, khóa thao tác khi đang xử lý,
  và chỉ báo thành công khi nhận `Success` sau khi repository hoàn tất.
- Use case và repository nhận dependency bằng constructor; provider là nơi
  lắp ghép dependency. Unit/widget test thay repository bằng fake.
- Profile sử dụng displayName/email của Firebase Auth, không tạo bản sao hồ sơ
  trên Firestore. Mỗi cập nhật tên là một thao tác, tránh lưu nhiều bước.
- Category lưu tại `users/{uid}/categories/{categoryId}` với ba field
  `ownerId`, `name`, `type`. ID do Firestore sinh; UID lấy từ AuthSession.
- Repository không nhận ownerId từ caller. Đường dẫn lồng user, điều kiện query
  ownerId, kiểm tra dữ liệu trả về và security rules cùng bảo vệ quyền sở hữu.
- Sửa/xóa dùng transaction để kiểm tra bản ghi và ghi atomically. Thêm dùng
  một document write. Snapshot có pending writes chưa được hiển thị như đã lưu.
- Danh sách sắp xếp theo tên trên client là lựa chọn giao diện, không phải luật.
- Provider danh mục tạo lại subscription khi UID đổi; use case cũng từ chối
  dữ liệu khác owner hoặc kết quả của phiên cũ. Không giữ danh sách user trước
  khi provider đang nạp lại.
- Chỉ đường dẫn category có quyền Firestore; các collection chưa triển khai
  bị từ chối mặc định. Rules không tự tạo quyền cho feature tương lai.

## Đơn vị kiểm thử hộp trắng

| Hàm/use case | Nhánh hoặc dữ liệu có thể kiểm thử |
|---|---|
| validateCategoryName | rỗng sau trim / tên hợp lệ, truyền tên đã chuẩn hóa |
| validateCategoryType | income / expense / giá trị khác hoặc null |
| CreateCategoryUseCase.call | chưa đăng nhập / sai tên / sai loại / kết quả repository |
| UpdateCategoryUseCase.call | cùng validation tạo; truyền đúng id/name/type |
| DeleteCategoryUseCase.call | chưa đăng nhập / kết quả xóa thành công hoặc lỗi |
| GetCategoriesUseCase.call | chưa đăng nhập / phiên đổi / owner sai / kết quả hợp lệ |
| validateEmailInput, validatePasswordInput | input thiếu / hợp lệ; giữ nguyên password |
| RegisterUseCase, SignInUseCase, ResetPasswordUseCase, SignOutUseCase | validation và truyền kết quả lỗi/thành công |
| UpdateDisplayNameUseCase.call | phiên thiếu / chuẩn hóa tên / kết quả repository |
| authRedirect | đang khôi phục / lỗi phiên / public route / protected route |
| mapFirebaseError | mã Firebase → enum lỗi miền |

Đã chạy `flutter analyze` và `flutter test`: 36 unit test, 9 widget test.
Các test UI gồm form danh mục, login/register/reset, profile, route guard,
chuyển user và CRUD thành công/thất bại. Widget counter mẫu được thay thế.

Đã chạy Firebase Emulator qua Node test runner, không dùng production:
7 nhóm kiểm thử rules (Node báo 8 test tính cả test cha) đều pass.
Chưa đo phần trăm C1/C2/def-use toàn dự án; không coi test fake là bằng chứng
đã kiểm thử Firebase SDK đầu cuối trên thiết bị thật.

## File tạo/sửa trong giai đoạn này

- Sửa: `lib/main.dart`, `lib/core/errors/domain_result.dart`, `firebase.json`,
  `README.md`, `docs/implementation_decisions.md`.
- Tạo `lib/app/`: `app.dart`, `app_shell.dart`, `providers.dart`,
  `route_guard.dart`, `router.dart`, `widgets.dart`.
- Tạo core: `auth/auth_session.dart`, `errors/error_message.dart`,
  `errors/firebase_error_mapper.dart`, `state/operation_controller.dart`,
  `utils/form_validation.dart`.
- Tạo `features/auth/`: `data/firebase_auth_repository.dart`,
  `domain/auth_repository.dart`, `domain/auth_use_cases.dart`,
  `presentation/auth_controller.dart`, `presentation/auth_page.dart`.
- Tạo `features/profile/`: `data/firebase_profile_repository.dart`,
  `domain/profile_repository.dart`, `domain/update_display_name_use_case.dart`,
  `presentation/profile_controller.dart`, `presentation/profile_page.dart`.
- Tạo `features/categories/`: `data/firestore_category_repository.dart`,
  `domain/category.dart`, `domain/category_repository.dart`,
  `domain/category_use_cases.dart`, `domain/category_validation.dart`,
  `presentation/category_controller.dart`, `presentation/category_form.dart`,
  `presentation/categories_page.dart`.
- Tạo `firestore.rules`, `test/support/fakes.dart`,
  `test/unit/auth_profile_test.dart`, `test/unit/category_use_cases_test.dart`,
  `test/unit/route_guard_test.dart`, `test/widget/forms_test.dart`,
  `test/widget/app_flow_test.dart`, `test/integration/firestore_rules.test.mjs`,
  `docs/auth_profile_categories.md`.
- Xóa `test/widget_test.dart` (test counter không còn phù hợp).

Các file validator tiền/ngày và test của giai đoạn trước được giữ lại.
