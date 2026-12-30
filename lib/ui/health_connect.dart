import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks for Apple Health access, reads it and says how it went.
Future<void> connectHealth(BuildContext context, WidgetRef ref) async {
  final ctl = ref.read(gameControllerProvider.notifier);
  final container = ProviderScope.containerOf(context, listen: false);
  final ok = await ref.read(healthSourceProvider).requestAccess();
  if (ok) await ctl.refreshHealth();
  container
    ..invalidate(healthAccessProvider)
    ..invalidate(healthRangeProvider)
    ..invalidate(healthWeightsProvider);
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(ok ? SystemCopy.healthConnected : SystemCopy.healthDenied),
    ),
  );
}
