# UI/UX emerald-teal

Phạm vi: làm đẹp presentation layer của Personal Expense Manager. Không thêm tính
năng, thay đổi quy tắc tài chính, nguồn dữ liệu, route, controller hoặc provider.
Đối chiếu SHA-256 với đầu bước này: 109 file domain/data/state/auth/time/router
được giữ nguyên. Không thêm dữ liệu giả vào ứng dụng khi tải lỗi.

## Design system

`lib/core/presentation/theme/` chứa các token và theme Material 3 dùng chung:

| Token | Giá trị |
| --- | --- |
| primary | #0F766E |
| primaryContainer | #DFF7F3 |
| accent | #14B8A6 |
| background | #F6FBFA |
| surface | #FFFFFF |
| textPrimary | #1F2937 |
| textSecondary | #6B7280 |
| success | #16A34A |
| warning | #F59E0B |
| error | #DC2626 |
| border | #E5E7EB |

Các màu tint và màu chữ trạng thái bổ sung cũng được khai báo tập trung ở
`AppColors`; không rải literal màu trong màn hình. Spacing dùng 4/8/12/16/20/24/32.
Card bo 20px, input/button 12px, pill 100px. Font Noto Sans Regular/Bold sử dụng
asset sẵn có, hiển thị tiếng Việt; số tiền dùng chữ đậm và tabular figures.

`AppTheme.light` bao gồm color/text theme, AppBar, navigation bar, input, button,
card, chip, dialog, bottom sheet, snackbar, progress, divider và list tile.
Navigation giữ nguyên năm tab và các callback điều hướng, với pill teal nhạt
và icon/label màu primary cho tab chọn.

## Component mới

| Component | Công dụng |
| --- | --- |
| AppCard | Surface trắng, border và shadow nhẹ, padding thống nhất |
| AppIconTile | Icon trạng thái trên nền tint; bỏ icon trang trí khỏi semantics |
| AppSummaryCard | Nhãn, icon và số liệu lớn cho Dashboard |
| AppSectionHeader | Page/section title, caption và action; tiêu đề co theo mobile |
| AppPrimaryButton | Nút chính, spinner khi chờ; giữ callback/disabled từ màn hình |
| AppSearchField | Search field dùng chung, giữ controller và onChanged |
| AppBadge | Nhãn trạng thái có màu và icon |
| AppEmptyState | Icon và thông điệp chưa có dữ liệu; có thể cuộn khi ít chiều cao |
| AppLoadingState | Spinner và nhãn tải dữ liệu |
| AppErrorState | Icon lỗi, thông điệp và nút thử lại |
| appSnackBar | Feedback success/error/info thống nhất |

Các component không gọi Firebase, không tính lại tổng tài chính, không thay đổi
điều kiện bật/tắt hành động. `AppPrimaryButton.buttonKey` đặt vào FilledButton
bên trong để giữ các kiểm tra thao tác hiện có.

## Cải thiện màn hình

- Dashboard: header/refresh gọn, filter trong card riêng; filter và reset cùng
  hàng khi đủ rộng. Các ô Thu/Chi/Chênh lệch có icon, màu trạng thái và chữ tiền
  lớn; tự chuyển 3/2/1 cột. Chart/legend và so sánh tháng có card riêng.
- Giao dịch: nhóm action rõ, Thêm Chi là nút primary, search/filter đồng bộ;
  card có icon Thu/Chi, tiền màu xanh/đỏ, metadata nhẹ và hàng thao tác riêng.
- Ngân sách: làm nổi số đã chi, giữ đủ hạn mức/còn lại/% sử dụng; progress đổi
  màu theo status có sẵn, badge và thông báo cảnh báo dễ đọc.
- Tiết kiệm: card mục tiêu, tên/deadline/progress rõ ràng; số đã đạt và đích
  nổi bật; thêm đóng góp là primary action, lịch sử dùng card gọn.
- Cài đặt/Hồ sơ: card tài khoản và các section Tài khoản/Công cụ, email màu chữ
  phụ và vẫn chỉ hiển thị; đường dẫn vào feature giữ nguyên.
- Authentication/Danh mục/Định kỳ/Báo cáo: đồng bộ card, typography, button,
  trạng thái tải/rỗng/lỗi và form theo theme chung.

Thông điệp validation, giá trị field, bàn phím số, DatePicker, xác nhận xóa,
ownership, requestId/idempotency và retry dữ liệu giữ nguyên. Action có tooltip,
tap target tối thiểu 48px; màu đi kèm nhãn/icon, không dùng màu làm tín hiệu duy nhất.

## File tạo

```text
lib/core/presentation/app_ui.dart
lib/core/presentation/theme/app_colors.dart
lib/core/presentation/theme/app_radius.dart
lib/core/presentation/theme/app_spacing.dart
lib/core/presentation/theme/app_text_styles.dart
lib/core/presentation/theme/app_theme.dart
lib/core/presentation/widgets/app_badge.dart
lib/core/presentation/widgets/app_button.dart
lib/core/presentation/widgets/app_card.dart
lib/core/presentation/widgets/app_search_field.dart
lib/core/presentation/widgets/app_section_header.dart
lib/core/presentation/widgets/app_snackbar.dart
lib/core/presentation/widgets/app_states.dart
lib/core/presentation/widgets/app_summary_card.dart
test/widget/populated_layout_test.dart
docs/ui_redesign.md
```

## File sửa trong bước UI

```text
lib/app/app.dart
lib/app/app_shell.dart
lib/app/bootstrap.dart
lib/app/widgets.dart
lib/features/auth/presentation/auth_page.dart
lib/features/budgets/presentation/budget_card.dart
lib/features/budgets/presentation/budget_form.dart
lib/features/budgets/presentation/budgets_page.dart
lib/features/categories/presentation/categories_page.dart
lib/features/categories/presentation/category_form.dart
lib/features/dashboard/presentation/dashboard_page.dart
lib/features/dashboard/presentation/dashboard_summary_view.dart
lib/features/profile/presentation/profile_page.dart
lib/features/profile/presentation/settings_page.dart
lib/features/recurring_transactions/presentation/recurring_form.dart
lib/features/recurring_transactions/presentation/recurring_page.dart
lib/features/reports/presentation/reports_page.dart
lib/features/savings_goals/presentation/contribution_section.dart
lib/features/savings_goals/presentation/savings_goal_detail_page.dart
lib/features/savings_goals/presentation/savings_goal_dialogs.dart
lib/features/savings_goals/presentation/savings_goal_form.dart
lib/features/savings_goals/presentation/savings_goal_load_error.dart
lib/features/savings_goals/presentation/savings_goal_progress.dart
lib/features/savings_goals/presentation/savings_goals_page.dart
lib/features/transactions/presentation/transaction_detail_page.dart
lib/features/transactions/presentation/transaction_dialogs.dart
lib/features/transactions/presentation/transaction_filter_bar.dart
lib/features/transactions/presentation/transaction_form.dart
lib/features/transactions/presentation/transaction_load_error.dart
lib/features/transactions/presentation/transactions_page.dart
pubspec.yaml
web/manifest.json
test/widget/budgets_test.dart
test/widget/recurring_test.dart
test/widget/reports_test.dart
test/widget/ui_readiness_test.dart
README.md
```

`pubspec.yaml` chỉ đăng ký font UI từ asset có sẵn; không nâng cấp dependency.
Web manifest đổi background/theme color. Những thay đổi khác đã có từ các bước
trước không thuộc bản cập nhật UI này.

## Kiểm tra

- `flutter analyze`: không có vấn đề.
- `flutter test`: 585/585 pass, gồm unit, widget và integration bằng fake.
- Hai test mới kiểm tra card có dữ liệu ở 320×740 và 1280×900, text scale 1.6,
  tên danh mục/mục tiêu dài và số tiền 1 tỷ VND. Kiểm tra trạng thái ngân sách
  exhausted/100% và tiến độ tiết kiệm 50% vẫn giữ đúng giá trị.
- Các test UI có sẵn tiếp tục kiểm tra 320px/1280px với text scale 1.8, DatePicker,
  accessibility/tap target, storage error/retry, account switch và happy path
  16 bước (bao gồm recurring và CSV/PDF).
- Widget test chỉ điều chỉnh cuộn/chờ animation/snackbar cho bố cục mới; giữ
  nguyên assertion về dữ liệu, validation, thành công/thất bại và ownership.
- Kiểm tra trực quan bằng Flutter web + Auth/Firestore emulator cục bộ, với
  development seed sẵn có; không ghi dữ liệu lên Firebase production.

Ảnh thực tế lưu trong `docs/assets/`; dải cảnh báo emulator ở đáy ảnh chỉ có
trong phiên debug cục bộ, không nằm trong giao diện production.

- [Dashboard desktop](assets/ui-dashboard-desktop.jpg)
- [Chart và so sánh tháng desktop](assets/ui-dashboard-detail-desktop.jpg)
- [Dashboard mobile](assets/ui-dashboard-mobile.jpg)
- [Giao dịch mobile](assets/ui-transactions-mobile.jpg)
- [Ngân sách mobile](assets/ui-budgets-mobile.jpg)
- [Tiết kiệm mobile](assets/ui-savings-mobile.jpg)
- [Cài đặt mobile](assets/ui-settings-mobile.jpg)

Preview đã kiểm tra cả năm màn hình chính ở 390×844 và Dashboard ở 1280×900,
bao gồm đăng nhập/khôi phục phiên sau reload/đăng xuất. Tài khoản và dữ liệu trong
ảnh là development fixture của emulator.
