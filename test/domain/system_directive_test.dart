import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';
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
}
