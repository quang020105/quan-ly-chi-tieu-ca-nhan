import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/providers.dart';
import '../../../core/presentation/app_ui.dart';

/// Navigation to existing features; this page introduces no business settings.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).asData?.value;
    final displayName = user?.displayName ?? '';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            const AppSectionHeader(
              title: 'Cài đặt',
              subtitle: 'Hồ sơ và các công cụ quản lý chi tiêu.',
              pageTitle: true,
            ),
            const SizedBox(height: AppSpacing.xxl),
            if (user != null)
              AppCard(
                emphasized: true,
                borderColor: AppColors.primaryContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppIconTile(Icons.person_outline_rounded, size: 60),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      displayName.isEmpty ? 'Tài khoản' : displayName,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      user.email,
                      style: AppTextStyles.secondary(context),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.section),
            const AppSectionHeader(title: 'Tài khoản'),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: ListTile(
                key: const Key('settings-profile'),
                leading: const AppIconTile(Icons.person_outline),
                title: const Text('Hồ sơ'),
                subtitle: const Text('Chỉnh tên hiển thị'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile'),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            const AppSectionHeader(title: 'Công cụ'),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Column(
                children: [
                  ListTile(
                    key: const Key('settings-categories'),
                    leading: const AppIconTile(Icons.category_outlined),
                    title: const Text('Danh mục Thu / Chi'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/categories'),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: Divider(),
                  ),
                  ListTile(
                    key: const Key('settings-reports'),
                    leading: const AppIconTile(Icons.file_download_outlined),
                    title: const Text('Reports · Báo cáo CSV / PDF'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/reports'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
