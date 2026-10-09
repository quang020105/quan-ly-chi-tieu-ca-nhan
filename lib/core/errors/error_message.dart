import 'domain_result.dart';

String errorMessage(DomainErrorCode code) {
  return switch (code) {
    DomainErrorCode.categoryNameRequired => 'Vui lòng nhập tên danh mục.',
    DomainErrorCode.reportOpenFailure =>
      'Không thể mở file. Vui lòng thử lại hoặc dùng chức năng chia sẻ.',
    DomainErrorCode.reportDateRangeRequired =>
      'Vui lòng nhập ngày bắt đầu và ngày kết thúc báo cáo.',
    DomainErrorCode.invalidReportFormat => 'Chọn định dạng CSV hoặc PDF.',
    DomainErrorCode.reportGenerationFailure =>
      'Không thể tạo nội dung báo cáo. Vui lòng thử lại.',
    DomainErrorCode.reportCreateFailure =>
      'Không thể lưu file báo cáo. Vui lòng thử lại.',
    DomainErrorCode.reportShareFailure =>
      'Không thể chia sẻ file. Vui lòng thử lại hoặc mở file.',
    DomainErrorCode.invalidBudgetPeriod => 'Tháng/năm ngân sách không hợp lệ.',
    DomainErrorCode.invalidDashboardPeriod =>
      'Tháng/năm thống kê không hợp lệ.',
    DomainErrorCode.budgetScopeRequired => 'Vui lòng chọn phạm vi ngân sách.',
    DomainErrorCode.invalidBudgetScope => 'Phạm vi ngân sách không hợp lệ.',
    DomainErrorCode.budgetLimitRequired => 'Vui lòng nhập hạn mức ngân sách.',
    DomainErrorCode.budgetLimitNotInteger => 'Hạn mức phải là số nguyên VND.',
    DomainErrorCode.budgetCategoryRequired => 'Vui lòng chọn danh mục Chi.',
    DomainErrorCode.budgetCategoryNotFound =>
      'Danh mục ngân sách không tồn tại. Vui lòng chọn lại.',
    DomainErrorCode.budgetCategoryMustBeExpense =>
      'Ngân sách danh mục chỉ sử dụng danh mục Chi.',
    DomainErrorCode.invalidRecurringFrequency =>
      'Chọn tần suất Ngày, Tuần hoặc Tháng.',
    DomainErrorCode.recurringScheduleChanged =>
      'Lịch đã thay đổi. Vui lòng làm mới và thử lại.',
    DomainErrorCode.transactionTypeRequired => 'Vui lòng chọn Thu hoặc Chi.',
    DomainErrorCode.invalidTransactionType =>
      'Loại giao dịch chỉ nhận Thu hoặc Chi.',
    DomainErrorCode.transactionAmountRequired =>
      'Vui lòng nhập số tiền giao dịch.',
    DomainErrorCode.transactionAmountNotInteger =>
      'Số tiền giao dịch phải là số nguyên VND.',
    DomainErrorCode.transactionDateRequired => 'Vui lòng nhập ngày giao dịch.',
    DomainErrorCode.transactionDateInFuture =>
      'Ngày giao dịch không được sau hôm nay theo giờ Việt Nam.',
    DomainErrorCode.transactionNoteTooLong => 'Ghi chú tối đa 255 ký tự.',
    DomainErrorCode.transactionCategoryRequired => 'Vui lòng chọn danh mục.',
    DomainErrorCode.transactionCategoryNotFound =>
      'Danh mục không tồn tại. Vui lòng chọn lại.',
    DomainErrorCode.transactionCategoryTypeMismatch =>
      'Loại danh mục phải khớp với loại giao dịch.',
    DomainErrorCode.invalidRequestId =>
      'Không thể xác định lần lưu. Vui lòng mở lại form.',
    DomainErrorCode.idempotencyConflict =>
      'Lần lưu trước đã ghi nhận nội dung khác. Vui lòng kiểm tra danh sách giao dịch.',
    DomainErrorCode.goalNameRequired => 'Vui lòng nhập tên mục tiêu.',
    DomainErrorCode.amountRequired => 'Vui lòng nhập số tiền đích.',
    DomainErrorCode.amountNotInteger => 'Số tiền đích phải là số nguyên VND.',
    DomainErrorCode.contributionAmountRequired =>
      'Vui lòng nhập số tiền đóng góp.',
    DomainErrorCode.contributionAmountNotInteger =>
      'Số tiền đóng góp phải là số nguyên VND.',
    DomainErrorCode.invalidCategoryType => 'Chọn loại Thu hoặc Chi.',
    DomainErrorCode.emailRequired => 'Vui lòng nhập email.',
    DomainErrorCode.passwordRequired => 'Vui lòng nhập mật khẩu.',
    DomainErrorCode.invalidEmail => 'Email không hợp lệ.',
    DomainErrorCode.weakPassword =>
      'Mật khẩu chưa đáp ứng yêu cầu của Firebase.',
    DomainErrorCode.emailAlreadyInUse => 'Email này đã được đăng ký.',
    DomainErrorCode.invalidCredentials => 'Email hoặc mật khẩu không đúng.',
    DomainErrorCode.userDisabled => 'Tài khoản đã bị vô hiệu hóa.',
    DomainErrorCode.tooManyRequests =>
      'Có quá nhiều yêu cầu. Vui lòng thử lại sau.',
    DomainErrorCode.operationNotAllowed =>
      'Phương thức đăng nhập chưa được bật.',
    DomainErrorCode.operationInProgress => 'Đang xử lý. Vui lòng chờ.',
    DomainErrorCode.unauthenticated => 'Vui lòng đăng nhập lại.',
    DomainErrorCode.permissionDenied =>
      'Bạn không có quyền truy cập dữ liệu này.',
    DomainErrorCode.notFound => 'Dữ liệu không còn tồn tại.',
    DomainErrorCode.invalidData => 'Dữ liệu không hợp lệ.',
    DomainErrorCode.networkFailure => 'Không thể kết nối. Vui lòng thử lại.',
    DomainErrorCode.amountBelowMinimum => 'Số tiền phải từ 1 VND.',
    DomainErrorCode.amountAboveMaximum =>
      'Số tiền tối đa là 1.000.000.000 VND.',
    DomainErrorCode.invalidDate => 'Ngày không hợp lệ.',
    DomainErrorCode.reversedDateRange =>
      'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.',
    DomainErrorCode.unknown => 'Thao tác chưa thành công. Vui lòng thử lại.',
  };
}
