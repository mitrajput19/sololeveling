import 'dart:convert';
import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

AssessmentResult res(
  LocalDate d,
  Rank after, {
  int push = 10,
  int g = 10,
  bool? passed,
}) => AssessmentResult(
  date: d,
  pushUps: push,
  gobletSquats: g,
  burpees3min: 20,
  sen: .5,
  rankAfter: after,
  passed: passed ?? after != Rank.e,
);

DayRecord day(LocalDate d, DayOutcome? o) =>
    DayRecord(date: d, outcome: o, timeZone: 'UTC');

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  const today = LocalDate(2026, 12, 23);

  group('standards', () {
    test('table is verbatim', () {
      expect(rankStandards[Rank.d]!.pushUps, 15);
      expect(rankStandards[Rank.c]!.gobletSquats, 30);
      expect(rankStandards[Rank.b]!.burpees3min, 50);
      expect(rankStandards[Rank.a]!.sen, .90);
      expect(rankStandards[Rank.s]!.burpees3min, 70);
      expect(rankStandards[Rank.national]!.sen, .95);
      expect(rankStandards[Rank.monarch]!.pushUps, 75);
      expect(rankStandards[Rank.e], isNull);
    });
  });

  group('promotedRank', () {
    test('needs every standard', () {
      expect(
        promotedRank(
          Rank.e,
          pushUps: 19,
          gobletSquats: 15,
          burpees3min: 27,
          sen: .86,
        ),
        Rank.e,
      );
    });
    test('can jump ranks', () {
      expect(
        promotedRank(
          Rank.e,
          pushUps: 26,
          gobletSquats: 31,
          burpees3min: 41,
          sen: .81,
        ),
        Rank.c,
      );
    });
    test('never demotes', () {
      expect(
        promotedRank(
          Rank.c,
          pushUps: 10,
          gobletSquats: 10,
          burpees3min: 10,
          sen: .1,
        ),
        Rank.c,
      );
    });
  });

  group('nextAssessmentDue', () {
    test('none -> today', () {
      expect(nextAssessmentDue([], today), today);
    });
    test('passed -> +14', () {
      final d = today.addDays(-3);
      expect(nextAssessmentDue([res(d, Rank.d)], today), d.addDays(14));
    });
    test('failed -> +7', () {
      final d = today.addDays(-3);
      expect(nextAssessmentDue([res(d, Rank.e)], today), d.addDays(7));
    });
    test('uses the stored passed flag', () {
      final a = today.addDays(-20);
      final b = today.addDays(-6);
      expect(
        nextAssessmentDue([
          res(a, Rank.d),
          res(b, Rank.d, passed: false),
        ], today),
        b.addDays(7),
      );
      expect(
        nextAssessmentDue([res(a, Rank.e, passed: true)], today),
        a.addDays(14),
      );
    });
  });

  group('senScore', () {
    test('10 cleared, 2 excused, 2 missed -> 12/14', () {
      final days = <LocalDate, DayRecord>{};
      for (var i = 1; i <= 14; i++) {
        final d = today.addDays(-i);
        days[d] = day(
          d,
          i <= 10
              ? DayOutcome.cleared
              : i <= 12
              ? DayOutcome.excused
              : DayOutcome.missed,
        );
      }
      days[today] = day(today, DayOutcome.missed); // today excluded
      expect(
        senScore(days, today: today, createdAt: today.addDays(-100)),
        closeTo(12 / 14, 1e-9),
      );
    });
    test('reduced and fatigued clears count', () {
      final days = {
        today.addDays(-1): day(today.addDays(-1), DayOutcome.clearedFatigued),
        today.addDays(-2): day(today.addDays(-2), DayOutcome.clearedEmergency),
      };
      expect(senScore(days, today: today, createdAt: today.addDays(-2)), 1.0);
    });
    test('window starts at createdAt', () {
      final days = {
        for (var i = 1; i <= 5; i++)
          today.addDays(-i): day(today.addDays(-i), DayOutcome.cleared),
      };
      expect(senScore(days, today: today, createdAt: today.addDays(-5)), 1.0);
    });
    test('no closed days -> 0', () {
      expect(senScore({}, today: today, createdAt: today), 0);
    });
  });

  group('weakestLink', () {
    test('largest percentage gap wins', () {
      final r = res(today, Rank.e, push: 12, g: 5); // vs D: 15/20/30
      final w = weakestLink(
        AssessmentResult(
          date: today,
          pushUps: 12,
          gobletSquats: 15,
          burpees3min: 27,
          sen: .8,
          rankAfter: Rank.e,
          passed: false,
        ),
        Rank.e,
      )!;
      expect(w.test, 'gobletSquats');
      expect(w.current, 15);
      expect(w.target, 20);
      expect(r.pushUps, 12);
    });
    test('ties go to push-ups, then goblet, then burpees', () {
      // D standards 15/20/30: each 50% done.
      AssessmentResult half(int p, int g, int b) => AssessmentResult(
        date: today,
        pushUps: p,
        gobletSquats: g,
        burpees3min: b,
        sen: .8,
        rankAfter: Rank.e,
        passed: false,
      );
      expect(weakestLink(half(0, 0, 0), Rank.e)!.test, 'pushUps');
      expect(weakestLink(half(15, 0, 0), Rank.e)!.test, 'gobletSquats');
      expect(weakestLink(half(15, 20, 0), Rank.e)!.test, 'burpees3min');
    });
    test('null at monarch', () {
      expect(weakestLink(res(today, Rank.monarch), Rank.monarch), isNull);
    });
  });

  group('buildAssessment / scoreAssessment', () {
    test('three sets, no core, burpees timed 180s', () {
      final q = buildAssessment(lib);
      expect(q.kind, QuestKind.assessment);
      expect(q.sets.map((s) => s.exerciseId), [
        'push_up',
        'goblet_squat_25lb',
        'burpees',
      ]);
      expect(q.sets[2].targetSeconds, 180);
      expect(isTimedCount(q.sets[2]), isTrue);
      expect(isTimedCount(q.sets[0]), isFalse);
      expect(q.sets.every((s) => s.amrap), isTrue);
    });

    test('score reads logged reps and promotes', () {
      final q = buildAssessment(lib);
      final done = q.copyWith(
        sets: [
          q.sets[0].copyWith(loggedReps: 26),
          q.sets[1].copyWith(loggedReps: 31),
          q.sets[2].copyWith(loggedReps: 41),
        ],
      );
      final r = scoreAssessment(
        done,
        date: today,
        sen: .81,
        waistCm: 90,
        avgSteps: 6000,
        current: Rank.e,
      );
      expect(r.pushUps, 26);
      expect(r.gobletSquats, 31);
      expect(r.burpees3min, 41);
      expect(r.kneePushUps, isNull);
      expect(r.waistCm, 90);
      expect(r.avgSteps, 6000);
      expect(r.rankAfter, Rank.c);
      expect(r.passed, isTrue);
    });

    test('knee push-ups are recorded separately', () {
      final q = buildAssessment(lib);
      final done = q.copyWith(
        sets: [
          const ExerciseSet(exerciseId: 'knee_push_up', loggedReps: 14),
          q.sets[1].copyWith(loggedReps: 5),
          q.sets[2].copyWith(loggedReps: 5),
        ],
      );
      final r = scoreAssessment(done, date: today, sen: 1, current: Rank.e);
      expect(r.pushUps, 0);
      expect(r.kneePushUps, 14);
      expect(r.passed, isFalse);
      expect(nextAssessmentDue([r], today), today.addDays(7));
    });
  });

  group('json', () {
    test('AssessmentResult round trips', () {
      final r = AssessmentResult(
        date: today,
        pushUps: 12,
        kneePushUps: 3,
        gobletSquats: 14,
        burpees3min: 22,
        sen: .86,
        waistCm: 91.5,
        avgSteps: 6800,
        rankAfter: Rank.d,
        passed: true,
      );
      expect(AssessmentResult.fromJson(jsonDecode(jsonEncode(r.toJson()))), r);
    });

    test('player stores assessments and ignores retired trial fields', () {
      final p = PlayerState.initial(
        DateTime(2026, 1, 1),
      ).copyWith(assessments: [res(today, Rank.d)]);
      final j = jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>;
      j['trialRetryAfter'] = '2026-12-01';
      j['jobChangeDone'] = true;
      expect(PlayerState.fromJson(j), p);
      j.remove('assessments');
      expect(PlayerState.fromJson(j).assessments, isEmpty);
    });

    test('old day with a rankTrial quest still loads', () {
      final d = DayRecord.fromJson({
        'date': '2026-11-01',
        'timeZone': 'UTC',
        'quest': {
          'kind': 'rankTrial',
          'focus': 'push',
          'sets': <dynamic>[],
          'estimatedMinutes': 10,
        },
      });
      expect(d.quest!.kind, QuestKind.rankTrial);
    });
  });
}
