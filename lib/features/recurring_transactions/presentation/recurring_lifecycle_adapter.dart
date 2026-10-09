import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/auth/auth_session.dart';
import 'recurring_controller.dart';

/// Platform events only invoke the domain processor; no recurrence rules here.
class RecurringLifecycleAdapter extends ConsumerStatefulWidget {
  const RecurringLifecycleAdapter({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<RecurringLifecycleAdapter> createState() =>
      _RecurringLifecycleAdapterState();
}

class _RecurringLifecycleAdapterState
    extends ConsumerState<RecurringLifecycleAdapter>
    with WidgetsBindingObserver {
  late final ProviderSubscription<AsyncValue<AppUser?>> subscription;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    subscription = ref.listenManual(authStateProvider, (previous, next) {
      final uid = next.asData?.value?.id;
      if (uid == null) return;
      if (uid != previous?.asData?.value?.id) _run();
    }, fireImmediately: true);
  }

  void _run() => Future.microtask(() {
    if (mounted) {
      unawaited(ref.read(recurringProcessingControllerProvider.notifier).run());
    }
  });
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  @override
  void dispose() {
    subscription.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
