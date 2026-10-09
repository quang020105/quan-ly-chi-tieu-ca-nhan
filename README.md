# Personal Expense Manager

Ứng dụng Flutter Material 3 cho môn Kiểm thử và Đảm bảo chất lượng phần mềm.
Hiện đã có xác thực email/password, hồ sơ cơ bản, danh mục Thu/Chi và quản lý
mục tiêu tiết kiệm, ghi nhận đóng góp/lịch sử, CRUD giao dịch Thu/Chi, tìm kiếm/lọc
và một module lịch định kỳ, tự ghi nhận các occurrence đến hạn. Có lập/theo dõi
ngân sách tháng/năm cho tất cả Chi hoặc một danh mục Chi, với trạng thái và cảnh báo.
Dashboard có thống kê Thu/Chi/chênh lệch, biểu đồ Chi theo danh mục và bộ lọc kỳ.
Có xuất báo cáo CSV/PDF theo khoảng ngày, loại và danh mục, xem file và chia sẻ.

## Chạy ứng dụng

1. Dùng Flutter stable tương thích `pubspec.yaml` và chạy `flutter pub get`.
2. Firebase project hiện có cấu hình Android, Web và Windows trong
   `lib/firebase_options.dart`. iOS/macOS/Linux chưa được cấu hình.
3. Trong Firebase Console, bật Authentication → Email/Password và tạo
   Cloud Firestore database `(default)` nếu chưa có.
4. Triển khai rules trước khi dùng Firestore production:

```powershell
firebase deploy --only firestore:rules --project atomic-vault-448115-r9
flutter run
```

Lệnh deploy là bước vận hành do người quản lý Firebase thực hiện. Rules trong
workspace đã được kiểm thử cục bộ, chưa được deploy lên project production.

## Kiểm thử

```powershell
flutter analyze
flutter test
flutter test --coverage
firebase emulators:exec --config firebase.audit.json --project demo-personal-expense --only firestore,auth "node --test test/integration/*.test.mjs"
```

Rules test dùng Node.js test runner/fetch, Firebase CLI và Java tương thích
Firestore Emulator; không cần npm dependency riêng. Test tạo hai tài khoản
trong Auth Emulator và kiểm tra quyền bằng Firestore REST API trên localhost.
Không gửi dữ liệu hoặc token thử nghiệm lên Firebase production.

Để thử UI với emulator của cấu hình project hiện tại:

```powershell
firebase emulators:start --config firebase.audit.json --project demo-personal-expense --only firestore,auth
```

Trong terminal thứ hai, tùy chọn nạp dữ liệu development và chạy app:

```powershell
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:17180'
$env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:19199'
node tool/seed_emulator.mjs
flutter run -d chrome --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Với Android Emulator dùng host `10.0.2.2`. Không truyền dart-define này khi
chạy với Firebase thật. Dart-define emulator chỉ có tác dụng trong debug build,
dùng Firebase app riêng trong project `demo-personal-expense`. Seed từ chối
endpoint ngoài localhost; tài khoản cục bộ `demo@example.com / demo-password`.
Liên kết reset mật khẩu của Auth Emulator nằm trong log. Seed không chạy tự động,
không ghi đè giao dịch đã chỉnh/xóa và không được dùng làm dữ liệu thay thế khi tải lỗi.

Web demo mở bằng URL **http://localhost:PORT**, như URL mặc định Flutter Chrome.
Trong Firebase Auth Web SDK hiện tại, phần khôi phục emulator khi reload kiểm tra
hostname `localhost`; dùng frontend `127.0.0.1` có thể bỏ qua reconnect trong khi
sessionStorage vẫn giữ origin cũ. Backend emulator/seed vẫn dùng địa chỉ loopback
127.0.0.1. Nếu chạy `-d web-server`, mở URL bằng localhost tương ứng cổng server.

## Kiến trúc và phạm vi

`lib/app` lắp ghép dependency và route. Mỗi feature tách `data`, `domain`,
`presentation`; domain dùng kết quả Success/Failure có mã lỗi và constructor
injection. Repository chịu trách nhiệm Firebase, ownership và atomic write.

- [Quyết định triển khai ban đầu](docs/implementation_decisions.md)
- [Authentication/Profile/Categories: quy tắc, test, danh sách file](docs/auth_profile_categories.md)
- [Mục tiêu tiết kiệm: lựa chọn triển khai, test C1/C2 và def-use](docs/savings_goals.md)
- [Đóng góp: lưu riêng, tổng tiền, tiến độ phần trăm và kiểm thử](docs/savings_contributions.md)
- [Transaction CRUD: validator, idempotency, nguồn refresh và kiểm thử](docs/transactions.md)
- [Tìm kiếm/lọc giao dịch: quy tắc AND, xử lý phản hồi cũ, kiểm thử và danh sách file](docs/transaction_filters.md)
- [Định kỳ: module dùng chung, atomic occurrence, chính sách MONTH và kiểm thử hộp trắng](docs/recurring_transactions.md)
- [Ngân sách: công thức, biên trạng thái, nguồn expense và kiểm thử](docs/budgets.md)
- [Dashboard: calculator, bộ lọc, chart, xử lý phản hồi cũ và kiểm thử](docs/dashboard.md)
- [Export Report: CSV/PDF, bảo vệ dữ liệu, kiểm thử và danh sách file](docs/reports.md)
- [Audit hệ thống: requirement → code → unit/integration test, 12 luồng liên kết và rules](docs/requirements_traceability.md)
- [Ứng viên hộp trắng: input/output, decision, biến và def-use từ domain source](docs/white_box_candidates.md)
- [Unit test matrix hộp trắng: nhánh True/False, dữ liệu biên và All-p-use paths](docs/white_box_test_matrix.md)
- [Bàn giao demo: navigation, UI audit, cây thư mục, inventory, test và Implementation decisions](docs/demo_readiness.md)
- [UI/UX emerald-teal: design system, component, màn hình, file và test](docs/ui_redesign.md)

Audit integration bằng fake nằm trong `test/integration/*_test.dart`, chạy cùng
`flutter test` và không cần emulator. Bộ Auth/Firestore emulator chạy riêng:

```powershell
firebase emulators:exec --config firebase.audit.json --project demo-personal-expense --only firestore,auth "node --test test/integration/*.test.mjs"
```

File 1 và File 2 chưa có trong workspace. Các quy tắc đã triển khai dựa trên
nội dung người dùng cung cấp trực tiếp trong chat, chưa tự suy ra luật tài chính
ngoài phạm vi đó.

Login dẫn tới Dashboard. Navigation gồm đúng 5 mục: Dashboard, Giao dịch,
Ngân sách, Tiết kiệm, Cài đặt. Danh mục/Hồ sơ/Reports vào từ Cài đặt;
Giao dịch có lối vào Danh mục và Định kỳ. Báo cáo cũng vào được từ AppBar.
Happy path 16 bước nằm ở `test/widget/demo_happy_path_test.dart`, dùng các
repository fake cùng một financial store và processor/CSV/PDF/font loader thật.
Chưa có package hoặc thư mục `integration_test`; fake integration trong `test/integration`
và emulator tests vẫn chạy độc lập, không cần thiết bị cho suite Flutter.
