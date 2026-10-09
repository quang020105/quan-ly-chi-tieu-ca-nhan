# Export Report

Triển khai theo các quy tắc Export Report người dùng cung cấp trong chat.
File 1/2 gốc chưa có trong workspace. Module tiếp tục kiến trúc hiện có,
không tạo lại project và không thêm giới hạn kỳ báo cáo hay số record.

## Quy tắc đã triển khai

- Phải đăng nhập. UID lấy từ session; category được kiểm tra tồn tại và thuộc
  người dùng trước khi tải giao dịch. Route `/reports` nằm trong shell yêu cầu login.
- Hai ngày bắt buộc, là ngày hợp lệ, `fromDate <= toDate`. Lọc theo
  `transactionDate`, bao gồm cả hai đầu; type/category tùy chọn; các filter dùng AND.
- Repository tải toàn bộ snapshot giao dịch của user từ server qua `getAll()`.
  Export độc lập danh sách/phân trang trên màn hình. Mỗi ID giao dịch chỉ có một record.
- Builder chỉ lấy ngày, loại, tên danh mục, số tiền nguyên và ghi chú; không xuất
  UID, ID giao dịch, password, session hay metadata xác thực. Nội dung ghi chú
  do người dùng nhập được giữ nguyên, ngoài đánh dấu an toàn trong CSV.
- Tổng thu/chi tính từ chính các dòng báo cáo; chênh lệch = thu - chi, có thể âm.
  Chỉ đọc Transaction, không đọc SavingsContribution hoặc schedule chưa phát sinh.
- CSV có đúng năm cột: `Ngày giao dịch`, `Loại`, `Danh mục`, `Số tiền`, `Ghi chú`.
  UTF-8 có BOM, xuống dòng CRLF, số tiền integer không thêm định dạng tiền tệ.
  Encoder xử lý comma, quote và newline. Không có giao dịch vẫn tạo header-only.
- PDF có tiêu đề `BÁO CÁO THU CHI CÁ NHÂN`, kỳ báo cáo, Tổng thu/Tổng chi/Chênh lệch,
  bảng `Ngày`, `Loại`, `Danh mục`, `Số tiền`, `Ghi chú`. Font Noto Sans local
  hiển thị tiếng Việt; bảng tự sang trang và lặp header. Kỳ rỗng hiển thị đúng
  `Không phát sinh giao dịch trong kỳ`.
- Lỗi validation/load/generate/write/share/open trả typed error, UI cho thử lại.
  Không coi danh sách rỗng là load failure, không báo thành công khi tạo file lỗi.
- Session được kiểm tra sau các await. Controller có version token, xóa kết quả
  cũ khi đổi filter/user, hủy artifact trả về muộn; nút Export khóa lúc đang chạy.
  Preview/share chỉ dùng artifact thuộc user đang đăng nhập.

## Quyết định triển khai kỹ thuật

- Form mặc định từ ngày 1 tháng hiện tại đến hôm nay theo VietnamClock. Người dùng
  được chọn kỳ khác; không giới hạn quá khứ/tương lai hoặc độ dài khoảng ngày.
- Thứ tự dòng tăng dần theo ngày, rồi ID để ổn định. Domain giữ tiền `int`;
  định dạng VND chỉ nằm trong adapter xuất PDF/presentation.
- Các ô CSV không tin cậy (danh mục/ghi chú) luôn được quote. Giá trị có dấu
  `=`, `+`, `-`, `@` (kể cả dạng fullwidth), hoặc tab/CR/LF đầu ô, được thêm
  apostrophe + tab bên trong ô đã quote. Kiểm tra ký tự đầu sau whitespace/control
  để tránh che giấu formula. Đây chỉ là encoding file, không sửa dữ liệu lưu.
  Lựa chọn dựa trên [OWASP CSV Injection](https://community.owasp.org/attacks/CSV_Injection);
  không bảo đảm giữ nguyên bảo vệ sau khi phần mềm bên ngoài sửa/lưu lại CSV.
- PDF dùng A4, font có sẵn kèm [giấy phép OFL](../assets/fonts/OFL.txt).
  Cell dài được tách thành các phần layout, giữ toàn bộ nội dung và grapheme
  (không cắt dấu tiếng Việt). Ngày/loại/amount chỉ xuất ở phần đầu của record,
  phần tiếp nối không cộng tổng lần nữa. Không đặt giới hạn tên/note mới.
- Native: ghi vào thư mục tạm riêng cho mỗi lần tạo, `.part` + flush + rename;
  chỉ trả artifact sau rename. Khi thất bại dọn file của chính lần ghi đó.
  Repository chỉ xóa đường dẫn nó đã tạo và có owner khớp, tránh xóa đường dẫn giả.
- Web: artifact giữ bytes trong memory; SharePlus chia sẻ hoặc download fallback.
  Nút Mở xem CSV/PDF trong app; preview CSV có phân trang riêng, file vẫn đầy đủ.
  Native share dùng XFile và truyền vị trí popup cho thiết bị cần share anchor.
  Dismiss không được báo đã chia sẻ; share lỗi giữ file để thử lại.
- Không sửa Firestore rules: module dùng repository giao dịch/danh mục đã giới
  hạn theo user và rules hiện có. Không tạo collection báo cáo hoặc ghi dữ liệu tài chính.

## Kiểm thử hộp trắng

Các ứng viên chính cho CFG/C1/C2:

- `sanitizeCsvCell()`: empty, dấu nguy hiểm, whitespace che dấu, dữ liệu thường.
- `escapeCsvValue()`: quoting/escaping delimiter, quote, newline và cell an toàn.
- `filterReportTransactions()`: các if-continue riêng cho owner, ngày, type,
  category, amount và duplicate; phù hợp def-use của `seen`/`selected`.
- `buildReportSummary()`: nhánh income/expense; def-use của income, expense, difference.
- `ReportFilterValidator.validate()` và `ExportReportUseCase.call()`: if-return
  tuần tự cho session, validation, load, generate, save, stale session và success.
- `splitPdfCell()`/`buildPdfTableRows()`: các phần tiếp nối và bảo toàn nội dung;
  là helper layout, không phải giới hạn nghiệp vụ.

Test mới: **53 unit + 4 widget = 57 test**. Bao phủ comma/quote/newline,
formula `=SUM(...)`/`+`/`-`/`@`, empty, UTF-8 tiếng Việt, foreign user,
AND filter, invalid date/category/type/format, toàn bộ snapshot 1.500 record,
session đổi giữa request, load/generate/save/share failure và retry.
Test PDF thực tạo bytes với font đóng gói: rỗng, 2.000 record, cell rất dài,
font lỗi và thử lại. Test IO ghi file hoàn chỉnh và chặn owner giả.

Kết quả chạy trên Flutter stable 3.38.7:

- `flutter analyze --no-pub`: không có issue.
- `flutter test --reporter expanded`: **373/373 pass**, gồm toàn bộ test trước đó.
- `flutter build web --debug --no-pub`: pass (gồm adapter Web và assets font).
- `tool/verify_report_pdf.py`: pass; PDF rỗng 1 trang, nhiều record 65 trang,
  cell dài 7 trang. Đọc text xác nhận 2.000 marker xuất hiện đúng một lần,
  header/tiếng Việt và bounds; đã render/kiểm tra hình trang rỗng, giữa/cuối,
  trang nội dung dài bằng Poppler.

Để lặp kiểm tra PDF, chạy Flutter tests trước (tạo fixtures trong
`.dart_tool/tmp/pdfs`), rồi `python tool/verify_report_pdf.py` với `pypdf`
và `pdfplumber`. Các fixture là output QA, không phải dữ liệu production.
Chia sẻ hệ điều hành được test bằng fake adapter/widget và build Web;
chưa smoke-test share sheet trên thiết bị thật trong bước này.

## File tạo/sửa trong bước Export Report

Tạo trong `lib/features/reports/domain/`:

- `report_models.dart`, `report_ports.dart`, `report_filter_validator.dart`
- `report_data_builder.dart`, `csv_cells.dart`, `export_report_use_case.dart`

Tạo trong `lib/features/reports/data/`:

- `report_text.dart`, `csv_report_generator.dart`, `pdf_report_generator.dart`
- `report_font_loader.dart`, `report_artifact_repository.dart`
- `report_artifact_repository_io.dart`, `report_artifact_repository_memory.dart`
- `share_report_file_actions.dart`

Tạo trong `lib/features/reports/presentation/`:

- `report_providers.dart`, `report_controller.dart`
- `reports_page.dart`, `report_preview_page.dart`

Tạo test/tool/assets/docs:

- `test/support/fake_report_services.dart`
- `test/unit/report_csv_test.dart`, `report_pdf_test.dart`
- `test/unit/export_report_use_case_test.dart`, `report_artifact_repository_test.dart`
- `test/widget/reports_test.dart`, `tool/verify_report_pdf.py`
- `assets/fonts/NotoSans-Regular.ttf`, `NotoSans-Bold.ttf`, `OFL.txt`, `README.md`
- `docs/reports.md`

Sửa:

- `lib/app/router.dart`, `lib/app/app_shell.dart`
- `lib/core/errors/domain_result.dart`, `lib/core/errors/error_message.dart`
- `test/unit/route_guard_test.dart`
- `pubspec.yaml`, `pubspec.lock`, `README.md`
