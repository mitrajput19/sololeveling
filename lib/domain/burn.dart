import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/services/health_service.dart' show HealthDay;

// Everything here is the extra burn above rest (net METs), so it can be added
// to the everyday burn without counting rest twice.

const _defaultWeightKg = 70.0;
const _secondsPerRep = 3;
const _strengthMet = 5.0, _cardioMet = 7.0, _restMet = 2.5;
const _walkMet = 3.3, _easyMet = 1.5;

/// From here a timed set is steady work, with no rest counted after it.
const _steadySeconds = 300;

/// Net kcal per step per kg: about 260 for 10,000 steps at 70 kg.
const _stepKcalPerKg = 0.00037;

String _label(ExerciseSet s) => '${s.exerciseId} ${s.name ?? ''}'.toLowerCase();
bool _isWalk(ExerciseSet s) => RegExp(r'\bwalk\b|_walk\b').hasMatch(_label(s));
bool _isEasy(ExerciseSet s) =>
    RegExp('mobility|stretch|yoga').hasMatch(_label(s));

/// Our own estimate, from time, kind of work and weight.
double _estimate(ExerciseSet s, double kg, {required bool atTarget}) {
  final timed = s.targetReps == null && s.targetSeconds != null;
  final int work;
  if (timed) {
    work = atTarget ? s.targetSeconds! : s.loggedSeconds ?? s.targetSeconds!;
  } else {
    final reps = atTarget ? s.targetReps : s.loggedReps ?? s.targetReps;
    // An open-ended set without a target: assume ten reps.
    work = (reps ?? 10) * _secondsPerRep;
  }
  final met = _isWalk(s)
      ? _walkMet
      : _isEasy(s)
      ? _easyMet
      : timed
      ? _cardioMet
      : _strengthMet;
  final rest = work >= _steadySeconds || _isEasy(s)
      ? 0
      : s.restSeconds ?? (timed ? 30 : 60);
  return kg * (work * met + rest * _restMet) / 3600;
}

/// Calories one set burns: as logged when done, else at its target. The AI's
/// number is used within half to double of our estimate.
double setKcal(ExerciseSet s, {double? weightKg}) {
  final kg = weightKg ?? _defaultWeightKg;
  if (s.done && (s.loggedReps ?? s.loggedSeconds ?? 0) <= 0) return 0;
  final actual = _estimate(s, kg, atTarget: false);
  final ai = s.kcal;
  if (ai == null) return actual;
  final target = _estimate(s, kg, atTarget: true);
  return ai.clamp(target / 2, target * 2) * (actual / target);
}

/// Calories of the sets actually logged.
int loggedKcal(QuestPlan? q, {double? weightKg, bool withoutWalks = false}) {
  var sum = 0.0;
  for (final s in q?.sets ?? const <ExerciseSet>[]) {
    if (!s.done || (withoutWalks && _isWalk(s))) continue;
    sum += setKcal(s, weightKg: weightKg);
  }
  return sum.round();
}

/// One exercise of a quest with all its sets.
class ExerciseBurn {
  const ExerciseBurn(this.name, this.sets, this.kcal);
  final String name;
  final int sets, kcal;
}

/// The quest's exercises in order of first appearance.
List<ExerciseBurn> exerciseBurns(
  QuestPlan q,
  String Function(ExerciseSet) nameOf, {
  double? weightKg,
}) {
  final sets = <String, int>{};
  final kcal = <String, double>{};
  for (final s in q.sets) {
    final n = nameOf(s);
    sets[n] = (sets[n] ?? 0) + 1;
    kcal[n] = (kcal[n] ?? 0) + setKcal(s, weightKg: weightKg);
  }
  return [
    for (final n in sets.keys) ExerciseBurn(n, sets[n]!, kcal[n]!.round()),
  ];
}

/// Calories the steps alone burn above rest.
int stepKcal(int steps, double weightKg) =>
    (steps * _stepKcalPerKg * weightKg).round();

/// A whole day's burn: everyday living, logged work and steps.
class DayBurn {
  const DayBurn({
    required this.total,
    required this.workout,
    required this.steps,
  });
  final int total, workout, steps;
}

/// Null without a profile or weight.
DayBurn? dayBurn(
  DayRecord day, {
  BodyProfile? profile,
  double? weightKg,
  HealthDay? health,
}) {
  if (profile == null || weightKg == null) return null;
  final resting = restingKcal(profile, weightKg);
  final stepCount = health?.steps ?? 0;
  final steps = stepKcal(stepCount, weightKg);
  var workout = 0;
  for (final q in [
    day.quest,
    day.penaltyQuest,
    day.awakeningQuest,
    day.extraQuest,
  ]) {
    // Steps already hold the walking.
    workout += loggedKcal(q, weightKg: weightKg, withoutWalks: stepCount > 0);
  }
  final own = (resting * 1.2).round() + workout + steps;
  // Health's active calories may include the workout: take the larger view,
  // never the sum.
  final watch = (resting + (health?.activeKcal ?? 0)).round();
  return DayBurn(
    total: own > watch ? own : watch,
    workout: workout,
    steps: steps,
  );
}
