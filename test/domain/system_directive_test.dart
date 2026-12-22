import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  final player = PlayerState.initial(DateTime(2026, 11, 26));

  group('fromJson clamps untrusted AI output', () {
    test('out-of-range numbers are clamped', () {
      final d = SystemDirective.fromJson({
        'repScale': 9.0,
        'extraFinisherRounds': 40,
        'penaltyRounds': 1,
      });
      expect(d.repScale, maxRepScale);
      expect(d.extraFinisherRounds, maxExtraFinisherRounds);
      expect(d.penaltyRounds, minPenaltyRounds);
    });

    test('garbage types fall back to defaults', () {
      final d = SystemDirective.fromJson({
        'repScale': 'lots',
        'brief': 42,
        'warnings': 'no',
      });
      expect(d, const SystemDirective());
    });

    test('long text truncated, unknown warning keys dropped', () {
      final d = SystemDirective.fromJson({
        'brief': 'x' * 1000,
        'warnings': {'finalWarning': 'Run.', 'hack': 'nope', 'warning2h': ''},
      });
      expect(d.brief!.length, maxSystemTextLength);
      expect(d.warnings, {'finalWarning': 'Run.'});
    });

    test('json roundtrip', () {
      final d = SystemDirective.fromJson({
        'brief': 'Begin.',
        'repScale': 1.1,
        'extraFinisherRounds': 1,
        'penaltyRounds': 5,
        'warnings': {'emergency': 'Now.'},
        'verdict': 'Adequate.',
      });
      expect(SystemDirective.fromJson(d.toJson()), d);
    });
  });

  group('applyDirectiveToQuest', () {
    QuestPlan base(Focus f) => buildQuest(QuestKind.normal, player, f, lib);

    test('scales strength sets, leaves conditioning alone', () {
      final b = base(Focus.push);
      final q = applyDirectiveToQuest(
        b,
        const SystemDirective(repScale: 1.25),
        lib,
      );
      final cond = lib.ladder('conditioning').steps.toSet();
      for (var i = 0; i < b.sets.length; i++) {
        final before = b.sets[i], after = q.sets[i];
        if (cond.contains(before.exerciseId)) {
          expect(after, before);
        } else if (before.targetReps != null) {
          expect(after.targetReps, (before.targetReps! * 1.25).round());
        }
      }
    });

    test('extra finisher rounds append conditioning sets', () {
      final b = base(Focus.legs);
      final q = applyDirectiveToQuest(
        b,
        const SystemDirective(extraFinisherRounds: 2),
        lib,
      );
      expect(q.sets.length, b.sets.length + 2);
      expect(q.estimatedMinutes, lessThanOrEqualTo(maxQuestMinutes));
    });

    test('never exceeds the time cap', () {
      for (final f in [Focus.push, Focus.legs, Focus.pull]) {
        final q = applyDirectiveToQuest(
          base(f),
          const SystemDirective(repScale: 1.25, extraFinisherRounds: 2),
          lib,
        );
        expect(q.estimatedMinutes, lessThanOrEqualTo(maxQuestMinutes));
      }
    });

    test('recovery and non-normal quests untouched', () {
      final rec = base(Focus.recovery);
      const d = SystemDirective(repScale: 0.8, extraFinisherRounds: 2);
      expect(applyDirectiveToQuest(rec, d, lib), rec);
      final pen = buildQuest(QuestKind.penalty, player, Focus.push, lib);
      expect(applyDirectiveToQuest(pen, d, lib), pen);
    });
  });

  test('penalty rounds rebuild the circuit', () {
    final pen = buildQuest(QuestKind.penalty, player, Focus.push, lib);
    final q = applyDirectiveToPenalty(
      pen,
      const SystemDirective(penaltyRounds: 6),
    );
    expect(q.sets.length, 18);
    expect(q.sets.take(3).toList(), pen.sets.take(3).toList());
  });

  test('brainContext reports misses over the last 7 days', () {
    final today = LocalDate(2026, 12, 4);
    final days = {
      today.addDays(-1): DayRecord(
        date: today.addDays(-1),
        timeZone: 'UTC',
        outcome: DayOutcome.cleared,
      ),
    };
    final c = brainContext(
      player: player,
      days: days,
      today: today,
      todaysQuest: null,
      penaltyOwed: false,
    );
    expect(c['missedLast7Days'], 6);
    expect((c['history'] as List).length, 14);
  });

  test('brainContext carries assessments, nextRank and weakestLink', () {
    final today = LocalDate(2026, 12, 4);
    final result = AssessmentResult(
      date: LocalDate(2026, 11, 30),
      pushUps: 16,
      gobletSquats: 12,
      burpees3min: 31,
      sen: .9,
      rankAfter: Rank.d,
      passed: true,
    );
    Map<String, dynamic> ctx(PlayerState p) => brainContext(
      player: p,
      days: const {},
      today: today,
      todaysQuest: null,
      penaltyOwed: false,
    );
    final none = ctx(player);
    expect(none['assessments'], isEmpty);
    expect(none.containsKey('weakestLink'), isFalse);
    expect((none['nextRank'] as Map)['rank'], 'd');

    final c = ctx(player.copyWith(rank: Rank.d, assessments: [result]));
    expect(c['assessments'], [result.toJson()]);
    expect((c['nextRank'] as Map)['pushUps'], 25);
    // vs C (25/30/40): goblet squats are furthest away.
    expect(c['weakestLink'], {
      'test': 'gobletSquats',
      'current': 12,
      'target': 30,
    });
    final top = ctx(player.copyWith(rank: Rank.monarch, assessments: [result]));
    expect(top.containsKey('nextRank'), isFalse);
    expect(top.containsKey('weakestLink'), isFalse);
  });

  test('brainContext history sets carry seconds and rest when timed', () {
    final today = LocalDate(2026, 12, 4);
    final t = DateTime(2026, 12, 3, 10);
    final days = {
      today.addDays(-1): DayRecord(
        date: today.addDays(-1),
        timeZone: 'UTC',
        outcome: DayOutcome.cleared,
        quest: QuestPlan(
          kind: QuestKind.normal,
          focus: Focus.push,
          estimatedMinutes: 10,
          sets: [
            ExerciseSet(
              exerciseId: 'pushup',
              targetReps: 10,
              loggedReps: 10,
              startedAt: t,
              finishedAt: t.add(const Duration(seconds: 40)),
              restTakenSeconds: 55,
            ),
            const ExerciseSet(exerciseId: 'pushup', targetReps: 10),
          ],
        ),
      ),
    };
    final c = brainContext(
      player: player,
      days: days,
      today: today,
      todaysQuest: null,
      penaltyOwed: false,
    );
    final h = (c['history'] as List).cast<Map<String, dynamic>>().firstWhere(
      (e) => e['sets'] != null,
    );
    final sets = h['sets'] as List;
    expect((sets[0] as Map)['seconds'], 40);
    expect((sets[0] as Map)['rest'], 55);
    expect((sets[1] as Map).containsKey('seconds'), false);
    expect((sets[1] as Map).containsKey('rest'), false);
  });

  group('brainContext exercises', () {
    final today = LocalDate(2026, 12, 20);
    ExerciseRecord rec(String k, LocalDate last) => ExerciseRecord(
      key: k,
      name: 'Name $k',
      unit: RecordUnit.reps,
      firstDate: today.addDays(-40),
      lastDate: last,
      bestDate: last,
      firstValue: 10,
      lastValue: 18,
      bestValue: 20,
      sessions: 3,
      recent: [
        RecordSession(date: last, values: [18, 17]),
      ],
    );

    test('sends first/last/best per exercise', () {
      final p = player.copyWith(records: {'a': rec('a', today.addDays(-1))});
      final c = brainContext(
        player: p,
        days: {},
        today: today,
        todaysQuest: null,
        penaltyOwed: false,
        lib: lib,
      );
      final e = (c['exercises'] as List).single as Map;
      expect(e['name'], 'Name a');
      expect(e['unit'], 'reps');
      expect(e['first'], 10);
      expect(e['last'], 18);
      expect(e['best'], 20);
      expect(e['sessions'], 3);
      expect((e['recent'] as List).single, {
        'date': today.addDays(-1).toKey(),
        'values': [18, 17],
      });
    });

    test('caps at 30, dropping the oldest', () {
      final recs = {
        for (var i = 0; i < 31; i++) 'k$i': rec('k$i', today.addDays(-i - 1)),
      };
      final c = brainContext(
        player: player.copyWith(records: recs),
        days: {},
        today: today,
        todaysQuest: null,
        penaltyOwed: false,
        lib: lib,
      );
      final names = [for (final e in c['exercises'] as List) e['name']];
      expect(names.length, 30);
      expect(names, isNot(contains('Name k30')));
      expect(names.first, 'Name k0');
    });

    test('history sets only for the last 7 days', () {
      DayRecord day(int ago) => DayRecord(
        date: today.addDays(-ago),
        timeZone: 'UTC',
        outcome: DayOutcome.cleared,
        quest: const QuestPlan(
          kind: QuestKind.normal,
          focus: Focus.push,
          estimatedMinutes: 30,
          sets: [
            ExerciseSet(
              exerciseId: 'nope',
              name: 'Push-ups',
              targetReps: 15,
              loggedReps: 17,
            ),
          ],
        ),
      );
      final c = brainContext(
        player: player,
        days: {today.addDays(-3): day(3), today.addDays(-10): day(10)},
        today: today,
        todaysQuest: null,
        penaltyOwed: false,
        lib: lib,
      );
      final h = c['history'] as List;
      final d3 = h.firstWhere((e) => e['date'] == today.addDays(-3).toKey());
      final d10 = h.firstWhere((e) => e['date'] == today.addDays(-10).toKey());
      expect(d3['sets'], [
        {'name': 'Push-ups', 'target': 15, 'logged': 17},
      ]);
      expect(d10.containsKey('sets'), isFalse);
    });
  });
}
