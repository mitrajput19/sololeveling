import 'package:arise/core/local_date.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/day_paths.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = LocalDate(2026, 3, 10);
  DayRecord day(
    int back, {
    DayPath? path,
    AppealOutcome? appeal,
    DayOutcome? outcome,
  }) => DayRecord(
    date: today.addDays(-back),
    timeZone: 'UTC',
    path: path,
    outcome: outcome,
    appeal: appeal == null
        ? null
        : Appeal(
            text: 't',
            reply: 'r',
            outcome: appeal,
            at: DateTime(2026, 3, 1),
          ),
  );
  Map<LocalDate, DayRecord> m(List<DayRecord> l) => {
    for (final d in l) d.date: d,
  };

  test('counts tired, walk and appeal-reduced together', () {
    final days = m([
      day(1, path: DayPath.tired),
      day(2, path: DayPath.walk, outcome: DayOutcome.clearedFatigued),
      day(3, appeal: AppealOutcome.reduced),
      day(4, appeal: AppealOutcome.excused),
      day(5, path: DayPath.full),
    ]);
    expect(reducedPathsInLast7(days, today), 3);
  });

  test('a walk that never cleared the day uses no slot', () {
    final days = m([
      day(1, path: DayPath.walk, outcome: DayOutcome.missed),
      day(2, path: DayPath.walk),
      day(3, path: DayPath.tired),
    ]);
    expect(reducedPathsInLast7(days, today), 1);
  });

  test('a day with path reduced and a reduced appeal counts once', () {
    final days = m([
      day(1, path: DayPath.reduced, appeal: AppealOutcome.reduced),
    ]);
    expect(reducedPathsInLast7(days, today), 1);
  });

  test('window is the 6 days before today', () {
    final days = m([day(7, path: DayPath.tired), day(6, path: DayPath.tired)]);
    expect(reducedPathsInLast7(days, today), 1);
    expect(reducedAvailable(days, today), isTrue);
  });

  test('available again date when capped', () {
    final days = m([
      day(5, path: DayPath.tired),
      day(2, path: DayPath.walk, outcome: DayOutcome.clearedFatigued),
    ]);
    expect(reducedAvailable(days, today), isFalse);
    expect(reducedAvailableAgain(days, today), today.addDays(-5).addDays(7));
  });

  test('tired window 17:00 to 01:00', () {
    expect(tiredWindowOpen(DateTime(2026, 3, 10, 16, 59)), isFalse);
    expect(tiredWindowOpen(DateTime(2026, 3, 10, 17)), isTrue);
    expect(tiredWindowOpen(DateTime(2026, 3, 11, 0, 59)), isTrue);
    expect(tiredWindowOpen(DateTime(2026, 3, 11, 1)), isFalse);
  });

  group('morning block', () {
    ExerciseSet s(int i, {bool morning = false, bool done = false}) =>
        ExerciseSet(
          exerciseId: 'x$i',
          targetReps: 30,
          morning: morning,
          loggedReps: done ? 30 : null,
        );
    QuestPlan q(List<ExerciseSet> sets) => QuestPlan(
      kind: QuestKind.normal,
      focus: Focus.push,
      sets: sets,
      estimatedMinutes: 40,
    );

    test('marked sets win', () {
      final plan = q([s(0), s(1, morning: true), s(2), s(3, morning: true)]);
      expect(morningBlockIndexes(plan), [1, 3]);
    });

    test('fallback: first sets up to ~15 min', () {
      // each set is 90 s; warm-up 2 min: 8 sets = 14 min, 9 = 15.5 -> 16.
      final plan = q([for (var i = 0; i < 20; i++) s(i)]);
      final idx = morningBlockIndexes(plan);
      expect(idx.first, 0);
      expect(idx.length, 8);
      expect(morningBlockMinutesOf(plan), lessThanOrEqualTo(15));
    });

    test('progress and minutes left', () {
      final plan = q([s(0, done: true), s(1, done: true), s(2), s(3)]);
      expect(percentDone(plan), 50);
      expect(minutesLeft(plan), greaterThan(0));
      expect(minutesLeft(q([s(0, done: true)])), 0);
    });
  });

  test('DayRecord path round-trips and old json reads null', () {
    final d = DayRecord(date: today, timeZone: 'UTC', path: DayPath.tired);
    expect(DayRecord.fromJson(d.toJson()).path, DayPath.tired);
    final j = d.toJson()..remove('path');
    expect(DayRecord.fromJson(j).path, isNull);
  });

  test('ExerciseSet morning round-trips, default false', () {
    const a = ExerciseSet(exerciseId: 'a', targetReps: 5, morning: true);
    expect(ExerciseSet.fromJson(a.toJson()).morning, isTrue);
    expect(const ExerciseSet(exerciseId: 'a').morning, isFalse);
  });
}
