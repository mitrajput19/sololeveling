import 'package:arise/core/local_date.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('core exercises are recognised', () {
    for (final n in [
      'Crunch',
      'Bicycle Crunches',
      'Forearm Plank',
      'Hanging Leg Raise',
      'Russian Twist',
      'Ab Wheel Rollout',
      'Core Circuit',
      'Dead Bug',
    ]) {
      expect(isCoreExercise(n), isTrue, reason: n);
    }
    for (final n in [
      'Push-Up',
      'Goblet Squat (25 lb)',
      'Burpee',
      'Jumping Jacks',
      'Romanian Deadlift (5 kg)',
      'Lateral Raise (2 kg)',
    ]) {
      expect(isCoreExercise(n), isFalse, reason: n);
    }
  });

  test('parseAiQuest rejects junk and empty quests', () {
    QuestPlan? parse(Object? raw) =>
        parseAiQuest(raw, kind: QuestKind.normal, focus: Focus.push);
    expect(parse(null), isNull);
    expect(parse({'sets': 'no'}), isNull);
    expect(
      parse({
        'sets': [
          {'name': 'Plank', 'seconds': 60},
        ],
        'xp': 5,
      }),
      isNull,
    );
    expect(
      parse({
        'sets': [
          {'name': 'Push-Up', 'reps': 0},
          {'name': '', 'reps': 10},
        ],
      }),
      isNull,
    );
  });

  test('parseAiQuest clamps restSeconds to 10..300', () {
    final q = parseAiQuest(
      {
        'sets': [
          {'name': 'Push-Up', 'reps': 10, 'restSeconds': 5},
          {'name': 'Squat', 'reps': 10, 'restSeconds': 999},
          {'name': 'Lunge', 'reps': 10, 'restSeconds': 45},
          {'name': 'Row', 'reps': 10},
        ],
      },
      kind: QuestKind.normal,
      focus: Focus.push,
      minSets: 4,
    )!;
    expect(q.sets.map((s) => s.restSeconds), [10, 300, 45, null]);
  });

  test('parseAiQuest keeps kind/focus and uses the larger time estimate', () {
    final q = parseAiQuest(
      {
        'sets': [
          {'name': 'Push-Up', 'reps': 10, 'amrap': true},
          {'name': 'Squat', 'reps': 10},
          {'name': 'Lunge', 'reps': 10},
          {'name': 'Lunge', 'reps': 10},
        ],
        'minutes': 30,
        'xp': 40,
        'stats': {'str': 3, 'sen': -4},
      },
      kind: QuestKind.returnOfHunter,
      focus: Focus.legs,
    )!;
    expect(q.kind, QuestKind.returnOfHunter);
    expect(q.focus, Focus.legs);
    expect(q.estimatedMinutes, 30);
    expect(q.sets.first.exerciseId, 'ai:push_up');
    expect(q.sets.first.amrap, isTrue);
    expect(q.stats, isNull);
  });

  Map<String, dynamic> quest(
    int exercises,
    int sets, {
    Object? stats,
    Object? xp,
  }) => {
    'sets': [
      for (var i = 0; i < sets; i++)
        {'name': 'Move ${i % exercises}', 'reps': 10},
    ],
    'stats': ?stats,
    'xp': ?xp,
  };

  test('parseAiQuest enforces minimums per kind and focus', () {
    QuestPlan? n(
      Object? r, {
      Focus f = Focus.push,
      QuestKind k = QuestKind.normal,
    }) => parseAiQuest(r, kind: k, focus: f);
    expect(n(quest(1, 1)), isNull);
    expect(n(quest(4, 10)), isNotNull);
    expect(n(quest(3, 9)), isNull);
    expect(n(quest(4, 9)), isNull);
    expect(n(quest(3, 10)), isNull);
    expect(n(quest(3, 6), f: Focus.recovery), isNotNull);
    expect(n(quest(2, 6), f: Focus.recovery), isNull);
    expect(n(quest(3, 3), k: QuestKind.awakening), isNotNull);
    expect(n(quest(2, 3), k: QuestKind.awakening), isNull);
    expect(n(quest(3, 3), k: QuestKind.penalty), isNotNull);
    expect(n(quest(2, 8), k: QuestKind.penalty), isNull);
  });

  test('parseAiQuest minExercises/minSets override the defaults', () {
    QuestPlan? p(Object? r) => parseAiQuest(
      r,
      kind: QuestKind.normal,
      focus: Focus.push,
      minExercises: 2,
      minSets: 4,
    );
    expect(p(quest(2, 4)), isNotNull);
    expect(p(quest(1, 4)), isNull);
    expect(p(quest(2, 3)), isNull);
  });

  test('parseAiQuest ignores stats and clamps xp around baseXp', () {
    QuestPlan q(Object? r, {int? base}) => parseAiQuest(
      r,
      kind: QuestKind.normal,
      focus: Focus.push,
      baseXp: base,
    )!;
    expect(q(quest(4, 10, stats: {'vit': 1000})).stats, isNull);
    expect(q(quest(4, 10, xp: 99999), base: 100).xp, 200);
    expect(q(quest(4, 10, xp: 1), base: 100).xp, 50);
    expect(q(quest(4, 10, xp: 120), base: 100).xp, 120);
  });

  test('orders window is 06:00 to 20:30', () {
    expect(pastAiCutoff(DateTime(2026, 1, 2, 5, 59)), isTrue);
    expect(pastAiCutoff(DateTime(2026, 1, 2, 6, 5)), isFalse);
    expect(pastAiCutoff(DateTime(2026, 1, 1, 20, 29)), isFalse);
    expect(pastAiCutoff(DateTime(2026, 1, 1, 20, 30)), isTrue);
    expect(pastAiCutoff(DateTime(2026, 1, 2, 0, 30)), isTrue);
    expect(pastAiCutoff(DateTime(2026, 1, 2, 7)), isFalse);
  });

  test('parseAiQuest keeps the per-set morning flag', () {
    final q = parseAiQuest(
      {
        'sets': [
          {'name': 'Push-Up', 'reps': 10, 'morning': true},
          {'name': 'Squat', 'reps': 10},
          {'name': 'Lunge', 'reps': 10},
        ],
        'minutes': 10,
      },
      kind: QuestKind.penalty,
      focus: Focus.push,
    );
    expect(q!.sets.map((s) => s.morning), [true, false, false]);
  });

  test('memory keeps the last verdicts and schedules reviews weekly', () {
    var m = const SystemMemory();
    final d = LocalDate(2026, 12, 1);
    expect(m.reviewDue(d), isTrue);
    for (var i = 0; i < 20; i++) {
      m = m.record(
        RankVerdict(date: d.addDays(i), rank: Rank.e, reason: 'r$i'),
        rulebook: i == 0 ? 'book' : null,
      );
    }
    expect(m.verdicts.length, SystemMemory.keepVerdicts);
    expect(m.verdicts.last.reason, 'r19');
    expect(m.rulebook, 'book');
    expect(m.reviewDue(d.addDays(20)), isFalse);
    expect(m.reviewDue(d.addDays(26)), isTrue);
    expect(SystemMemory.fromJson(m.toJson()), m);
  });

  test('a set keeps its muscles; a bad tag costs only the tag', () {
    Map<String, Object> set(String name, Object muscles) => {
      'name': name,
      'reps': 10,
      'muscles': muscles,
    };
    final q = parseAiQuest(
      {
        'sets': [
          set('Row', {
            'main': 'back',
            'helping': ['biceps'],
          }),
          set('Push-Up', {'main': 'wings'}),
          set('Squat', 'legs'),
          set('Burpee', {'conditioning': true}),
        ],
      },
      kind: QuestKind.normal,
      focus: Focus.pull,
      minSets: 1,
    )!;
    expect(q.sets.map((s) => s.tag), [
      const ExerciseTag.muscles(Muscle.back, [Muscle.biceps]),
      null,
      null,
      const ExerciseTag.conditioning(),
    ]);
  });
}
