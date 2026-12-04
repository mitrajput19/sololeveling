import 'package:arise/core/local_date.dart';
import 'package:arise/domain/ai_system.dart';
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

  test('parseAiQuest keeps kind/focus and uses the larger time estimate', () {
    final q = parseAiQuest(
      {
        'sets': [
          {'name': 'Push-Up', 'reps': 10, 'amrap': true},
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
    expect(q.sets.single.exerciseId, 'ai:push_up');
    expect(q.sets.single.amrap, isTrue);
    expect(q.stats, const Stats(str: 3, agi: 0, vit: 0, sen: 0));
  });

  test('cutoff is 20:30 until 01:00', () {
    expect(pastAiCutoff(DateTime(2026, 1, 1, 20, 29)), isFalse);
    expect(pastAiCutoff(DateTime(2026, 1, 1, 20, 30)), isTrue);
    expect(pastAiCutoff(DateTime(2026, 1, 2, 0, 30)), isTrue);
    expect(pastAiCutoff(DateTime(2026, 1, 2, 7)), isFalse);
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
}
