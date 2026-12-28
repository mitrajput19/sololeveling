import 'package:arise/domain/burn.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Optional extra work after going over the calorie target: a tick list.
class ExtraQuestCard extends ConsumerWidget {
  const ExtraQuestCard({super.key, required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider).value;
    if (lib == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);
    final ctl = ref.read(gameControllerProvider.notifier);
    final weight = latestWeightKg(view.player.bodyChecks);
    final rewarded = view.today.extraRewarded;
    final byId = <String, List<ExerciseSet>>{};
    for (final s in view.today.extraQuest!.sets) {
      (byId[s.exerciseId] ??= []).add(s);
    }

    String target(List<ExerciseSet> sets) {
      final s = sets.first;
      final secs = s.targetSeconds ?? 0;
      final each = s.targetReps != null
          ? '${s.targetReps} ${SystemCopy.reps}'
          : secs >= 60 && secs % 60 == 0
          ? '${secs ~/ 60} min'
          : '$secs ${SystemCopy.seconds}';
      return sets.length == 1 ? each : '${sets.length} x $each';
    }

    return SystemPanel(
      title: SystemCopy.extraTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            rewarded ? SystemCopy.extraDone : SystemCopy.extraBody,
            style: t.bodyMedium,
          ),
          const SizedBox(height: AriseSpace.sm),
          for (final MapEntry(key: id, value: sets) in byId.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(lib.describe(sets.first).name, style: t.bodyLarge),
              subtitle: Text(
                '${target(sets)}, ${SystemCopy.kcal(sets.fold(0.0, (a, s) => a + setKcal(s, weightKg: weight)).round())}',
                style: muted,
              ),
              value: sets.every((s) => s.done),
              onChanged: rewarded
                  ? null
                  : (x) => runAction(
                      context,
                      () => ctl.setExtraDone(id, x ?? false),
                    ),
            ),
          if (!rewarded)
            TextButton(
              onPressed: () => runAction(context, ctl.declineExtra),
              child: const Text(SystemCopy.extraSkip),
            ),
        ],
      ),
    );
  }
}
