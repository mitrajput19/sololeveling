import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/trials.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  final base = PlayerState.initial(DateTime(2026, 1, 1));
  const today = LocalDate(2026, 11, 28);

  test('thresholds', () {
    expect(trialThresholds[Rank.d]!.pushReps, 10);
    expect(trialThresholds[Rank.c]!.squats2min, 55);
    expect(trialThresholds[Rank.national]!.archerPerSide, 5);
    expect(trialThresholds[Rank.national]!.elevatedPikeReps, 8);
    expect(trialThresholds[Rank.monarch]!.plankSeconds, 240);
    expect(trialThresholds[Rank.monarch]!.archerPerSide, 8);
    expect(trialThresholds[Rank.d]!.archerPerSide, 0);
  });

  test('trialPassed requires all', () {
    expect(
      trialPassed(Rank.d, pushReps: 10, squats: 40, plankSeconds: 45),
      isTrue,
    );
    expect(
      trialPassed(Rank.d, pushReps: 9, squats: 40, plankSeconds: 45),
      isFalse,
    );
    expect(
      trialPassed(Rank.d, pushReps: 10, squats: 39, plankSeconds: 45),
      isFalse,
    );
    expect(
      trialPassed(Rank.d, pushReps: 10, squats: 40, plankSeconds: 44),
      isFalse,
    );
    expect(
      trialPassed(Rank.national, pushReps: 50, squats: 110, plankSeconds: 210),
      isFalse,
    );
    expect(
      trialPassed(
        Rank.national,
        pushReps: 50,
        squats: 110,
        plankSeconds: 210,
        archerPerSide: 5,
        elevatedPikeReps: 8,
      ),
      isTrue,
    );
    expect(
      trialPassed(
        Rank.monarch,
        pushReps: 50,
        squats: 120,
        plankSeconds: 240,
        archerPerSide: 7,
      ),
      isFalse,
    );
  });

  test('buildTrial plans', () {
    final d = buildTrial(Rank.d, lib);
    expect(d.kind, QuestKind.rankTrial);
    expect(d.sets.first.exerciseId, 'knee_push_up');
    expect(d.sets.every((s) => s.amrap), isTrue);
    final sq = d.sets.firstWhere((s) => s.exerciseId == 'bodyweight_squat');
    expect(sq.targetSeconds, 120);
    expect(buildTrial(Rank.c, lib).sets.first.exerciseId, 'push_up');
    final nat = buildTrial(Rank.national, lib);
    expect(
      nat.sets.map((s) => s.exerciseId),
      containsAll(['archer_push_up', 'elevated_pike_push_up']),
    );
    final mon = buildTrial(Rank.monarch, lib);
    expect(mon.sets.map((s) => s.exerciseId), contains('archer_push_up'));
    for (final r in [
      Rank.d,
      Rank.c,
      Rank.b,
      Rank.a,
      Rank.s,
      Rank.national,
      Rank.monarch,
    ]) {
      expect(buildTrial(r, lib).estimatedMinutes, lessThanOrEqualTo(35));
    }
  });

  test('applyTrialResult', () {
    final p = base.copyWith(streak: 3);
    final win = applyTrialResult(p, Rank.d, true, today);
    expect(win.rank, Rank.d);
    expect(win.totalXp, p.totalXp + rewardXp(QuestKind.rankTrial, streak: 3));
    expect(win.titles, contains('Rank D Hunter'));
    final lose = applyTrialResult(p, Rank.d, false, today);
    expect(lose.rank, Rank.e);
    expect(lose.trialRetryAfter, today.addDays(3));
  });

  test('job change unlock at exactly 14', () {
    expect(jobChangeUnlocked(base.copyWith(totalClears: 13)), isFalse);
    expect(jobChangeUnlocked(base.copyWith(totalClears: 14)), isTrue);
    expect(
      jobChangeUnlocked(base.copyWith(totalClears: 14, jobChangeDone: true)),
      isFalse,
    );
  });

  test('buildJobChange', () {
    for (final r in Rank.values) {
      for (final f in Focus.values) {
        final p = base.copyWith(rank: r);
        final q = buildJobChange(p, f, lib);
        expect(q.kind, QuestKind.jobChange);
        expect(q.estimatedMinutes, lessThanOrEqualTo(35), reason: '$r $f');
        final last = q.sets.last;
        expect(last.exerciseId, 'burpees');
        expect(last.targetSeconds, 180);
        expect(last.amrap, isTrue);
      }
    }
    final p = base.copyWith(rank: Rank.e);
    final normal = buildQuest(QuestKind.normal, p, Focus.push, lib);
    final jc = buildJobChange(p, Focus.push, lib);
    expect(jc.sets.length, greaterThan(normal.sets.length));
  });

  test('applyJobChangeClear', () {
    final p = base.copyWith(streak: 2, totalClears: 14);
    final r = applyJobChangeClear(p);
    expect(r.jobChangeDone, isTrue);
    expect(r.titles, contains('Job Change: Shadow Initiate'));
    expect(r.totalXp, rewardXp(QuestKind.jobChange, streak: 2));
  });

  group('monarch trial', () {
    final m = base.copyWith(rank: Rank.monarch);
    test('unlock day 364 vs 365', () {
      final start = LocalDate.fromDateTime(m.createdAt);
      expect(monarchTrialUnlocked(m, start.addDays(363)), isFalse); // day 364
      expect(monarchTrialUnlocked(m, start.addDays(364)), isTrue); // day 365
      expect(
        monarchTrialUnlocked(
          base.copyWith(rank: Rank.national),
          start.addDays(400),
        ),
        isFalse,
      );
    });
    test('pass only if all', () {
      bool t({int push = 50, int a = 10, int pi = 1, double km = 5.0}) =>
          monarchTrialPassed(
            pushReps: push,
            archerPerSide: a,
            pistolPerLeg: pi,
            walkRunKm: km,
          );
      expect(t(), isTrue);
      expect(t(push: 49), isFalse);
      expect(t(a: 9), isFalse);
      expect(t(pi: 0), isFalse);
      expect(t(km: 4.9), isFalse);
    });
    test('plan and result', () {
      final q = buildMonarchTrial(lib);
      expect(q.sets.map((s) => s.exerciseId), [
        'push_up',
        'archer_push_up',
        'pistol_squat',
      ]);
      expect(q.sets.every((s) => s.amrap), isTrue);
      final w = applyMonarchTrialResult(m, true, today);
      expect(w.titles, contains('Monarch'));
      expect(w.totalXp, rewardXp(QuestKind.jobChange, streak: 0));
      final l = applyMonarchTrialResult(m, false, today);
      expect(l.trialRetryAfter, today.addDays(3));
      expect(l.titles, isNot(contains('Monarch')));
    });
  });
}
