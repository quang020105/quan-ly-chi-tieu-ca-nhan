import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import 'profile_controller.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).asData?.value;
    if (user == null) return const Center(child: AppLoadingState());
    return ProfileForm(key: ValueKey(user.id), user: user);
  }
}

class ProfileForm extends ConsumerStatefulWidget {
  const ProfileForm({super.key, required this.user});
  final AppUser user;

  @override
  ConsumerState<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<ProfileForm> {
  late final _name = TextEditingController(text: widget.user.displayName ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final result = await ref
        .read(profileControllerProvider.notifier)
        .updateDisplayName(_name.text);
    if (mounted && result is Success<void>) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar('Đã cập nhật tên hiển thị.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final operation = ref.watch(profileControllerProvider);
    return FormPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppIconTile(Icons.person_outline_rounded, size: 60),
          const SizedBox(height: AppSpacing.lg),
          const AppSectionHeader(
            title: 'Hồ sơ',
            subtitle: 'Thông tin tài khoản của bạn.',
            pageTitle: true,
          ),
          const SizedBox(height: 24),
          Text('Email', style: AppTextStyles.secondary(context)),
          SelectableText(
            widget.user.email,
            key: const Key('profile-email'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('profile-name'),
            controller: _name,
            enabled: !operation.isRunning,
            decoration: const InputDecoration(labelText: 'Tên hiển thị'),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          if (operation.error != null) ErrorNotice(operation.error!),
          const SizedBox(height: 24),
          AppPrimaryButton(
            buttonKey: const Key('profile-save'),
            onPressed: operation.isRunning ? null : _save,
            label: operation.isRunning ? 'Đang lưu…' : 'Lưu hồ sơ',
            isLoading: operation.isRunning,
            icon: Icons.check_rounded,
          ),
        ],
      ),
    );
  }
}
