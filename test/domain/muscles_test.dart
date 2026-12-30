import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/muscles.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  const today = LocalDate(2026, 12, 29);

  ExerciseSet named(String n, {ExerciseTag? tag, int? reps = 10}) =>
      ExerciseSet(exerciseId: 'ai:x', name: n, loggedReps: reps, tag: tag);
  ExerciseSet library(String id, {int? reps = 10}) =>
      ExerciseSet(exerciseId: id, targetReps: 10, loggedReps: reps);
  QuestPlan quest(List<ExerciseSet> sets) => QuestPlan(
    kind: QuestKind.normal,
    focus: Focus.push,
    sets: sets,
    estimatedMinutes: 10,
  );
  MuscleWeek week(List<ExerciseSet> sets, {Rank rank = Rank.d}) => muscleWeek(
    {today: DayRecord(date: today, timeZone: 'IST', quest: quest(sets))},
    today,
    rank,
    lib,
  );

  test('main muscle counts one, helping a half', () {
    final w = week([for (var i = 0; i < 3; i++) library('push_up')]);
    expect(w.sets[Muscle.chest], 3);
    expect(w.sets[Muscle.triceps], 1.5);
    expect(w.sets.keys, Muscle.values);
    expect(w.sets.values.fold(0.0, (a, b) => a + b), 4.5);
    expect(w.byExercise[Muscle.chest], {'Push-Up': 3.0});
    expect(w.byExercise[Muscle.triceps], {'Push-Up': 1.5});
    expect(w.lastTrained, {Muscle.chest: today});
  });

  test('unlogged and empty sets do not count; every quest of a day does', () {
    expect(
      week([
        library('push_up', reps: null),
        library('push_up', reps: 0),
      ]).sets[Muscle.chest],
      0,
    );
    final q = quest([library('push_up')]);
    final w = muscleWeek(
      {
        today: DayRecord(
          date: today,
          timeZone: 'IST',
          quest: q,
          penaltyQuest: q,
          awakeningQuest: q,
          extraQuest: q,
        ),
      },
      today,
      Rank.e,
      lib,
    );
    expect(w.sets[Muscle.chest], 4);
  });

  test('the window is seven days, today included', () {
    MuscleWeek at(int back) => muscleWeek(
      {
        today.addDays(-back): DayRecord(
          date: today.addDays(-back),
          timeZone: 'IST',
          quest: quest([library('push_up')]),
        ),
      },
      today,
      Rank.e,
      lib,
    );
    expect(at(6).sets[Muscle.chest], 1);
    expect(at(7).sets[Muscle.chest], 0);
  });

  test('conditioning is counted apart; core and mobility nowhere', () {
    final w = week([
      for (final id in [
        'burpees',
        'run',
        'high_knees',
        'mountain_climbers',
        'jump_squats',
        'plank',
        'mobility_flow',
      ])
        library(id),
    ]);
    expect(w.conditioningSets, 5);
    expect(w.unknown, isEmpty);
    expect(w.sets.values.every((v) => v == 0), isTrue);
  });

  for (final (name, muscle) in [
    ('Bent-Over Row (25 lb)', Muscle.back),
    ('Romanian Deadlift (25 lb)', Muscle.hamstrings),
    ('Romanian Deadlift to Row', Muscle.hamstrings),
    ('Goblet Squat (25 lb)', Muscle.quads),
    ('Reverse Lunge', Muscle.quads),
    ('Walking Lunges', Muscle.quads),
    ('Hammer Curl (5 kg)', Muscle.biceps),
    ('Leg Curl', Muscle.hamstrings),
    ('Close-Grip Push-Up', Muscle.triceps),
    ('Pike Push-Up', Muscle.shoulders),
    ('Overhead Press', Muscle.shoulders),
    ('Overhead Triceps Extension', Muscle.triceps),
    ('Hip Thrust', Muscle.glutes),
    ('Reverse Fly (2 kg)', Muscle.shoulders),
    ('Dumbbell Floor Press', Muscle.chest),
  ]) {
    test('$name trains ${muscle.name}', () {
      expect(tagOf(named(name), lib)?.main, muscle);
    });
  }

  test('jumps by name are conditioning, stretches nothing', () {
    for (final n in ['Jump Squat (5 kg)', 'Skater Jump', 'Shadow Boxing']) {
      expect(tagOf(named(n), lib)?.kind, TagKind.conditioning, reason: n);
    }
    expect(tagOf(named('Hamstring Stretch'), lib)?.kind, TagKind.other);
  });

  test('a stored tag wins over the name', () {
    final s = named('Row', tag: const ExerciseTag.muscles(Muscle.shoulders));
    expect(tagOf(s, lib)!.main, Muscle.shoulders);
  });

  test('what cannot be matched is listed with its sets', () {
    final w = week([named('Bear Complex'), named('Bear Complex')]);
    expect(w.unknown, {'Bear Complex': 2});
    expect(w.conditioningSets, 0);
  });

  test('parseTag takes only what it knows', () {
    final t = parseTag({
      'main': 'back',
      'helping': ['biceps', 'wings', 'back', 'biceps'],
    })!;
    expect(t.main, Muscle.back);
    expect(t.helping, [Muscle.biceps]);
    expect(parseTag({'main': 'back', 'helping': 'no'})!.helping, isEmpty);
    expect(parseTag({'conditioning': true})!.kind, TagKind.conditioning);
    for (final bad in [
      null,
      'back',
      <String>[],
      <String, Object>{},
      {'main': 'wings'},
    ]) {
      expect(parseTag(bad), isNull);
    }
  });

  test('goal by rank; ranking by what is missing', () {
    expect(
      [Rank.e, Rank.c, Rank.b, Rank.s].map((r) => week([], rank: r).goal),
      [6, 10, 14, 17],
    );
    final w = week([
      for (var i = 0; i < 12; i++) library('push_up'),
      named('Row'),
    ]);
    expect(w.missing(Muscle.chest), 0);
    expect(w.missing(Muscle.back), 9);
    expect(w.ranked.first, Muscle.shoulders);
    expect(w.ranked.last, Muscle.chest);
    expect(w.furthestBehind, Muscle.shoulders);

    final full = week([
      for (final m in Muscle.values)
        for (var i = 0; i < 10; i++)
          named('Move ${m.name}', tag: ExerciseTag.muscles(m)),
    ]);
    expect(full.furthestBehind, isNull);
  });

  test('the tag is saved; a set stored without one still loads', () {
    const tagged = ExerciseSet(
      exerciseId: 'ai:row',
      targetReps: 8,
      tag: ExerciseTag.muscles(Muscle.back, [Muscle.biceps]),
    );
    expect(ExerciseSet.fromJson(tagged.toJson()), tagged);
    expect(tagged.copyWith(loggedReps: 8).tag, tagged.tag);
    const cardio = ExerciseSet(
      exerciseId: 'ai:run',
      targetSeconds: 60,
      tag: ExerciseTag.conditioning(),
    );
    expect(ExerciseSet.fromJson(cardio.toJson()), cardio);
    final old = ExerciseSet.fromJson({'exerciseId': 'push_up'});
    expect(old.tag, isNull);
    expect(old.toJson().containsKey('tag'), isFalse);
  });

  test('a tagged stretch still trains no muscle', () {
    for (final n in [
      'Cat-Cow Stretch',
      "Child's Pose",
      'Hip Flexor Stretch',
      'Arm Swings',
      'Leg Swings',
    ]) {
      final s = ExerciseSet(
        exerciseId: 'ai:x',
        name: n,
        tag: const ExerciseTag.muscles(Muscle.back, [Muscle.glutes]),
      );
      expect(tagOf(s, lib)?.kind, TagKind.other, reason: n);
    }
  });

  test('names once misread or not known', () {
    for (final (n, m) in [
      ('Incline Dumbbell Press', Muscle.chest),
      ('Dumbbell Flyes', Muscle.chest),
      ('Reverse Flyes', Muscle.shoulders),
      ('Squat to Overhead Press', Muscle.quads),
      ('Kettlebell Swing', Muscle.glutes),
    ]) {
      expect(tagOf(named(n), lib)?.main, m, reason: n);
    }
  });

  test('last trained looks back past the seven days', () {
    const today = LocalDate(2026, 12, 28);
    final old = today.addDays(-8);
    final w = muscleWeek(
      {
        old: DayRecord(
          date: old,
          timeZone: 'IST',
          quest: const QuestPlan(
            kind: QuestKind.normal,
            focus: Focus.pull,
            sets: [
              ExerciseSet(
                exerciseId: 'ai:row',
                name: 'Row',
                loggedReps: 10,
                tag: ExerciseTag.muscles(Muscle.back),
              ),
            ],
            estimatedMinutes: 5,
          ),
        ),
      },
      today,
      Rank.e,
      lib,
    );
    expect(w.lastTrained[Muscle.back], old);
    expect(w.sets[Muscle.back], 0);
    expect(w.isEmpty, isTrue);
  });
}
