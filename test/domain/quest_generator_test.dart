import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  final base = PlayerState.initial(DateTime(2026, 11, 28));
  PlayerState at(Rank r) => base.copyWith(rank: r);

  String? ladderOf(String exId) {
    for (final l in lib.ladders) {
      if (l.steps.contains(exId)) return l.id;
    }
    return null;
  }

  Map<String, int> weeklySets(Rank r, {bool recoveryWeek = false}) {
    final out = <String, int>{};
    for (final f in rotation) {
      final q = buildQuest(
        QuestKind.normal,
        at(r),
        f,
        lib,
        recoveryWeek: recoveryWeek,
      );
      for (final s in q.sets) {
        final l = ladderOf(s.exerciseId);
        if (l != null) out[l] = (out[l] ?? 0) + 1;
      }
    }
    return out;
  }

  group('rotation', () {
    test('advances only via rotationIndex', () {
      const sat = LocalDate(2026, 11, 28);
      for (var i = 0; i < 14; i++) {
        expect(
          focusFor(
            base.copyWith(rotationIndex: i),
            sat,
            recoveryThisWeek: true,
          ),
          rotation[i % 7],
        );
      }
      expect(focusFor(base, sat, recoveryThisWeek: false), Focus.push);
    });

    test('Sunday without recovery this week forces recovery', () {
      const sun = LocalDate(2026, 11, 29);
      expect(focusFor(base, sun, recoveryThisWeek: false), Focus.recovery);
      expect(focusFor(base, sun, recoveryThisWeek: true), Focus.push);
    });
  });

  group('normal quests', () {
    test('E-rank push weekly sets within ±2 of 6', () {
      expect((weeklySets(Rank.e)['push']! - 6).abs(), lessThanOrEqualTo(2));
    });

    test('weekly sets per ladder non-decreasing E to monarch', () {
      var prev = weeklySets(Rank.e);
      for (final r in Rank.values.skip(1)) {
        final cur = weeklySets(r);
        for (final k in prev.keys) {
          expect(cur[k]!, greaterThanOrEqualTo(prev[k]!), reason: '$r $k');
        }
        prev = cur;
      }
    });

    test('recovery week sets = ceil(0.6x), min 1', () {
      for (final f in [Focus.push, Focus.pull]) {
        final n = buildQuest(QuestKind.normal, at(Rank.b), f, lib);
        final rw = buildQuest(
          QuestKind.normal,
          at(Rank.b),
          f,
          lib,
          recoveryWeek: true,
        );
        final counts = <String, int>{};
        for (final s in n.sets) {
          counts[s.exerciseId] = (counts[s.exerciseId] ?? 0) + 1;
        }
        for (final e in counts.entries) {
          final got = rw.sets.where((s) => s.exerciseId == e.key).length;
          expect(got, (e.value * 0.6).ceil(), reason: e.key);
        }
      }
    });

    test('every normal quest <= 35 min, ids valid, equipment allowed', () {
      const allowed = {'bodyweight', 'db2', 'db5', 'db11'};
      final maxed = {
        for (final l in lib.ladders)
          l.id: LadderPosition(
            step: l.steps.length - 1,
            reps: l.timedAt(l.steps.length - 1) ? secondsCeil : 25,
            hitStreak: 0,
          ),
      };
      for (final r in Rank.values) {
        for (final p in [at(r), at(r).copyWith(ladders: maxed)]) {
          for (final f in Focus.values) {
            for (final rw in [false, true]) {
              final q = buildQuest(
                QuestKind.normal,
                p,
                f,
                lib,
                recoveryWeek: rw,
              );
              expect(
                estimateMinutes(q),
                lessThanOrEqualTo(35),
                reason: '$r $f',
              );
              expect(q.estimatedMinutes, estimateMinutes(q));
              expect(q.sets, isNotEmpty);
              for (final s in q.sets) {
                expect(allowed, contains(lib.byId(s.exerciseId).equipment));
              }
            }
          }
        }
      }
    });

    test('last set of each strength exercise is amrap; set[0] start tiny', () {
      for (final f in [Focus.push, Focus.legs, Focus.pull]) {
        final q = buildQuest(QuestKind.normal, at(Rank.c), f, lib);
        expect(q.sets.first.amrap, isFalse);
        final ids = q.sets.map((s) => s.exerciseId).toSet();
        for (final id in ids) {
          final lastIdx = q.sets.lastIndexWhere((s) => s.exerciseId == id);
          final cond = ladderOf(id) == 'conditioning';
          if (lastIdx != 0) expect(q.sets[lastIdx].amrap, !cond, reason: id);
        }
      }
      final legs = buildQuest(QuestKind.normal, base, Focus.legs, lib);
      expect(legs.sets.first.exerciseId, 'bodyweight_squat');
      expect(ladderOf(legs.sets.last.exerciseId), 'conditioning');
      final push = buildQuest(QuestKind.normal, base, Focus.push, lib);
      expect(ladderOf(push.sets.first.exerciseId), 'push');
    });

    test('no direct core work in any generated quest', () {
      for (final kind in [
        QuestKind.normal,
        QuestKind.fatigued,
        QuestKind.returnOfHunter,
        QuestKind.emergency,
        QuestKind.penalty,
      ]) {
        for (final f in [Focus.push, Focus.legs, Focus.pull]) {
          final q = buildQuest(kind, at(Rank.b), f, lib);
          for (final s in q.sets) {
            expect(ladderOf(s.exerciseId), isNot('core'), reason: '$kind $f');
            expect(s.exerciseId, isNot('plank'), reason: '$kind $f');
          }
        }
      }
    });

    test('defaults: push starts at knee_push_up with repFloor', () {
      final q = buildQuest(QuestKind.normal, base, Focus.push, lib);
      final s = q.sets.firstWhere((s) => s.exerciseId == 'knee_push_up');
      expect(s.targetReps, repFloor);
    });

    test('recovery focus endurance by rank', () {
      String main(Rank r) => buildQuest(
        QuestKind.normal,
        at(r),
        Focus.recovery,
        lib,
      ).sets.first.exerciseId;
      expect(main(Rank.e), 'brisk_walk');
      expect(main(Rank.a), 'brisk_walk');
      expect(main(Rank.s), 'interval_walk_run');
      expect(main(Rank.monarch), 'run');
      final q = buildQuest(QuestKind.normal, base, Focus.recovery, lib);
      expect(q.sets.map((s) => s.targetSeconds), [1680, 300]);
      expect(estimateMinutes(q), 33);
    });
  });

  group('special kinds', () {
    test('fatigued 9-14 min', () {
      for (final f in Focus.values) {
        final m = estimateMinutes(buildQuest(QuestKind.fatigued, base, f, lib));
        expect(m, inInclusiveRange(9, 14), reason: '$f');
      }
    });

    test('emergency 5-9 min uses current push step', () {
      final p = base.copyWith(
        ladders: {
          'push': const LadderPosition(step: 3, reps: 10, hitStreak: 0),
        },
      );
      final q = buildQuest(QuestKind.emergency, p, Focus.push, lib);
      expect(estimateMinutes(q), inInclusiveRange(5, 9));
      expect(q.sets.first.exerciseId, 'push_up');
      expect(q.sets.length, 9);
    });

    test('penalty 8-12 min with burpees', () {
      final q = buildQuest(QuestKind.penalty, base, Focus.push, lib);
      expect(estimateMinutes(q), inInclusiveRange(8, 12));
      expect(q.sets.where((s) => s.exerciseId == 'burpees').length, 4);
    });

    test('returnOfHunter: 1 set per exercise at floor', () {
      final p = base.copyWith(
        ladders: {
          'push': const LadderPosition(step: 3, reps: 15, hitStreak: 0),
        },
      );
      final q = buildQuest(QuestKind.returnOfHunter, p, Focus.push, lib);
      final ids = q.sets.map((s) => s.exerciseId).toList();
      expect(ids.toSet().length, ids.length);
      expect(
        q.sets.firstWhere((s) => s.exerciseId == 'push_up').targetReps,
        repFloor,
      );
      expect(q.sets.first.amrap, isFalse);
    });

    test('returnOfHunter has >= 3 distinct exercises at every rank/focus', () {
      for (final r in Rank.values) {
        for (final f in Focus.values) {
          final q = buildQuest(QuestKind.returnOfHunter, at(r), f, lib);
          expect(
            q.sets.map((s) => s.exerciseId).toSet().length,
            greaterThanOrEqualTo(3),
            reason: '$r $f',
          );
        }
      }
    });

    Map<String, LadderPosition> maxedLadders() => {
      for (final l in lib.ladders)
        l.id: LadderPosition(
          step: l.steps.length - 1,
          reps: l.timedAt(l.steps.length - 1)
              ? secondsCeil
              : repCeilFor(l.equipmentAt(l.steps.length - 1)),
          hitStreak: 0,
        ),
    };

    test('fatigued 9-14 min with maxed ladders', () {
      final p = base.copyWith(ladders: maxedLadders());
      for (final f in Focus.values) {
        final m = estimateMinutes(buildQuest(QuestKind.fatigued, p, f, lib));
        expect(m, inInclusiveRange(9, 14), reason: '$f');
      }
    });

    test('returnOfHunter <= 35 min with maxed ladders', () {
      final p = base.copyWith(ladders: maxedLadders());
      for (final f in Focus.values) {
        expect(
          estimateMinutes(buildQuest(QuestKind.returnOfHunter, p, f, lib)),
          lessThanOrEqualTo(35),
        );
      }
    });

    test('restAfter defaults and explicit values', () {
      const q = QuestPlan(
        kind: QuestKind.normal,
        focus: Focus.push,
        estimatedMinutes: 0,
        sets: [
          ExerciseSet(exerciseId: 'a', targetReps: 10),
          ExerciseSet(exerciseId: 'a', targetReps: 10, amrap: true),
          ExerciseSet(exerciseId: 'b', targetReps: 10),
          ExerciseSet(exerciseId: 'c', targetSeconds: 30),
          ExerciseSet(exerciseId: 'd', targetReps: 10, restSeconds: 45),
          ExerciseSet(exerciseId: 'e', targetReps: 10),
        ],
      );
      expect(restAfter(q, 0), 60);
      expect(restAfter(q, 1), 90);
      expect(restAfter(q, 2), 60);
      expect(restAfter(q, 3), 30);
      expect(restAfter(q, 4), 45);
      expect(restAfter(q, 5), 0);
    });

    test('estimate uses per-set rest between same-exercise sets', () {
      const q = QuestPlan(
        kind: QuestKind.normal,
        focus: Focus.recovery,
        estimatedMinutes: 0,
        sets: [
          ExerciseSet(exerciseId: 'a', targetSeconds: 60),
          ExerciseSet(exerciseId: 'a', targetSeconds: 60, restSeconds: 120),
          ExerciseSet(exerciseId: 'a', targetSeconds: 60),
        ],
      );
      // 180 work; rest after set 0 = 30 (timed default), after set 1 = 120.
      expect(estimateMinutes(q), ((180 + 30 + 120) / 60).ceil());
    });

    test('awakening is a short morning burner', () {
      const round = [
        ExerciseSet(exerciseId: 'jumping_jacks', targetSeconds: 30),
        ExerciseSet(exerciseId: 'high_knees', targetSeconds: 30),
        ExerciseSet(exerciseId: 'bodyweight_squat', targetReps: 15),
      ];
      for (final f in Focus.values) {
        final q = buildQuest(QuestKind.awakening, at(Rank.monarch), f, lib);
        expect(q.sets, [...round, ...round]);
        expect(q.estimatedMinutes, lessThanOrEqualTo(4));
      }
    });

    test('rankTrial/jobChange unimplemented', () {
      expect(
        () => buildQuest(QuestKind.rankTrial, base, Focus.push, lib),
        throwsUnimplementedError,
      );
      expect(
        () => buildQuest(QuestKind.jobChange, base, Focus.push, lib),
        throwsUnimplementedError,
      );
    });
  });
}
