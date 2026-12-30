import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Says that older days are being read, or could not be. Reads them.
class OlderNote extends ConsumerWidget {
  const OlderNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedDaysProvider);
    if (!saved.isLoading && saved.value?.complete == true) {
      return const SizedBox.shrink();
    }
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    if (saved.isLoading) return Text(SystemCopy.olderLoading, style: style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(SystemCopy.olderFailed, style: style),
        TextButton(
          onPressed: () => ref.invalidate(savedDaysProvider),
          child: const Text(SystemCopy.chatRetry),
        ),
      ],
    );
  }
}
