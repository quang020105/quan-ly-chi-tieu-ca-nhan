# Hướng dẫn clone và chạy Personal Expense Manager

Hướng dẫn chính sử dụng Windows PowerShell. Có hai cách chạy:

- **Demo local:** Firebase Auth/Firestore Emulator. Không cần quyền truy cập
  Firebase project của tác giả, không cần tạo Firebase project mới.
- **Firebase thật:** cấu hình Firebase project của bạn, bật Auth/Firestore và
  triển khai security rules trước khi chạy.

Người mới nên bắt đầu bằng **demo local trên Chrome**.

## 1. Chuẩn bị môi trường

| Công cụ | Cách dùng trong dự án |
| --- | --- |
| Git | Clone source code |
| Flutter stable | Bản đã kiểm tra: **3.38.7**, đi kèm Dart **3.10.7** |
| Chrome | Chạy bản Web, không cần Android Studio |
| Node.js | Bản đã dùng: **22.12.0**; dùng để chạy Firebase CLI và seed/tests |
| Java JDK | **21** cho Firestore Emulator |
| Firebase CLI | Bản đã dùng: **15.33.0** |
| Android Studio + Android SDK | Chỉ cần nếu chạy Android |

`pubspec.yaml` yêu cầu Dart `^3.10.7`. Không cần cài Dart riêng khi đã cài
Flutter. Để tái lập môi trường đã kiểm tra, chọn Flutter 3.38.7 trong
[SDK archive](https://docs.flutter.dev/install/archive); xem
[hướng dẫn cài Flutter](https://docs.flutter.dev/install/manual).

Thêm thư mục `bin` của Flutter vào PATH, cài Node.js và JDK 21, sau đó mở terminal
mới. Cài Firebase CLI một lần:

```powershell
npm install -g firebase-tools@15.33.0
```

Kiểm tra các công cụ:

```powershell
git --version
flutter --version
flutter doctor -v
node --version
npm --version
java --version
firebase --version
```

Nếu Java trên PATH chưa phải JDK 21, thiết lập trong **terminal chạy emulator**.
Thay đường dẫn bên dưới bằng thư mục JDK trên máy bạn:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Java\jdk-21'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
java --version
```

Các biến `$env:` chỉ áp dụng cho terminal hiện tại. Lần chạy đầu cần Internet
để tải package Flutter và thành phần Firebase Emulator. Khi chỉ chạy Web,
không cần sửa các cảnh báo `flutter doctor` dành riêng cho Android/Windows desktop.

## 2. Clone và cài dependencies

```powershell
git clone https://github.com/quang020105/quan-ly-chi-tieu-ca-nhan.git
cd quan-ly-chi-tieu-ca-nhan
flutter pub get
```

Tất cả lệnh bên dưới phải chạy tại **thư mục gốc repository**, nơi có
`pubspec.yaml`, `firebase.audit.json` và `firestore.rules`. Không chạy trong
`android/`, `lib/` hoặc một Flutter project khác.

Kiểm tra nhanh:

```powershell
Get-Location
Test-Path .\pubspec.yaml
Test-Path .\firebase.audit.json
Test-Path .\firestore.rules
Test-Path .\tool\seed_emulator.mjs
```

Bốn kết quả `Test-Path` phải là `True`. `pubspec.lock`, Firebase config và font
Noto Sans đã nằm trong repository; không cần tự tạo lại project hoặc chạy
`flutter pub upgrade` để demo.

## 3. Chạy demo local trên Web

Mở **hai terminal** tại thư mục gốc. Giữ terminal 1 chạy trong suốt phiên demo.

### Terminal 1: khởi động Auth và Firestore

```powershell
firebase emulators:start --config firebase.audit.json --project demo-personal-expense --only firestore,auth --export-on-exit=.emulator-data
```

Đợi thông báo **All emulators ready**. Cấu hình đang dùng:

| Dịch vụ | Địa chỉ |
| --- | --- |
| Firestore | `127.0.0.1:17180` |
| Authentication | `127.0.0.1:19199` |
| Emulator Hub | `127.0.0.1:14450` |
| Logging | `127.0.0.1:14550` |

Emulator UI hiện tắt trong `firebase.audit.json`; không có trang quản trị tại
cổng 4000. Hai emulator này không yêu cầu `firebase login` hoặc deploy rules;
Firestore nạp `firestore.rules` từ cấu hình local.

### Terminal 2: nạp dữ liệu demo và chạy app

```powershell
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:17180'
$env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:19199'
node tool/seed_emulator.mjs
flutter run -d chrome --web-port 18281 --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Chrome sẽ mở ứng dụng. Dùng địa chỉ **http://localhost:18281**. Với phiên bản
Firebase Auth Web SDK đang khóa trong dự án, dùng `localhost` cho frontend giúp
khôi phục kết nối emulator sau reload; backend vẫn dùng `127.0.0.1`.

Đăng nhập:

```text
Email:    demo@example.com
Password: demo-password
```

Seed tạo danh mục, giao dịch Thu/Chi, ngân sách và mục tiêu tiết kiệm để xem UI.
Seed chỉ chạy khi gọi lệnh, chỉ ghi vào project emulator `demo-personal-expense`
trên loopback; không thay thế dữ liệu khi ứng dụng tải lỗi. Chạy lại seed giữ
nguyên các record đã có và không tạo lại giao dịch seed đã chỉnh/xóa.

Có thể bỏ lệnh seed và đăng ký tài khoản mới ngay trên app. Tài khoản mới bắt
đầu với dữ liệu riêng, không tự nhận dữ liệu của tài khoản demo. Quên mật khẩu
trong Auth Emulator tạo liên kết reset ở log của terminal 1, không gửi email thật.

Nếu Flutter không tự mở Chrome, chạy Web Server thay thế:

```powershell
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 18281 --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Sau đó tự mở **http://localhost:18281**, dù terminal in URL `127.0.0.1`.

### Nếu dùng Bash trên macOS/Linux

Các lệnh clone, `flutter pub get` và khởi động Firebase Emulator vẫn giống trên.
Trong terminal 2 dùng cú pháp biến môi trường của Bash thay cho `$env:`:

```bash
export FIRESTORE_EMULATOR_HOST='127.0.0.1:17180'
export FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:19199'
node tool/seed_emulator.mjs
flutter run -d chrome --web-port 18281 --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Đây là chạy **Web** trên Chrome; không phải cấu hình thêm app native macOS/Linux.
Máy vẫn cần Flutter tương thích, Node.js, Firebase CLI và Java 21 trên PATH.

### Dừng và giữ dữ liệu cho lần chạy sau

1. Nhấn `q` trong terminal Flutter để dừng app.
2. Nhấn `Ctrl+C` **một lần** trong terminal emulator, đợi hoàn tất export và shutdown.
3. Dữ liệu Auth/Firestore được lưu ở `.emulator-data/` nhờ `--export-on-exit`.

Khi thư mục export đã tồn tại, lần sau dùng:

```powershell
firebase emulators:start --config firebase.audit.json --project demo-personal-expense --only firestore,auth --import=.emulator-data --export-on-exit=.emulator-data
```

Sau đó chạy lại lệnh Flutter ở terminal 2; không bắt buộc seed lại. Nếu chưa có
export, dùng lệnh khởi động lần đầu **không có `--import`**. Nếu chạy emulator
không export/import, tài khoản và dữ liệu thường mất khi emulator dừng. Thư mục
`.emulator-data/` là dữ liệu local, được bỏ qua bởi Git.

## 4. Chạy Android với Firebase Emulator

Cài Android Studio, Android SDK/Command-line Tools và tạo Android Virtual Device
trong Device Manager. Hoàn tất thiết lập theo
[hướng dẫn Android của Flutter](https://docs.flutter.dev/platform-integration/android/setup).

```powershell
flutter doctor --android-licenses
flutter doctor -v
flutter devices
```

Khởi động Android Emulator và giữ Firebase Emulator ở terminal 1 như mục 3.
Trong terminal 2, dùng **`10.0.2.2`** để Android Emulator truy cập máy tính host:

```powershell
flutter run -d emulator-5554 --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Thay `emulator-5554` bằng device ID mà `flutter devices` hiển thị. Tài khoản demo
chỉ có sau khi đã seed ở terminal máy tính; seed vẫn dùng `127.0.0.1`, không dùng
`10.0.2.2`. Không cần sửa `google-services.json` để chạy debug emulator: app nhận
Firebase instance emulator riêng từ `lib/main.dart`.

Nếu dùng điện thoại Android thật qua USB, bật USB debugging và dùng `adb reverse`
(Android SDK `platform-tools` cần có trên PATH). Ví dụ thay `DEVICE_ID` bằng ID thật:

```powershell
adb -s DEVICE_ID reverse tcp:17180 tcp:17180
adb -s DEVICE_ID reverse tcp:19199 tcp:19199
flutter run -d DEVICE_ID --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Đây là kết nối emulator qua USB; không cần mở Firestore/Auth ra mạng LAN.

## 5. Chạy Windows desktop (tùy chọn)

Cài Visual Studio với workload **Desktop development with C++**, hoàn tất phần
Windows của `flutter doctor -v`, giữ Firebase Emulator đang chạy, rồi:

```powershell
flutter run -d windows --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 --dart-define=FIRESTORE_EMULATOR_PORT=17180 --dart-define=AUTH_EMULATOR_PORT=19199
```

Web và Windows đều kết nối emulator trên loopback. Android/Web/Windows có cấu
hình Firebase hiện tại; iOS/macOS/Linux chưa được cấu hình trong
`lib/firebase_options.dart`, nên không phải đường chạy được bàn giao ở bước này.

## 6. Chạy với Firebase project riêng

Đây là lựa chọn riêng với demo local. Cấu hình đang commit trỏ đến project
`atomic-vault-448115-r9` của tác giả; clone repo không cấp quyền quản trị project
đó. Người muốn tự vận hành nên cấu hình project mình sở hữu.

### 6.1. Tạo và cấu hình Firebase

Trong [Firebase Console](https://console.firebase.google.com/):

1. Tạo/chọn Firebase project của bạn.
2. Authentication → Sign-in method → bật **Email/Password**.
3. Tạo Cloud Firestore database **`(default)`**, Standard edition.
4. Với Web, kiểm tra Authentication → Settings → Authorized domains có
   `localhost` và domain nơi bạn chạy app.

Cài FlutterFire CLI và đăng nhập tài khoản có quyền trên project đó:

```powershell
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --project=YOUR_FIREBASE_PROJECT_ID --platforms=android,web,windows
```

Thay `YOUR_FIREBASE_PROJECT_ID` bằng **project ID**, không phải display name.
Nếu chỉ dùng Android/Web, chọn `--platforms=android,web`. FlutterFire tạo/cập nhật
Firebase app/config cho các platform được chọn theo
[quy trình cấu hình chính thức](https://firebase.google.com/docs/flutter/setup).
Giữ Android application ID hiện tại `com.example.quan_ly_chi_tieu_ca_nhan` khi
cấu hình app Android tương ứng.

Nếu PowerShell không nhận lệnh `flutterfire`, thêm Dart pub global bin vào PATH
terminal rồi thử lại (điều chỉnh nếu bạn đặt `PUB_CACHE` riêng):

```powershell
$env:PATH = "$env:LOCALAPPDATA\Pub\Cache\bin;$env:PATH"
flutterfire --version
```

Kiểm tra `lib/firebase_options.dart`, `firebase.json` và
`android/app/google-services.json` dùng cùng project mới; project ID cũ trong
metadata Flutter của `firebase.json` cũng phải được cập nhật theo cấu hình mới.
Giữ mục `firestore.rules` trong `firebase.json`; không thay rules bằng allow-all.

### 6.2. Deploy rules vào project của bạn

```powershell
firebase deploy --only firestore:rules --project YOUR_FIREBASE_PROJECT_ID
```

Lệnh này thay đổi rules trên Firebase thật, chỉ chạy với project bạn sở hữu hoặc
được giao quản lý. Người chạy demo local không cần bước deploy này.

### 6.3. Chạy app với Firebase thật

```powershell
flutter pub get
flutter run -d chrome
```

Hoặc chọn device Android/Windows qua `flutter devices`. **Không truyền các
`--dart-define` emulator**. Đăng ký tài khoản mới trên Firebase thật; tài khoản
`demo@example.com / demo-password` do seed local tạo không tồn tại tự động trên
project thật. Cũng không chạy `tool/seed_emulator.mjs` để nạp dữ liệu production.

Kết nối emulator chỉ bật trong **debug** khi có `FIREBASE_EMULATOR_HOST`;
`--release` không dùng emulator mà đọc Firebase config thật. Vì vậy không dùng
`--release` để chạy theo đường demo local.

## 7. Dữ liệu lưu ở đâu?

- Auth giữ tài khoản email/password.
- Danh mục: Firestore `users/{uid}/categories`.
- Thu/Chi: Firestore `users/{uid}/transactions`.
- Ngân sách: `users/{uid}/budgets`; mục tiêu: `users/{uid}/savingsGoals`;
  đóng góp: `users/{uid}/savingsContributions`.
- Chế độ emulator: dữ liệu ở emulator máy tính, có thể export/import như mục 3.
- Chế độ Firebase thật: dữ liệu ở Cloud Firestore của project được cấu hình,
  có thể xem trong Firebase Console → Firestore Database → Data.

`uid` luôn từ phiên đăng nhập; tài khoản khác không đọc được dữ liệu của nhau.
CSV/PDF là file xuất báo cáo, không phải database của app.

## 8. Chạy kiểm tra

Tại thư mục gốc, không cần Firebase Emulator cho suite Flutter:

```powershell
flutter analyze
flutter test
flutter test --coverage
```

`flutter test` bao gồm unit/widget và integration bằng fake repository. Coverage
ghi ở `coverage/lcov.info`. Bộ kiểm tra gần nhất khi viết hướng dẫn: **585 tests
pass**, analyze không có lỗi. Không có package/thư mục `integration_test`, nên
không chạy `flutter test integration_test` trong cấu hình hiện tại.

Để kiểm thử Auth/Firestore security rules thật trên emulator, dừng phiên emulator
demo đang dùng cùng cổng trước, rồi chạy:

```powershell
firebase emulators:exec --config firebase.audit.json --project demo-personal-expense --only firestore,auth "node --test test/integration/*.test.mjs"
```

Lệnh tự khởi động/dừng emulator riêng cho test; không import `.emulator-data/`.
Các test dùng Node.js test runner/fetch, không cần `npm install` trong repo.

## 9. Lỗi thường gặp

| Hiện tượng | Cách xử lý |
| --- | --- |
| `Could not load config file firebase.audit.json` | Kiểm tra `Get-Location`, `Test-Path .\firebase.audit.json`; `cd` về đúng repo. Nếu file thiếu trong clone, lấy bản repo có file này. Không tự đổi sang config/cổng khác khi app vẫn dùng cổng audit. |
| `flutter`, `firebase`, `node` hoặc `java` không được nhận diện | Cài công cụ/kiểm tra PATH; mở terminal mới sau khi cài. Firebase CLI dùng lệnh npm ở mục 1. |
| Dart SDK không phù hợp | Kiểm tra `flutter --version`; dùng Flutter có Dart từ 3.10.7 trong phạm vi `^3.10.7`, tốt nhất bản đã kiểm tra ở mục 1. |
| Firestore Emulator báo lỗi Java/class version | Kiểm tra `java --version` trong chính terminal đó; chọn JDK 21 bằng `JAVA_HOME` và PATH. |
| `punycode` deprecation warning | Đây là cảnh báo từ tooling Node. Nếu tiếp theo vẫn có `All emulators ready`, có thể chạy app; xem dòng `Error` riêng nếu emulator thực sự không khởi động. |
| Cổng đang được sử dụng | Dừng phiên emulator/web-server cũ của bạn. Cổng audit gồm 17180, 19199, 14450, 14550; nếu tự đổi port phải đổi config và dart-define/env tương ứng. |
| Seed không kết nối được | Chờ emulator ready; đặt **cả hai** biến `$env:` ở terminal seed, đúng host/port audit. |
| App loading/error khi dùng emulator | Giữ emulator chạy; kiểm tra đủ host và hai dart-define port. Biến `$env:` phục vụ seed không thay thế dart-define của Flutter. |
| Web lỗi đăng nhập sau reload | Dùng URL `localhost`, không dùng frontend `127.0.0.1`; dừng/mở lại phiên Chrome do Flutter chạy nếu đang giữ phiên origin cũ. |
| `No supported devices connected` | Chạy `flutter devices`; cài Chrome cho Web hoặc mở Android Virtual Device trước khi dùng device ID. |
| `permission-denied` trên Firebase thật | Kiểm tra project ID/config, database `(default)`, tài khoản login và rules đã deploy; không chuyển rules sang allow-all. |
| Đăng nhập demo báo sai tài khoản | Seed trước trên đúng emulator, hoặc đăng ký tài khoản mới. Sau khi restart emulator không import, cần seed/đăng ký lại. |
| Mất dữ liệu sau khi tắt emulator | Bật export/import theo mục 3; dữ liệu emulator không tự lưu bền như Firebase thật. |
| UI/PDF thiếu font hoặc lỗi asset | Kiểm tra `assets/fonts/NotoSans-Regular.ttf`, `NotoSans-Bold.ttf` có trong clone và chạy `flutter pub get` tại root. |

Nếu vẫn lỗi, gửi lệnh đã chạy, thông báo lỗi đầy đủ, kết quả `flutter --version`
và `flutter doctor -v` để xác định phần môi trường bị thiếu.

## Tài liệu tham khảo

- [Cài Flutter](https://docs.flutter.dev/install/manual)
- [Thiết lập Android](https://docs.flutter.dev/platform-integration/android/setup)
- [Firebase Local Emulator Suite: cài đặt, import/export](https://firebase.google.com/docs/emulator-suite/install_and_configure)
- [Kết nối Firestore Emulator và Java](https://firebase.google.com/docs/emulator-suite/connect_firestore)
- [Cấu hình Firebase cho Flutter](https://firebase.google.com/docs/flutter/setup)
