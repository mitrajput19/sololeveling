import 'package:arise/core/local_date.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/weekly_summary.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:flutter_test/flutter_test.dart';

QuestPlan quest(List<int> reps) => QuestPlan(
  kind: QuestKind.normal,
  focus: Focus.push,
  estimatedMinutes: 20,
  sets: [
    for (final r in reps) ExerciseSet(exerciseId: 'pushup', loggedReps: r),
    const ExerciseSet(exerciseId: 'pushup', targetReps: 10),
  ],
);

DayRecord day(
  String date, {
  DayOutcome? outcome,
  QuestPlan? q,
  Appeal? appeal,
  DietCheck? diet,
  bool waterRewarded = false,
}) => DayRecord(
  date: LocalDate.parse(date),
  timeZone: 'UTC',
  outcome: outcome,
  quest: q,
  appeal: appeal,
  diet: diet,
  waterRewarded: waterRewarded,
);

void main() {
  final monday = LocalDate.parse('2026-12-14');
  final reduced = Appeal(
    text: 'tired',
    reply: 'ok',
    outcome: AppealOutcome.reduced,
    at: DateTime(2026, 12, 15),
  );

  test('counts a fixture week', () {
    final days = {
      for (final d in [
        day(
          '2026-12-14',
          outcome: DayOutcome.cleared,
          q: quest([10, 12]),
          diet: const DietCheck(protein: true),
          waterRewarded: true,
        ),
        day(
          '2026-12-15',
          outcome: DayOutcome.cleared,
          q: quest([8]),
          appeal: reduced,
        ),
        day('2026-12-16', outcome: DayOutcome.excused),
        day('2026-12-17', outcome: DayOutcome.missed),
        day('2026-12-20', outcome: DayOutcome.cleared, q: quest([5])),
        // Next week: ignored.
        day('2026-12-21', outcome: DayOutcome.cleared, q: quest([99])),
      ])
        d.date: d,
    };
    final s = weekSummary(
      days,
      monday,
      health: {
        LocalDate.parse('2026-12-14'): const HealthDay(steps: 6000),
        LocalDate.parse('2026-12-15'): const HealthDay(steps: 8000),
        LocalDate.parse('2026-12-16'): const HealthDay(),
      },
    );
    expect(s.trainingDays, 3);
    expect(s.totalSets, 4);
    expect(s.totalReps, 35);
    expect(s.avgSteps, 7000);
    expect(s.dietDays, 1);
    expect(s.waterDays, 1);
    expect(s.recordsBroken, 0);
  });

  test('no health data means no average', () {
    expect(weekSummary({}, monday).avgSteps, isNull);
  });

  test('isReducedDay needs a cleared day with a reduced appeal', () {
    expect(
      isReducedDay(
        day('2026-12-15', outcome: DayOutcome.cleared, appeal: reduced),
      ),
      isTrue,
    );
    expect(
      isReducedDay(
        day('2026-12-15', outcome: DayOutcome.missed, appeal: reduced),
      ),
      isFalse,
    );
    expect(
      isReducedDay(day('2026-12-15', outcome: DayOutcome.cleared)),
      isFalse,
    );
  });

  test('records broken counts records improved this week', () {
    ExerciseRecord rec(String key, int sessions, String best) => ExerciseRecord(
      key: key,
      name: key,
      unit: RecordUnit.reps,
      firstDate: LocalDate.parse('2026-11-01'),
      lastDate: LocalDate.parse(best),
      bestDate: LocalDate.parse(best),
      firstValue: 10,
      lastValue: 18,
      bestValue: 18,
      sessions: sessions,
    );
    final s = weekSummary(
      {},
      monday,
      records: {
        'a': rec('a', 3, '2026-12-16'),
        'b': rec('b', 3, '2026-12-01'),
        'c': rec('c', 1, '2026-12-16'), // first clear, not a broken record
      },
    );
    expect(s.recordsBroken, 1);
  });
}
