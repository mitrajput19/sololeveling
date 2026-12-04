import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeNotifier implements SystemNotifier {
  final calls = <LocalDate>[];
  Set<LocalDate> lastCleared = {};
  @override
  Future<void> requestPermission() async {}
  @override
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
  }) async {
    calls.add(today);
    lastCleared = clearedDates;
  }
}

class FakeBrain implements SystemBrain {
  FakeBrain(this.directive, {this.verdictText});
  final SystemDirective? directive;
  final String? verdictText;
  int directiveCalls = 0;
  @override
  Future<SystemDirective?> dailyDirective(Map<String, dynamic> c) async {
    directiveCalls++;
    return directive;
  }

  @override
  Future<String?> verdict(Map<String, dynamic> c) async => verdictText;
}

class CountingRepository extends MemoryRepository {
  int playerWrites = 0;
  @override
  Future<void> savePlayer(PlayerState p) async {
    playerWrites++;
    await super.savePlayer(p);
  }
}

class FlakyRepository extends MemoryRepository {
  bool failNext = false;
  @override
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p) async {
    if (failNext) {
      failNext = false;
      throw Exception('write failed');
    }
    await super.saveDayAndPlayer(d, p);
  }
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });

  ProviderContainer make(
    MemoryRepository repo,
    FixedClock clock, [
    SystemNotifier? n,
    SystemBrain? brain,
  ]) {
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        notificationServiceProvider.overrideWithValue(n ?? FakeNotifier()),
        if (brain != null) systemBrainProvider.overrideWithValue(brain),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<GameView> view(ProviderContainer c) =>
      c.read(gameControllerProvider.future);
  GameController ctl(ProviderContainer c) =>
      c.read(gameControllerProvider.notifier);

  Future<void> logAll(ProviderContainer c) async {
    final q = (await view(c)).activeQuest!;
    for (var i = 0; i < q.sets.length; i++) {
      final s = q.sets[i];
      await ctl(c).logSet(
        i,
        reps: s.targetReps,
        seconds: s.targetReps == null ? s.targetSeconds : null,
      );
    }
  }

  // Thursday.
  final day1 = DateTime(2026, 11, 26, 10);

  PlayerState seeded({DateTime? created, int xp = 0}) =>
      PlayerState.initial(created ?? day1).copyWith(totalXp: xp);

  group('AI System', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('directive reshapes the unstarted quest once per day', () async {
      final repo = MemoryRepository();
      final brain = FakeBrain(
        const SystemDirective(
          brief: 'Your streak is noted.',
          repScale: 1.25,
          warnings: {'finalWarning': 'Last chance.'},
        ),
      );
      final n = _WarningNotifier();
      final c = make(repo, FixedClock(day1), n, brain);
      final before = (await view(c)).today.quest!;
      await settle();
      await ctl(c).refresh();
      await settle();
      final v = await view(c);
      expect(v.today.directive!.brief, 'Your streak is noted.');
      expect(v.today.quest, isNot(before));
      expect(brain.directiveCalls, 1);
      expect(n.lastWarnings, {'finalWarning': 'Last chance.'});
      final saved = (await repo.loadDays(from: v.today.date))[v.today.date]!;
      expect(saved.directive, v.today.directive);
    });

    test('null directive keeps the rule-based quest', () async {
      final c = make(
        MemoryRepository(),
        FixedClock(day1),
        null,
        FakeBrain(null),
      );
      final before = (await view(c)).today.quest;
      await settle();
      final v = await view(c);
      expect(v.today.directive, isNull);
      expect(v.today.quest, before);
    });

    test('verdict after finishing raises an event', () async {
      final c = make(
        MemoryRepository(),
        FixedClock(day1),
        null,
        FakeBrain(null, verdictText: 'Targets met. Barely.'),
      );
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      await settle();
      final v = await view(c);
      expect(v.today.directive!.verdict, 'Targets met. Barely.');
      expect(v.pendingEvents, contains('verdict'));
    });
  });

  test('fresh player gets normal push quest day 1', () async {
    final repo = MemoryRepository();
    final n = FakeNotifier();
    final c = make(repo, FixedClock(day1), n);
    final v = await view(c);
    expect(v.today.date, LocalDate(2026, 11, 26));
    expect(v.today.quest!.kind, QuestKind.normal);
    expect(v.today.quest!.focus, Focus.push);
    expect(v.activeQuest, isNull);
    expect(await repo.loadPlayer(), isNotNull);
    expect(n.calls, isNotEmpty);
  });

  test(
    'penalty zone blocks normal quest until penalty cleared, then fatigued allowed',
    () async {
      final repo = MemoryRepository()
        ..player = seeded(created: DateTime(2026, 11, 25, 9));
      final c = make(repo, FixedClock(day1));
      final v = await view(c);
      expect(v.player.todayStatus, TodayStatus.penaltyZone);
      expect(v.today.penaltyQuest!.kind, QuestKind.penalty);
      expect(v.pendingEvents, contains('penalty'));
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);
      await expectLater(
        ctl(c).startQuest(QuestKind.fatigued),
        throwsStateError,
      );
      await ctl(c).startQuest(QuestKind.penalty);
      await logAll(c);
      await ctl(c).finishQuest();
      expect((await view(c)).today.penaltyCleared, isTrue);
      await ctl(c).startQuest(QuestKind.fatigued);
      expect((await view(c)).activeQuest!.kind, QuestKind.fatigued);
    },
  );

  test('penalty finish does not clear the day', () async {
    final repo = MemoryRepository()
      ..player = seeded(created: DateTime(2026, 11, 25, 9));
    final c = make(repo, FixedClock(day1));
    final before = (await view(c)).player;
    await ctl(c).startQuest(QuestKind.penalty);
    await logAll(c);
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(v.today.outcome, isNull);
    expect(v.today.penaltyCleared, isTrue);
    expect(
      v.player.totalXp,
      before.totalXp + rewardXp(QuestKind.penalty, streak: 0),
    );
    expect(v.player.stats.vit, before.stats.vit + 1);
    expect(v.player.streak, before.streak);
    expect(v.player.totalClears, before.totalClears);
    expect(v.player.rotationIndex, before.rotationIndex);
    expect(v.activeQuest, isNull);
  });

  test('emergency only after 22:00', () async {
    final repo = MemoryRepository();
    final clock = FixedClock(DateTime(2026, 11, 26, 21, 59));
    final c = make(repo, clock);
    await view(c);
    await expectLater(ctl(c).startQuest(QuestKind.emergency), throwsStateError);
    clock.time = DateTime(2026, 11, 26, 22, 0);
    await ctl(c).startQuest(QuestKind.emergency);
    expect((await view(c)).activeQuest!.kind, QuestKind.emergency);
  });

  test(
    'finishing quest grants xp, stats, advances rotation and streak',
    () async {
      final repo = MemoryRepository();
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.today.outcome, DayOutcome.cleared);
      expect(v.player.totalXp, rewardXp(QuestKind.normal, streak: 0));
      expect(v.player.stats.str, 6);
      expect(v.player.rotationIndex, 1);
      expect(v.player.streak, 1);
      expect(v.player.totalClears, 1);
      expect(v.player.ladders, isNotEmpty);
      expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, DayOutcome.cleared);
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);
    },
  );

  test('level up adds 3 points and event', () async {
    final repo = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(2) - 50);
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(levelForXp(v.player.totalXp), 2);
    expect(v.player.unspentPoints, 3);
    expect(v.pendingEvents, contains('levelUp:2'));
    await ctl(c).allocatePoint(StatType.agi);
    final v2 = await view(c);
    expect(v2.player.unspentPoints, 2);
    expect(v2.player.stats.agi, 6);
  });

  test('allocatePoint requires unspent points', () async {
    final c = make(MemoryRepository(), FixedClock(day1));
    await view(c);
    await expectLater(ctl(c).allocatePoint(StatType.str), throwsStateError);
  });

  test('in-progress quest survives reload', () async {
    final repo = MemoryRepository();
    final clock = FixedClock(day1);
    final c1 = make(repo, clock);
    await view(c1);
    await ctl(c1).startQuest(QuestKind.normal);
    await ctl(c1).logSet(0, reps: 9);
    await ctl(c1).logSet(1, reps: 7);
    final c2 = make(repo, clock);
    final v = await view(c2);
    expect(v.activeQuest, isNotNull);
    expect(v.activeQuest!.sets[0].loggedReps, 9);
    expect(v.activeQuest!.sets[1].loggedReps, 7);
  });

  test('applyRollover twice', () async {
    final repo = MemoryRepository()
      ..player = seeded(created: DateTime(2026, 11, 20, 9), xp: 500);
    final c = make(repo, FixedClock(day1));
    final xp1 = (await view(c)).player.totalXp;
    expect(xp1, lessThan(500));
    await ctl(c).refresh();
    expect((await view(c)).player.totalXp, xp1);
    final c2 = make(repo, FixedClock(day1));
    expect((await view(c2)).player.totalXp, xp1);
  });

  test('finish at 00:30 after 23:50 start credits previous day', () async {
    final repo = MemoryRepository();
    final clock = FixedClock(DateTime(2026, 11, 26, 23, 50));
    final c = make(repo, clock);
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    clock.time = DateTime(2026, 11, 27, 0, 30);
    await ctl(c).finishQuest();
    expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, DayOutcome.cleared);
    expect(repo.days[LocalDate(2026, 11, 27)], isNull);
  });

  test(
    'quest at 00:40 credits previous game day and refresh at 00:30 does not mark yesterday missed',
    () async {
      final repo = MemoryRepository()
        ..player = seeded(
          created: DateTime(2026, 11, 25, 9),
        ).copyWith(streak: 1, totalClears: 1)
        ..days[LocalDate(2026, 11, 25)] = DayRecord(
          date: LocalDate(2026, 11, 25),
          outcome: DayOutcome.cleared,
          timeZone: 'UTC',
        );
      final clock = FixedClock(DateTime(2026, 11, 27, 0, 30));
      final c = make(repo, clock);
      final v = await view(c);
      expect(v.today.date, LocalDate(2026, 11, 26));
      expect(v.player.todayStatus, TodayStatus.normal);
      expect(v.player.streak, 1);
      expect(v.pendingEvents, isEmpty);
      expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, isNull);
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      clock.time = DateTime(2026, 11, 27, 0, 40);
      await ctl(c).finishQuest();
      expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, DayOutcome.cleared);
      expect(repo.days[LocalDate(2026, 11, 27)], isNull);
      // Next morning the cleared day closes without a miss.
      clock.time = DateTime(2026, 11, 27, 10);
      await ctl(c).refresh();
      final v2 = await view(c);
      expect(v2.player.todayStatus, TodayStatus.normal);
      expect(v2.player.streak, 2);
    },
  );

  test('rank trial blocked before trialRetryAfter', () async {
    final repo = MemoryRepository()
      ..player = seeded(
        xp: cumulativeXpForLevel(10),
      ).copyWith(trialRetryAfter: LocalDate(2026, 11, 27));
    final clock = FixedClock(day1);
    final c = make(repo, clock);
    await view(c);
    await expectLater(ctl(c).startQuest(QuestKind.rankTrial), throwsStateError);
    // On the retry date itself the trial opens.
    final repo2 = MemoryRepository()
      ..player = seeded(
        xp: cumulativeXpForLevel(10),
      ).copyWith(trialRetryAfter: LocalDate(2026, 11, 26));
    final c2 = make(repo2, clock);
    await view(c2);
    await ctl(c2).startQuest(QuestKind.rankTrial);
    expect((await view(c2)).activeQuest!.kind, QuestKind.rankTrial);
  });

  test('rank trial pass promotes and counts as a clear', () async {
    final repo = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(10));
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.rankTrial);
    final q = (await view(c)).activeQuest!;
    for (var i = 0; i < q.sets.length; i++) {
      final id = q.sets[i].exerciseId;
      if (id == 'bodyweight_squat') {
        await ctl(c).logSet(i, reps: 45);
      } else if (id == 'plank') {
        await ctl(c).logSet(i, seconds: 50);
      } else {
        await ctl(c).logSet(i, reps: 12);
      }
    }
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(v.player.rank, Rank.d);
    expect(v.today.outcome, DayOutcome.cleared);
    expect(v.player.totalClears, 1);
    expect(v.player.rotationIndex, 0);
  });

  test('rank trial fail sets retry and still counts as a clear', () async {
    final repo = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(10));
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.rankTrial);
    await ctl(c).logSet(0, reps: 3);
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(v.player.rank, Rank.e);
    expect(v.player.trialRetryAfter, LocalDate(2026, 11, 29));
    expect(v.today.outcome, DayOutcome.cleared);
  });

  test('awakening and rest check-in once per day', () async {
    final repo = MemoryRepository();
    final clock = FixedClock(day1);
    final c = make(repo, clock);
    await view(c);
    await ctl(c).completeAwakening();
    await expectLater(ctl(c).completeAwakening(), throwsStateError);
    await expectLater(ctl(c).restCheckIn(), throwsStateError);
    clock.time = DateTime(2026, 11, 27, 0, 15);
    await ctl(c).restCheckIn();
    final v = await view(c);
    expect(v.today.date, LocalDate(2026, 11, 26));
    expect(v.player.totalXp, 20);
    expect(v.player.stats.sen, 6);
    expect(v.player.stats.vit, 6);
    await expectLater(ctl(c).restCheckIn(), throwsStateError);
  });

  test('finish at 01:05 after 23:50 start credits the new game day', () async {
    final repo = MemoryRepository();
    final clock = FixedClock(DateTime(2026, 11, 26, 23, 50));
    final c = make(repo, clock);
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    clock.time = DateTime(2026, 11, 27, 1, 5);
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(v.today.date, LocalDate(2026, 11, 27));
    expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, DayOutcome.missed);
    expect(repo.days[LocalDate(2026, 11, 27)]!.outcome, DayOutcome.cleared);
    expect(v.player.todayStatus, TodayStatus.penaltyZone);
    expect(v.player.totalClears, 1);
    expect(v.today.startedAt, isNull);
    // The new day's penalty is still owed and can be cleared.
    await ctl(c).startQuest(QuestKind.penalty);
    expect((await view(c)).activeQuest!.kind, QuestKind.penalty);
    await logAll(c);
    await ctl(c).finishQuest();
    final v2 = await view(c);
    expect(v2.today.penaltyCleared, isTrue);
    expect(v2.today.outcome, DayOutcome.cleared);
    expect(v2.player.totalClears, 1);
    // Next day closes 27 as cleared, so the chain ends.
    clock.time = DateTime(2026, 11, 28, 10);
    await ctl(c).refresh();
    expect((await view(c)).player.todayStatus, TodayStatus.normal);
  });

  test('finishing with zero logged sets throws (trials allowed)', () async {
    final repo = MemoryRepository()
      ..player = seeded(created: DateTime(2026, 11, 25, 9));
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.penalty);
    await expectLater(ctl(c).finishQuest(), throwsStateError);

    final repo2 = MemoryRepository();
    final c2 = make(repo2, FixedClock(day1));
    await view(c2);
    await ctl(c2).startQuest(QuestKind.normal);
    await expectLater(ctl(c2).finishQuest(), throwsStateError);
    expect((await view(c2)).today.outcome, isNull);

    final repo3 = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(10));
    final c3 = make(repo3, FixedClock(day1));
    await view(c3);
    await ctl(c3).startQuest(QuestKind.rankTrial);
    await ctl(c3).finishQuest();
    expect((await view(c3)).player.trialRetryAfter, LocalDate(2026, 11, 29));
  });

  test('failed write leaves state unchanged and retry rewards once', () async {
    final repo = FlakyRepository();
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    repo.failNext = true;
    await expectLater(ctl(c).finishQuest(), throwsException);
    var v = await view(c);
    expect(v.player.totalXp, 0);
    expect(v.today.outcome, isNull);
    expect(repo.player!.totalXp, 0);
    await ctl(c).finishQuest();
    await ctl(c).finishQuest(); // repeated finish is a no-op
    v = await view(c);
    expect(v.player.totalXp, rewardXp(QuestKind.normal, streak: 0));
    expect(v.player.totalClears, 1);
    expect(repo.player!.totalClears, 1);
  });

  test('rankTrialAvailable fires only on the transition', () async {
    final repo = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(10));
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    await ctl(c).finishQuest();
    expect(
      (await view(c)).pendingEvents.where((e) => e.startsWith('rankTrial')),
      isEmpty,
    );

    final repo2 = MemoryRepository()
      ..player = seeded(xp: cumulativeXpForLevel(10) - 50);
    final c2 = make(repo2, FixedClock(day1));
    await view(c2);
    await ctl(c2).startQuest(QuestKind.normal);
    await logAll(c2);
    await ctl(c2).finishQuest();
    expect((await view(c2)).pendingEvents, contains('rankTrialAvailable:d'));
  });

  test('load does not rewrite an unchanged player', () async {
    final repo = CountingRepository();
    final c = make(repo, FixedClock(day1));
    await view(c);
    expect(repo.playerWrites, 1); // initial player only
    repo.playerWrites = 0;
    final c2 = make(repo, FixedClock(day1.add(const Duration(hours: 2))));
    await view(c2);
    expect(repo.playerWrites, 0);
    await ctl(c2).refresh();
    expect(repo.playerWrites, 0);
  });

  test(
    'logSet after the game day rolled over never writes the old day',
    () async {
      final repo = MemoryRepository();
      final clock = FixedClock(day1);
      final c = make(repo, clock);
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 5);
      final oldDay = repo.days[LocalDate(2026, 11, 26)]!;
      clock.time = DateTime(2026, 11, 27, 10);
      await expectLater(ctl(c).logSet(1, reps: 5), throwsStateError);
      expect(
        repo.days[LocalDate(2026, 11, 26)]!.quest!.sets[1].loggedReps,
        oldDay.quest!.sets[1].loggedReps,
      );
      expect((await view(c)).today.date, LocalDate(2026, 11, 27));
    },
  );

  test('owed penalty keeps today out of clearedDates', () async {
    final repo = MemoryRepository();
    final n = FakeNotifier();
    final clock = FixedClock(DateTime(2026, 11, 26, 23, 50));
    final c = make(repo, clock, n);
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    clock.time = DateTime(2026, 11, 27, 1, 5);
    await ctl(c).finishQuest(); // carried-over clear; penalty still owed
    final today = LocalDate(2026, 11, 27);
    expect((await view(c)).today.outcome, DayOutcome.cleared);
    expect(n.lastCleared, isNot(contains(today)));
    await ctl(c).startQuest(QuestKind.penalty);
    await logAll(c);
    await ctl(c).finishQuest();
    expect(n.lastCleared, contains(today));
  });

  test('concurrent finishQuest applies the reward once', () async {
    final repo = MemoryRepository();
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    final before = (await view(c)).player;
    await Future.wait([ctl(c).finishQuest(), ctl(c).finishQuest()]);
    final v = await view(c);
    expect(v.player.totalClears, before.totalClears + 1);
    expect(v.player.streak, before.streak + 1);
    expect(
      v.player.totalXp,
      before.totalXp + rewardXp(QuestKind.normal, streak: before.streak),
    );
  });
}

class _WarningNotifier extends FakeNotifier {
  Map<String, String> lastWarnings = const {};
  @override
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
  }) async {
    lastWarnings = todayWarnings;
    await super.reschedule(today: today, clearedDates: clearedDates);
  }
}
