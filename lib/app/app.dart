import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'router.dart';
import '../core/presentation/theme/app_theme.dart';
import '../features/recurring_transactions/presentation/recurring_lifecycle_adapter.dart';

class PersonalExpenseApp extends ConsumerWidget {
  const PersonalExpenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      RecurringLifecycleAdapter(
        child: MaterialApp.router(
          title: 'Personal Expense Manager',
          debugShowCheckedModeBanner: false,
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          routerConfig: ref.watch(routerProvider),
        ),
      );
}
