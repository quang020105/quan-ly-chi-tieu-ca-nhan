import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../../../core/presentation/date_input_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../app/widgets.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../../transactions/presentation/transaction_formatting.dart';
import '../domain/report_models.dart';
import '../domain/export_report_use_case.dart';
import 'report_controller.dart';
import 'report_preview_page.dart';

class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).asData?.value?.id;
    return _ReportForm(key: ValueKey(uid));
  }
}

class _ReportForm extends ConsumerStatefulWidget {
  const _ReportForm({super.key});
  @override
  ConsumerState<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends ConsumerState<_ReportForm> {
  late final today = ref.read(transactionClockProvider).today();
  late final from = TextEditingController(
    text: '${today.year}-${today.month.toString().padLeft(2, '0')}-01',
  );
  late final to = TextEditingController(text: transactionDateInput(today));
  String? type, category;
  String format = 'csv';
  void changed() => ref.read(reportControllerProvider.notifier).clear();
  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reportControllerProvider);
    final categories = ref.watch(categoriesProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const AppSectionHeader(
              title: 'Xuất báo cáo Thu Chi',
              subtitle: 'Chọn kỳ, loại giao dịch và định dạng file.',
              pageTitle: true,
            ),
            const SizedBox(height: 24),
            DateInputField(
              fieldKey: const Key('report-from'),
              controller: from,
              enabled: !state.isRunning,
              label: 'Từ ngày',
              initialDate: today,
              onChanged: (_) => changed(),
            ),
            const SizedBox(height: 16),
            DateInputField(
              fieldKey: const Key('report-to'),
              controller: to,
              enabled: !state.isRunning,
              label: 'Đến ngày',
              initialDate: today,
              onChanged: (_) => changed(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('report-type'),
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Loại giao dịch'),
              items: const [
                DropdownMenuItem(value: null, child: Text('Tất cả loại')),
                DropdownMenuItem(value: 'income', child: Text('Thu')),
                DropdownMenuItem(value: 'expense', child: Text('Chi')),
              ],
              onChanged: state.isRunning
                  ? null
                  : (value) {
                      setState(() => type = value);
                      changed();
                    },
            ),
            const SizedBox(height: 16),
            categories.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => _categoryError(DomainErrorCode.unknown),
              data: (result) {
                if (result is Failure<List<Category>>) {
                  return _categoryError(result.code);
                }
                final items = (result as Success<List<Category>>).value;
                final selected = items.any((item) => item.id == category)
                    ? category
                    : null;
                return DropdownButtonFormField<String>(
                  key: ValueKey('report-category-$selected'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Danh mục'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Tất cả danh mục'),
                    ),
                    for (final item in items)
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                  ],
                  onChanged: state.isRunning
                      ? null
                      : (value) {
                          setState(() => category = value);
                          changed();
                        },
                );
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('report-format'),
              initialValue: format,
              decoration: const InputDecoration(labelText: 'Định dạng'),
              items: const [
                DropdownMenuItem(value: 'csv', child: Text('CSV')),
                DropdownMenuItem(value: 'pdf', child: Text('PDF')),
              ],
              onChanged: state.isRunning
                  ? null
                  : (value) {
                      setState(() => format = value!);
                      changed();
                    },
            ),
            const SizedBox(height: 24),
            AppPrimaryButton(
              buttonKey: const Key('report-export'),
              onPressed: state.isRunning
                  ? null
                  : () => ref
                        .read(reportControllerProvider.notifier)
                        .export(
                          ReportInput(
                            fromDate: from.text,
                            toDate: to.text,
                            transactionType: type,
                            categoryId: category,
                            format: format,
                          ),
                        ),
              icon: Icons.file_download_outlined,
              label: state.isRunning ? 'Đang xử lý...' : 'Xuất báo cáo',
              isLoading: state.isRunning,
            ),
            if (state.isRunning)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (state.error != null) ErrorNotice(state.error!),
            if (state.artifact != null) ...[
              const SizedBox(height: 24),
              Text('Đã tạo file: ${state.artifact!.name}'),
              if (state.artifact!.path != null)
                SelectableText('Vị trí: ${state.artifact!.path}'),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('report-open'),
                    onPressed: state.isRunning
                        ? null
                        : () {
                            final artifact = state.artifact!;
                            if (validateReportArtifactOwner(
                                  artifact,
                                  ref.read(authRepositoryProvider),
                                )
                                is Failure<void>) {
                              return;
                            }
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ReportPreviewPage(artifact: artifact),
                              ),
                            );
                          },
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Mở file'),
                  ),
                  Builder(
                    builder: (buttonContext) => OutlinedButton.icon(
                      key: const Key('report-share'),
                      onPressed: state.isRunning
                          ? null
                          : () async {
                              final box =
                                  buttonContext.findRenderObject() as RenderBox;
                              final rect =
                                  box.localToGlobal(Offset.zero) & box.size;
                              final result = await ref
                                  .read(reportControllerProvider.notifier)
                                  .share(
                                    ReportShareOrigin(
                                      rect.left,
                                      rect.top,
                                      rect.width,
                                      rect.height,
                                    ),
                                  );
                              if (!buttonContext.mounted) return;
                              if (result is Success<ReportShareOutcome>) {
                                if (result.value ==
                                    ReportShareOutcome.dismissed) {
                                  return;
                                }
                                final message =
                                    result.value ==
                                        ReportShareOutcome.downloadStarted
                                    ? 'Đã yêu cầu tải file xuống.'
                                    : 'Đã chia sẻ file.';
                                ScaffoldMessenger.of(
                                  buttonContext,
                                ).showSnackBar(
                                  appSnackBar(
                                    message,
                                    tone: AppNoticeTone.info,
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Chia sẻ / tải file'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _categoryError(DomainErrorCode code) => Column(
    children: [
      ErrorNotice(code),
      TextButton(
        onPressed: () => ref.invalidate(categoriesProvider),
        child: const Text('Tải lại danh mục'),
      ),
    ],
  );
}
