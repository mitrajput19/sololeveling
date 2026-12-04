import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/sound_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/level_up_overlay.dart';
import 'package:arise/ui/screens/rank_up_overlay.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool _presenting = false;

/// Shows a System line as a panel dialog.
Future<void> showSystemDialog(
  BuildContext context,
  SystemLine line, {
  Color? accent,
  Widget? extra,
  bool sound = true,
}) {
  if (sound) {
    ProviderScope.containerOf(context, listen: false)
        .read(soundServiceProvider)
        .play(accent == AriseColors.danger ? Sfx.penalty : Sfx.window);
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(AriseSpace.xl),
      child: SystemPanel(
        title: line.title,
        accent: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SystemMessage(line.body),
            if (extra != null) ...[
              const SizedBox(height: AriseSpace.lg),
              extra,
            ],
            const SizedBox(height: AriseSpace.xl),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(SystemCopy.acknowledge),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Consumes queued controller events and presents them one by one.
Future<void> presentEvents(BuildContext context, WidgetRef ref) async {
  if (_presenting) return;
  _presenting = true;
  try {
    final events = ref.read(gameControllerProvider.notifier).consumeEvents();
    for (final e in events) {
      if (!context.mounted) return;
      final parts = e.split(':');
      switch (parts.first) {
        case 'levelUp':
          await LevelUpOverlay.show(context, int.parse(parts[1]));
        case 'rankUp':
          await RankUpOverlay.show(context, Rank.values.byName(parts[1]));
        case 'penalty':
          await showSystemDialog(
            context,
            SystemCopy.penalty,
            accent: AriseColors.danger,
          );
        case 'return':
          await showSystemDialog(context, SystemCopy.playerReturned);
        case 'jobChange':
          await showSystemDialog(context, SystemCopy.jobChange);
        case 'rankHeld':
          final last = ref
              .read(gameControllerProvider)
              .value
              ?.player
              .memory
              .verdicts
              .lastOrNull;
          if (last != null) {
            await showSystemDialog(
              context,
              SystemLine(SystemCopy.rankHeldTitle, last.reason),
            );
          }
        case 'verdict':
          final v = ref
              .read(gameControllerProvider)
              .value
              ?.today
              .directive
              ?.verdict;
          if (v != null) {
            await showSystemDialog(
              context,
              SystemLine(SystemCopy.verdictTitle, v),
            );
          }
        case 'rankTrialAvailable':
          final rank = Rank.values.byName(parts[1]);
          await showSystemDialog(
            context,
            SystemCopy.rankTrial(rankLabel(rank)),
          );
      }
    }
  } finally {
    _presenting = false;
  }
}

String rankLabel(Rank r) => switch (r) {
  Rank.national => 'NATIONAL',
  Rank.monarch => 'MONARCH',
  _ => r.name.toUpperCase(),
};

/// Runs a controller action, surfacing failures as a snackbar.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    debugPrint('action failed: $e');
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(SystemCopy.errorMessage(e))));
    }
    return false;
  }
}
