# Personal Expense Manager

Ứng dụng Flutter Material 3 cho môn Kiểm thử và Đảm bảo chất lượng phần mềm.
Hiện đã có xác thực email/password, hồ sơ cơ bản, danh mục Thu/Chi và quản lý
mục tiêu tiết kiệm, ghi nhận đóng góp/lịch sử, CRUD giao dịch Thu/Chi, tìm kiếm/lọc
và một module lịch định kỳ, tự ghi nhận các occurrence đến hạn. Có lập/theo dõi
ngân sách tháng/năm cho tất cả Chi hoặc một danh mục Chi, với trạng thái và cảnh báo.
Dashboard có thống kê Thu/Chi/chênh lệch, biểu đồ Chi theo danh mục và bộ lọc kỳ.
Có xuất báo cáo CSV/PDF theo khoảng ngày, loại và danh mục, xem file và chia sẻ.

## Clone và chạy nhanh (Windows PowerShell)

Xem [hướng dẫn đầy đủ cho người mới](docs/getting_started.md): cài môi trường,
clone, Web/Android/Windows, Firebase riêng, lưu dữ liệu emulator và xử lý lỗi.

Cách dưới đây chạy hoàn toàn bằng **Firebase Emulator local**, không cần quyền
trên Firebase project của tác giả. Chuẩn bị Git, Flutter **3.38.7 / Dart 3.10.7**
(môi trường đã kiểm tra), Chrome, Node.js **22** và JDK **21**. Thêm các công cụ
vào PATH, mở terminal mới, rồi cài Firebase CLI:

```powershell
npm install -g firebase-tools@15.33.0
git clone https://github.com/quang020105/quan-ly-chi-tieu-ca-nhan.git
cd quan-ly-chi-tieu-ca-nhan
flutter doctor -v
flutter pub get
```

**Terminal 1**, tại root repository có `pubspec.yaml` và `firebase.audit.json`:

```powershell
firebase emulators:start --config firebase.audit.json --project demo-personal-expense --only firestore,auth --export-on-exit=.emulator-data
```

Đợi **All emulators ready**, giữ terminal này chạy.

**Terminal 2**, cũng tại root repository:

```powershell
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:17180'
$env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:19199'
node tool/seed_emulator.mjs
flutter run -d chrome --web-port 18281 --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Mở **http://localhost:18281**, đăng nhập **demo@example.com / demo-password**.
Cũng có thể bỏ seed và đăng ký tài khoản mới. Không cần `firebase login` hoặc
deploy rules cho demo local. `firebase.audit.json` dùng Firestore **17180** và
Auth **19199**, khác cổng mặc định trong `firebase.json`; không trộn hai cấu hình.

Nhấn `q` để dừng Flutter, `Ctrl+C` một lần và đợi emulator export/shutdown.
Lần sau, khi `.emulator-data/` đã tồn tại, khởi động bằng:

```powershell
firebase emulators:start --config firebase.audit.json --project demo-personal-expense --only firestore,auth --import=.emulator-data --export-on-exit=.emulator-data
```

Android Emulator dùng host `10.0.2.2`; hướng dẫn device ID/USB/Windows nằm trong
[getting_started.md](docs/getting_started.md). Emulator chỉ hoạt động trong debug.
Nếu muốn dùng Firebase thật, làm theo phần **Firebase project riêng** trong hướng
dẫn và chạy Flutter không có dart-define emulator. iOS/macOS/Linux chưa được cấu hình.

Nếu gặp `Could not load config file firebase.audit.json`, kiểm tra đang đứng đúng
thư mục repo bằng `Get-Location` và `Test-Path .\firebase.audit.json`.

## Kiểm thử

```powershell
flutter analyze
flutter test
flutter test --coverage
```

Suite Flutter gồm unit/widget/integration bằng fake, không cần emulator. Để chạy
Auth/Firestore rules tests riêng, dừng emulator demo đang dùng cùng cổng rồi:

```powershell
firebase emulators:exec --config firebase.audit.json --project demo-personal-expense --only firestore,auth "node --test test/integration/*.test.mjs"
```

Rules tests dùng Node.js test runner/fetch, không cần npm dependency riêng và
không import dữ liệu demo. Chi tiết và cách đọc kết quả nằm trong hướng dẫn chạy.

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
