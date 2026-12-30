import 'package:arise/domain/chat.dart';
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/older_days.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/quest_start.dart';
import 'package:arise/ui/screens/training/muscle_panel.dart';
import 'package:arise/ui/screens/training/progress_panel.dart';
import 'package:arise/ui/screens/training/sessions_panel.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _gap = SizedBox(height: AriseSpace.lg);

/// Today's quest, what is behind, and what was done before.
class TrainingScreen extends ConsumerWidget {
  const TrainingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    final lib = ref.watch(libraryProvider).value;
    if (v == null || lib == null) {
      return const FeaturePage(
        title: SystemCopy.trainingPage,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final week = muscleWeek(allDays(v), v.today.date, v.player.rank, lib);
    return FeaturePage(
      title: SystemCopy.trainingPage,
      ask: ChatPage.training,
      // Not a lazy list: that would close what was opened when scrolled away.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AriseSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              SystemCopy.muscleLine(week),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            _gap,
            _Today(view: v),
            _gap,
            MusclePanel(week: week),
            _gap,
            ProgressPanel(records: v.player.records),
            _gap,
            _Calories(view: v),
            _gap,
            SessionsPanel(view: v),
          ],
        ),
      ),
    );
  }
}

class _Today extends ConsumerWidget {
  const _Today({required this.view});
  final GameView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final quest = view.today.quest;
    final s = questStart(view, asking: ref.watch(questGuardProvider));
    // The verdict stands in for "cleared", not for a penalty still owed.
    final cleared =
        isClearedOutcome(view.today.outcome) &&
        s.reason == SystemCopy.questCleared.body;
    return SystemPanel(
      title: SystemCopy.stepsToday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (quest != null) ...[
            Text(SystemCopy.questName(quest), style: t.headlineSmall),
            Text(
              SystemCopy.questSummary(
                quest.sets.length,
                quest.estimatedMinutes,
              ),
              style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
            ),
            const SizedBox(height: AriseSpace.md),
          ],
          if (s.action == QuestAction.none)
            Text(
              cleared ? view.today.directive?.verdict ?? s.reason! : s.reason!,
              style: t.bodyLarge,
            )
          else
            FilledButton(
              onPressed: () => runQuest(context, ref, s),
              child: Text(s.label),
            ),
        ],
      ),
    );
  }
}

class _Calories extends StatefulWidget {
  const _Calories({required this.view});
  final GameView view;

  @override
  State<_Calories> createState() => _CaloriesState();
}

class _CaloriesState extends State<_Calories> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = widget.view;
    final days = trainingKcal(allDays(v), v.player, v.today.date, _days);
    final known = [for (final d in days) ?d.kcal];
    final summary = known.isEmpty
        ? SystemCopy.trainingNoKcal
        : SystemCopy.trainingKcalAverage(
            known.reduce((a, b) => a + b) ~/ known.length,
            known.length,
          );
    return SystemPanel(
      title: SystemCopy.stepsCalories,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RangePicker(days: _days, onChanged: (d) => setState(() => _days = d)),
          _gap,
          DayBars(
            unit: 'kcal',
            noValue: SystemCopy.trainingNone,
            semanticsLabel: summary,
            days: [for (final d in days) DayBar(d.date, d.kcal)],
          ),
          _gap,
          Text(summary, style: t.bodyLarge),
          Text(
            SystemCopy.trainingKcalNote,
            style: t.bodyMedium?.copyWith(color: AriseColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
