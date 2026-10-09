import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/form_validation.dart';
import '../domain/auth_use_cases.dart';
import 'auth_controller.dart';

enum AuthFormMode { signIn, register, resetPassword }

class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key, required this.mode});
  final AuthFormMode mode;

  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  bool _resetSent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _title => switch (widget.mode) {
    AuthFormMode.signIn => 'Đăng nhập',
    AuthFormMode.register => 'Đăng ký',
    AuthFormMode.resetPassword => 'Quên mật khẩu',
  };

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _resetSent = false);
    final controller = ref.read(authControllerProvider.notifier);
    final DomainResult<void> result;
    switch (widget.mode) {
      case AuthFormMode.signIn:
        result = await controller.signIn(_email.text, _password.text);
      case AuthFormMode.register:
        result = await controller.register(_email.text, _password.text);
      case AuthFormMode.resetPassword:
        result = await controller.resetPassword(_email.text);
    }
    if (!mounted) return;
    if (widget.mode == AuthFormMode.resetPassword && result is Success<void>) {
      setState(() => _resetSent = true);
    }
  }

  void _go(String path) {
    ref.read(authControllerProvider.notifier).clearError();
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final operation = ref.watch(authControllerProvider);
    final reset = widget.mode == AuthFormMode.resetPassword;
    return Scaffold(
      body: SafeArea(
        child: FormPanel(
          child: AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AppIconTile(
                      Icons.account_balance_wallet_outlined,
                      size: 64,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Personal Expense Manager',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _title,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: const Key('auth-email'),
                    controller: _email,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: reset
                        ? TextInputAction.done
                        : TextInputAction.next,
                    enabled: !operation.isRunning,
                    validator: (value) =>
                        validationMessage(validateEmailInput(value ?? '')),
                    onFieldSubmitted: reset ? (_) => _submit() : null,
                  ),
                  if (!reset) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('auth-password'),
                      controller: _password,
                      enabled: !operation.isRunning,
                      obscureText: _hidePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: [
                        widget.mode == AuthFormMode.register
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _hidePassword
                              ? 'Hiện mật khẩu'
                              : 'Ẩn mật khẩu',
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) =>
                          validationMessage(validatePasswordInput(value ?? '')),
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ],
                  if (operation.error != null) ErrorNotice(operation.error!),
                  if (_resetSent)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Nếu email đã được đăng ký, bạn sẽ nhận được liên kết đặt lại mật khẩu. Vui lòng kiểm tra hộp thư.',
                      ),
                    ),
                  const SizedBox(height: 20),
                  AppPrimaryButton(
                    buttonKey: const Key('auth-submit'),
                    onPressed: operation.isRunning ? null : _submit,
                    label: operation.isRunning
                        ? 'Đang xử lý…'
                        : reset
                        ? 'Gửi liên kết'
                        : _title,
                    isLoading: operation.isRunning,
                  ),
                  if (widget.mode == AuthFormMode.signIn) ...[
                    TextButton(
                      onPressed: operation.isRunning
                          ? null
                          : () => _go('/forgot-password'),
                      child: const Text('Quên mật khẩu?'),
                    ),
                    TextButton(
                      onPressed: operation.isRunning
                          ? null
                          : () => _go('/register'),
                      child: const Text('Tạo tài khoản'),
                    ),
                  ] else
                    TextButton(
                      onPressed: operation.isRunning
                          ? null
                          : () => _go('/login'),
                      child: const Text('Về đăng nhập'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
