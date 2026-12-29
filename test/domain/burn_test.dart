import 'package:arise/core/local_date.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/services/health_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('steps alone: about 260 kcal for 10,000 at 70 kg', () {
    expect(stepKcal(10000, 70), 259);
    expect(stepKcal(0, 70), 0);
  });

  const kg = 70.5;
  const squat = ExerciseSet(exerciseId: 'ai:squat', targetReps: 12);
  double k(ExerciseSet s, [double? w = kg]) => setKcal(s, weightKg: w);
  QuestPlan quest(List<ExerciseSet> sets) => QuestPlan(
    kind: QuestKind.normal,
    focus: Focus.legs,
    sets: sets,
    estimatedMinutes: 20,
  );

  test('believable estimates: a set, a 28 minute walk, stretching', () {
    expect(k(squat), inInclusiveRange(5, 9));
    const walk = ExerciseSet(exerciseId: 'brisk_walk', targetSeconds: 1680);
    expect(k(walk), inInclusiveRange(95, 125));
    const flow = ExerciseSet(exerciseId: 'mobility_flow', targetSeconds: 1680);
    expect(k(flow), lessThan(k(walk) / 2));
  });

  test('heavier burns more; unknown weight means 70 kg', () {
    expect(k(squat, 100), greaterThan(k(squat)));
    expect(k(squat, null), k(squat, 70));
  });

  test('logged work replaces the target; nothing done burns nothing', () {
    expect(k(squat.copyWith(loggedReps: 20)), greaterThan(k(squat)));
    expect(k(squat.copyWith(loggedReps: 0)), 0);
  });

  test('a timed rep count burns for its time, not its reps', () {
    const burpees = ExerciseSet(exerciseId: 'burpees', targetSeconds: 180);
    expect(k(burpees.copyWith(loggedReps: 30)), closeTo(k(burpees), 0.001));
  });

  test('AI number: used, scaled by reps, bounded', () {
    final base = k(squat);
    ExerciseSet ai(int v) =>
        ExerciseSet(exerciseId: 'ai:squat', targetReps: 12, kcal: v);
    expect(k(ai(8)), 8);
    // Half the reps, but the same rest: more than half the calories.
    expect(k(ai(8).copyWith(loggedReps: 6)), inInclusiveRange(4, 7));
    expect(k(ai(400)), closeTo(base * 2, 0.001));
    expect(k(ai(1)), closeTo(base / 2, 0.001));
    expect(ai(8).copyWith(targetReps: 5).kcal, isNull);
    expect(ai(8).copyWith(loggedReps: 5).kcal, 8);
    expect(ExerciseSet.fromJson(ai(8).toJson()), ai(8));
  });

  test('parseAiQuest keeps sane kcal and drops junk', () {
    Object? kcalOf(Object? v) => parseAiQuest(
      {
        'sets': [
          {'name': 'Squat', 'reps': 10, 'kcal': v},
        ],
        'minutes': 5,
      },
      kind: QuestKind.normal,
      focus: Focus.legs,
      minExercises: 1,
      minSets: 1,
    )!.sets.single.kcal;
    expect(kcalOf(7), 7);
    expect(kcalOf(-3), isNull);
    expect(kcalOf('x'), isNull);
    expect(kcalOf(null), isNull);
  });

  test('exercises are grouped in order; only logged sets are burned', () {
    const row = ExerciseSet(exerciseId: 'ai:row', targetReps: 10);
    final q = quest([squat, squat.copyWith(loggedReps: 12), row]);
    final b = exerciseBurns(q, (s) => s.exerciseId, weightKg: kg);
    expect(
      [for (final x in b) (x.name, x.sets)],
      [('ai:squat', 2), ('ai:row', 1)],
    );
    expect(b.first.kcal, (k(squat) * 2).round());
    expect(loggedKcal(q, weightKg: kg), k(squat).round());
    expect(loggedKcal(null), 0);
  });

  group('day burn', () {
    const profile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);
    DayRecord day(List<ExerciseSet> sets) => DayRecord(
      date: const LocalDate(2026, 12, 28),
      timeZone: 'IST',
      quest: quest(sets),
    );
    DayBurn burn(DayRecord d, [HealthDay? h]) =>
        dayBurn(d, profile: profile, weightKg: kg, health: h)!;
    final done = [for (var i = 0; i < 10; i++) squat.copyWith(loggedReps: 12)];

    test('needs a profile and a weight', () {
      expect(dayBurn(day(const []), weightKg: kg), isNull);
      expect(dayBurn(day(const []), profile: profile), isNull);
    });

    test('everyday burn, then workout, then steps', () {
      expect(burn(day(const [])).total, closeTo(2000, 10));
      final worked = burn(day(done));
      expect(worked.workout, loggedKcal(quest(done), weightKg: kg));
      expect(worked.total, burn(day(const [])).total + worked.workout);
      final walked = burn(day(done), const HealthDay(steps: 10000));
      expect(walked.steps, inInclusiveRange(230, 290));
      expect(walked.total, worked.total + walked.steps);
    });

    test('Health active calories are not added on top of the workout', () {
      final own = burn(day(done), const HealthDay(steps: 10000)).total;
      expect(
        burn(day(done), const HealthDay(steps: 10000, activeKcal: 300)).total,
        own,
      );
      // A watch that saw more wins outright: resting + active, not a sum.
      final watch = burn(
        day(done),
        const HealthDay(steps: 10000, activeKcal: 1200),
      );
      expect(watch.total, closeTo(1664.4 + 1200, 2));
    });

    test('logged walking is not added again on top of steps', () {
      const walk = ExerciseSet(
        exerciseId: 'brisk_walk',
        targetSeconds: 1680,
        loggedSeconds: 1680,
      );
      expect(burn(day(const [walk])).workout, greaterThan(90));
      expect(burn(day(const [walk]), const HealthDay(steps: 4000)).workout, 0);
    });
  });
}
