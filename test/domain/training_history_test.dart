import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  const today = LocalDate(2026, 12, 29);
  QuestPlan quest(List<int?> reps, {String name = 'Push-Ups'}) => QuestPlan(
    kind: QuestKind.normal,
    focus: Focus.push,
    sets: [
      for (final r in reps)
        ExerciseSet(
          exerciseId: 'ai:push',
          name: name,
          targetReps: 10,
          loggedReps: r,
        ),
    ],
    estimatedMinutes: 10,
  );
  DayRecord day(
    int back,
    List<int?> reps, {
    DayOutcome? outcome = DayOutcome.cleared,
    QuestPlan? penalty,
    QuestPlan? extra,
  }) => DayRecord(
    date: today.addDays(-back),
    timeZone: 'IST',
    outcome: outcome,
    quest: quest(reps),
    penaltyQuest: penalty,
    penaltyCleared: penalty != null,
    extraQuest: extra,
  );
  Map<LocalDate, DayRecord> days(List<DayRecord> l) => {
    for (final d in l) d.date: d,
  };
  PlayerState player(double kg) =>
      PlayerState.initial(DateTime(2026, 6, 1)).copyWith(
        bodyChecks: [
          BodyCheck(date: today.addDays(-30), waistCm: 90, weightKg: kg),
          BodyCheck(date: today, waistCm: 90, weightKg: 70),
        ],
      );

  test('sessions: newest first, only days with work, all quests added', () {
    final s = trainingSessions(
      days([
        day(3, [10, 12]),
        day(2, [null, 0]),
        day(1, [10], penalty: quest([5, 5]), extra: quest([8])),
        day(4, [9], outcome: DayOutcome.missed),
      ]),
      player(70),
    );
    expect(s.map((x) => today.addDays(-1) == x.date), [true, false, false]);
    expect(s.map((x) => x.sets), [4, 2, 1]);
    expect(s.first.focus, Focus.push);
    expect(s.last.outcome, DayOutcome.missed);
    expect(s.first.kcal, greaterThan(s[1].kcal));
  });

  test('calories use the weight known that day', () {
    final d = days([day(20, List.filled(10, 10))]);
    expect(
      trainingSessions(d, player(140)).single.kcal,
      closeTo(trainingSessions(d, player(70)).single.kcal * 2, 1),
    );
  });

  test('series: naming variants together, as the records count them', () {
    final d = days([
      day(5, [8, 9]),
      day(4, [20], outcome: DayOutcome.missed),
      day(3, [null, 12, 0], penalty: quest([15], name: 'push up')),
      day(2, [10], extra: quest([30])),
    ]);
    final s = exerciseSeries(exerciseKey('Push-Up'), d, lib);
    expect(s, [
      RecordSession(date: today.addDays(-5), values: const [8, 9]),
      RecordSession(date: today.addDays(-3), values: const [12, 15]),
      RecordSession(date: today.addDays(-2), values: const [10]),
    ]);
    expect(exerciseSeries('squat', d, lib), isEmpty);
  });

  test('calories per day: null, never 0, without training', () {
    final k = trainingKcal(
      days([
        day(1, List.filled(5, 10)),
        day(2, [null]),
      ]),
      player(70),
      today,
      7,
    );
    expect(k, hasLength(7));
    expect(k.last.date, today);
    expect(k.last.kcal, isNull);
    expect(k[5].kcal, greaterThan(0));
    expect(k[4].kcal, isNull);
  });
}
