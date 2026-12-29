import 'package:arise/domain/burn.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/ui/screens/progress_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _dur(int s) => s >= 60 ? '${s ~/ 60} min ${s % 60} s' : '$s s';

/// One line per set: name, value, time of day, duration, rest taken.
String setLine(ExerciseSet s, ExerciseLibrary? lib) {
  final name = lib == null ? (s.name ?? s.exerciseId) : exerciseName(s, lib);
  final value = s.loggedReps != null
      ? '${s.loggedReps} reps'
      : s.loggedSeconds != null
      ? '${s.loggedSeconds} sec'
      : 'not done';
  final parts = [
    name,
    value,
    if (s.finishedAt != null) _hm(s.finishedAt!),
    if (s.durationSeconds != null) _dur(s.durationSeconds!),
    if (s.restTakenSeconds != null) 'rest ${_dur(s.restTakenSeconds!)}',
  ];
  return parts.join(' · ');
}

class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({super.key, required this.date, this.record});

  final LocalDate date;

  /// The day's record when it is older than the days in memory.
  final DayRecord? record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    final lib = ref.watch(libraryProvider).value;
    final health = ref.watch(healthRangeProvider((date, date))).value;
    final rec = v?.days[date] ?? record;
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium?.copyWith(color: AriseColors.textSecondary);

    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: AriseSpace.lg),
      child: SystemPanel(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );

    final children = <Widget>[];
    if (rec == null) {
      children.add(
        section(SystemCopy.dayDetailTitle, [
          Text(SystemCopy.dayNoRecord, style: muted),
        ]),
      );
    } else {
      final cell = cellFor(rec);
      final quests = [
        ('', rec.quest),
        ('Penalty', rec.penaltyQuest),
        ('Awakening', rec.awakeningQuest),
        ('Extra', rec.extraQuest),
      ];
      children.add(
        section(SystemCopy.dayDetailTitle, [
          Text(cell.label, style: t.titleMedium),
          if (rec.startedAt != null || rec.finishedAt != null)
            Text(
              [
                if (rec.startedAt != null) 'Started ${_hm(rec.startedAt!)}',
                if (rec.finishedAt != null) 'Finished ${_hm(rec.finishedAt!)}',
              ].join(' · '),
              style: t.bodyLarge,
            ),
          if (health?[date] != null && health![date]!.steps > 0)
            Text(
              '${SystemCopy.daySteps}: ${health[date]!.steps}',
              style: t.bodyLarge,
            ),
        ]),
      );
      final sets = [
        for (final (label, q) in quests)
          if (q != null)
            for (final s in q.sets)
              if (s.done) (label, s),
      ];
      children.add(
        section(SystemCopy.daySets, [
          if (sets.isEmpty)
            Text(SystemCopy.dayNoSets, style: muted)
          else
            Text(
              SystemCopy.burned(
                [
                  for (final (_, q) in quests)
                    loggedKcal(
                      q,
                      weightKg: latestWeightKg(v!.player.bodyChecks),
                    ),
                ].fold(0, (a, b) => a + b),
              ),
              style: t.titleMedium,
            ),
          for (final (label, s) in sets)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AriseSpace.xs),
              child: Text(
                label.isEmpty ? setLine(s, lib) : '$label: ${setLine(s, lib)}',
                style: t.bodyMedium,
              ),
            ),
        ]),
      );
      if (rec.meals.isNotEmpty) {
        children.add(
          section(SystemCopy.fuelTitle, [
            Text(
              SystemCopy.fuelTotal(eatenKcal(rec.meals), null),
              style: t.titleMedium,
            ),
            for (final m in rec.meals)
              Text(
                '${_hm(m.at)} · ${m.text} · '
                '${m.counted ? '${m.estimate!.kcal} kcal' : 'not counted'}',
                style: muted,
              ),
          ]),
        );
      }
      final d = rec.diet;
      String yn(bool b) => b ? SystemCopy.dayAnswerYes : SystemCopy.dayAnswerNo;
      children.add(
        section(SystemCopy.dayDiet, [
          if (d == null)
            Text(SystemCopy.dayNoDiet, style: muted)
          else ...[
            Text('${SystemCopy.dietProtein}: ${yn(d.protein)}'),
            Text('${SystemCopy.dietNoSugar}: ${yn(d.noSugar)}'),
            Text('Ate within window: ${yn(d.window)}'),
          ],
        ]),
      );
      children.add(
        section(SystemCopy.dayWater, [
          if (rec.water.isEmpty)
            Text(SystemCopy.dayNoWater, style: muted)
          else ...[
            Text(
              'Water total: ${(waterTotalMl(rec.water) / 1000).toStringAsFixed(2)} L',
              style: t.titleMedium,
            ),
            for (final e in rec.water)
              Text('${_hm(e.at)} · ${e.container} · ${e.ml} ml', style: muted),
          ],
        ]),
      );
      final a = rec.appeal;
      if (a != null) {
        children.add(
          section(SystemCopy.dayAppeal, [
            Text('${SystemCopy.dayYouSaid}: ${a.text}'),
            const SizedBox(height: AriseSpace.xs),
            Text('${SystemCopy.daySystemSaid}: ${a.reply}'),
            if (a.followUp != null) ...[
              const SizedBox(height: AriseSpace.sm),
              Text('${SystemCopy.dayYouSaid}: ${a.followUp}'),
            ],
            if (a.followUpReply != null) ...[
              const SizedBox(height: AriseSpace.xs),
              Text('${SystemCopy.daySystemSaid}: ${a.followUpReply}'),
            ],
          ]),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(date.toKey())),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.lg),
          children: children,
        ),
      ),
    );
  }
}
