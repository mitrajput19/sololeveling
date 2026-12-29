import 'package:arise/core/local_date.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/muscles.dart' show questsOf, worked;
import 'package:arise/domain/records.dart';
import 'package:arise/domain/wellness.dart';

/// One day's training, all its quests together.
class TrainingSession {
  const TrainingSession({
    required this.date,
    required this.focus,
    required this.outcome,
    required this.sets,
    required this.kcal,
  });
  final LocalDate date;
  final Focus? focus;
  final DayOutcome? outcome;
  final int sets, kcal;
}

int _finished(DayRecord d) =>
    questsOf(d).expand((q) => q.sets).where(worked).length;

int _kcal(DayRecord d, PlayerState p) {
  final weight = weightOn(p.bodyChecks, d.date);
  return questsOf(d).fold(0, (sum, q) => sum + loggedKcal(q, weightKg: weight));
}

/// Days with at least one finished set, newest first.
List<TrainingSession> trainingSessions(
  Map<LocalDate, DayRecord> days,
  PlayerState p,
) => [
  for (final d
      in days.values.toList()..sort((a, b) => b.date.compareTo(a.date)))
    if (_finished(d) case final sets when sets > 0)
      TrainingSession(
        date: d.date,
        focus: d.quest?.focus,
        outcome: d.outcome,
        sets: sets,
        kcal: _kcal(d, p),
      ),
];

/// Every session of the exercise [key], oldest first. Counts what the records
/// count, so its best is the record: finished daily and penalty quests.
List<RecordSession> exerciseSeries(
  String key,
  Map<LocalDate, DayRecord> days,
  ExerciseLibrary lib,
) => [
  for (final d
      in days.values.toList()..sort((a, b) => a.date.compareTo(b.date)))
    if ([
          for (final q in [
            if (isClearedOutcome(d.outcome)) ?d.quest,
            if (d.penaltyCleared) ?d.penaltyQuest,
          ])
            for (final s in q.sets)
              if (worked(s) && exerciseKey(exerciseName(s, lib)) == key)
                (s.loggedReps ?? s.loggedSeconds)!,
        ]
        case final values when values.isNotEmpty)
      RecordSession(date: d.date, values: values),
];

/// Calories of the last [count] days, oldest first; null where nothing was
/// trained.
List<({LocalDate date, int? kcal})> trainingKcal(
  Map<LocalDate, DayRecord> days,
  PlayerState p,
  LocalDate today,
  int count,
) => [
  for (var i = count - 1; i >= 0; i--)
    (
      date: today.addDays(-i),
      kcal: switch (days[today.addDays(-i)]) {
        final d? when _finished(d) > 0 => _kcal(d, p),
        _ => null,
      },
    ),
];
