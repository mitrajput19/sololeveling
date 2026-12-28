import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';

/// Over the target by this much before extra work is offered.
const extraFromKcal = 100;
const maxExtraMinutes = 30;
const _extraWalkSeconds = 20 * 60;

/// Calories over [target]; 0 when under it or without a target.
int kcalOver(List<Meal> meals, int? target) {
  if (target == null) return 0;
  final over = eatenKcal(meals) - target;
  return over > 0 ? over : 0;
}

/// One offer a day, never on a rest day, in the Penalty Zone or at night
/// (22:00 until the morning).
bool extraOfferable(
  DayRecord day, {
  required DateTime now,
  required bool inPenalty,
}) =>
    day.extraQuest == null &&
    day.outcome != DayOutcome.excused &&
    !inPenalty &&
    now.hour < 22 &&
    now.hour >= 5;

/// The AI's extra quest, or null when missing, too long or unusable.
QuestPlan? parseExtraQuest(Object? raw) {
  final q = parseAiQuest(
    raw,
    kind: QuestKind.normal,
    focus: Focus.recovery,
    minExercises: 1,
    minSets: 1,
  );
  return q == null || q.estimatedMinutes > maxExtraMinutes ? null : q;
}

/// The fallback offer: a 20 minute brisk walk.
QuestPlan extraWalk() => const QuestPlan(
  kind: QuestKind.normal,
  focus: Focus.recovery,
  sets: [
    ExerciseSet(exerciseId: 'brisk_walk', targetSeconds: _extraWalkSeconds),
  ],
  estimatedMinutes: _extraWalkSeconds ~/ 60,
);
