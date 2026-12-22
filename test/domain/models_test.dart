import 'dart:convert';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PlayerState.initial defaults', () {
    final p = PlayerState.initial(DateTime(2026, 11, 28));
    expect(p.totalXp, 0);
    expect(p.stats, const Stats(str: 5, agi: 5, vit: 5, sen: 5));
    expect(p.rank, Rank.e);
    expect(p.rotationIndex, 0);
    expect(p.streak, 0);
    expect(p.unspentPoints, 0);
    expect(p.totalClears, 0);
    expect(p.ladders, isEmpty);
    expect(p.titles, isEmpty);
    expect(p.lastClosedDate, isNull);
    expect(p.todayStatus, TodayStatus.normal);
    expect(p.trialRetryAfter, isNull);
    expect(p.jobChangeDone, false);
  });

  test('PlayerState initial round-trips', () {
    final p = PlayerState.initial(DateTime(2026, 11, 28));
    final back = PlayerState.fromJson(
      jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>,
    );
    expect(back, equals(p));
  });

  test('PlayerState fully populated round-trips', () {
    final p = PlayerState.initial(DateTime(2026, 11, 28)).copyWith(
      totalXp: 1234,
      stats: const Stats(str: 9, agi: 7, vit: 6, sen: 5),
      unspentPoints: 3,
      rank: Rank.monarch,
      streak: 12,
      totalClears: 40,
      rotationIndex: 2,
      ladders: {
        'pushup': const LadderPosition(step: 2, reps: 15, hitStreak: 1),
      },
      titles: {'b', 'a'},
      lastClosedDate: const LocalDate(2026, 11, 27),
      todayStatus: TodayStatus.penaltyZone,
      trialRetryAfter: const LocalDate(2026, 12, 1),
      jobChangeDone: true,
    );
    final json = jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>;
    expect(json['titles'], ['a', 'b']);
    expect(json['lastClosedDate'], '2026-11-27');
    expect(json['rank'], 'monarch');
    final back = PlayerState.fromJson(json);
    expect(back, equals(p));
    expect(back.hashCode, p.hashCode);
  });

  test('Stats.add', () {
    const s = Stats(str: 5, agi: 5, vit: 5, sen: 5);
    expect(s.add(StatType.agi, 2), const Stats(str: 5, agi: 7, vit: 5, sen: 5));
    expect(s.add(StatType.sen, 1).sen, 6);
  });

  test('ExerciseSet done / amrap', () {
    expect(const ExerciseSet(exerciseId: 'x', targetReps: 10).done, false);
    expect(
      const ExerciseSet(exerciseId: 'x', targetReps: 10, loggedReps: 8).done,
      true,
    );
    expect(
      const ExerciseSet(
        exerciseId: 'x',
        targetSeconds: 30,
        loggedSeconds: 30,
      ).done,
      true,
    );
    expect(const ExerciseSet(exerciseId: 'x').amrap, false);
  });

  test('ExerciseSet timing fields round-trip and stay optional', () {
    final timed = ExerciseSet(
      exerciseId: 'x',
      targetReps: 10,
      startedAt: DateTime(2026, 12, 22, 10),
      finishedAt: DateTime(2026, 12, 22, 10, 0, 40),
      restSeconds: 45,
      restTakenSeconds: 60,
    );
    final back = ExerciseSet.fromJson(
      jsonDecode(jsonEncode(timed.toJson())) as Map<String, dynamic>,
    );
    expect(back, timed);
    expect(back.durationSeconds, 40);
    final old = ExerciseSet.fromJson({'exerciseId': 'x', 'targetReps': 5});
    expect(old.startedAt, isNull);
    expect(old.restSeconds, isNull);
    expect(old.durationSeconds, isNull);
    expect(old.toJson().containsKey('startedAt'), false);
  });

  test('DayRecord round-trips with nested QuestPlan', () {
    const plan = QuestPlan(
      kind: QuestKind.rankTrial,
      focus: Focus.push,
      sets: [
        ExerciseSet(exerciseId: 'pushup', targetReps: 10, loggedReps: 10),
        ExerciseSet(exerciseId: 'pushup', targetReps: 10, amrap: true),
        ExerciseSet(exerciseId: 'plank', targetSeconds: 40, loggedSeconds: 35),
      ],
      estimatedMinutes: 25,
    );
    final r = DayRecord(
      date: const LocalDate(2026, 11, 28),
      outcome: DayOutcome.clearedFatigued,
      quest: plan,
      penaltyQuest: plan.copyWith(kind: QuestKind.penalty),
      penaltyCleared: true,
      startedAt: DateTime(2026, 11, 28, 7, 30),
      finishedAt: DateTime(2026, 11, 28, 8),
      timeZone: 'Europe/Berlin',
      awakeningDone: true,
      restCheckIn: true,
    );
    final back = DayRecord.fromJson(
      jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>,
    );
    expect(back, equals(r));
    expect(back.hashCode, r.hashCode);

    final empty = DayRecord(
      date: const LocalDate(2026, 11, 29),
      timeZone: 'UTC',
    );
    expect(
      DayRecord.fromJson(
        jsonDecode(jsonEncode(empty.toJson())) as Map<String, dynamic>,
      ),
      equals(empty),
    );
  });

  test(
    'PlayerState.fromJson without records/schemaVersion is v1, no records',
    () {
      final json = PlayerState.initial(DateTime(2026, 11, 28)).toJson()
        ..remove('records')
        ..remove('schemaVersion');
      final p = PlayerState.fromJson(json);
      expect(p.records, isEmpty);
      expect(p.schemaVersion, 1);
    },
  );

  test('PlayerState records and schemaVersion round-trip', () {
    final r = ExerciseRecord(
      key: 'push up',
      name: 'Push-up',
      unit: RecordUnit.reps,
      firstDate: LocalDate(2026, 11, 28),
      lastDate: LocalDate(2026, 11, 28),
      bestDate: LocalDate(2026, 11, 28),
      firstValue: 5,
      lastValue: 5,
      bestValue: 5,
      sessions: 1,
    );
    final p = PlayerState.initial(
      DateTime(2026, 11, 28),
    ).copyWith(records: {r.key: r});
    final back = PlayerState.fromJson(
      jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>,
    );
    expect(back, equals(p));
    expect(back.schemaVersion, PlayerState.currentSchemaVersion);
  });
}
