import 'dart:async';
import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/day_paths.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/domain/system_record.dart';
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
  Future<void> scheduleRestEnd(Duration inDuration) async {}
  @override
  Future<void> cancelRestEnd() async {}
  @override
  Future<void> scheduleWaterReminders(List<DateTime> at) async {}
  LocalDate? lastHeavy;
  bool lastWalkInProgress = false;
  Set<LocalDate> lastNoWalk = const {};
  String? lastLeft;
  @override
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
    LocalDate? heavyDay,
    bool ordersReady = true,
    bool walkInProgress = false,
    Set<LocalDate> noWalkDates = const {},
    String? leftToday,
  }) async {
    calls.add(today);
    lastCleared = clearedDates;
    lastHeavy = heavyDay;
    lastWalkInProgress = walkInProgress;
    lastNoWalk = noWalkDates;
    lastLeft = leftToday;
  }
}

class FakeBrain extends NoopSystemBrain {
  FakeBrain(
    this.orders, {
    this.verdictText,
    this.verdictGate,
    this.appealReply,
    this.appealGate,
  });
  final Completer<void>? appealGate, verdictGate;
  final DailyOrders? orders;
  final AppealReply? appealReply;
  final appealContexts = <Map<String, dynamic>>[];
  final orderContexts = <Map<String, dynamic>>[];
  final String? verdictText;
  int orderCalls = 0;
  @override
  bool get enabled => true;
  @override
  Future<DailyOrders?> dailyOrders(
    Map<String, dynamic> c, {
    SystemLookup? lookup,
  }) async {
    orderCalls++;
    orderContexts.add(c);
    return orders;
  }

  @override
  Future<String?> verdict(Map<String, dynamic> c) async {
    await verdictGate?.future;
    return verdictText;
  }

  @override
  Future<AppealReply?> appeal(
    Map<String, dynamic> c, {
    SystemLookup? lookup,
  }) async {
    appealContexts.add(c);
    await appealGate?.future;
    return appealReply;
  }

  @override
  Future<FuelReply?> fuel(
    Map<String, dynamic> c, {
    SystemLookup? lookup,
  }) async => null;
}

class FakeHealth extends NoHealthSource {
  FakeHealth(this.days, {this.stepsSince});
  final Map<LocalDate, HealthDay> days;

  /// Steps counted from any start up to now; read when asked.
  int Function(DateTime from, DateTime to)? stepsSince;
  int requests = 0;
  @override
  Future<int?> stepsBetween(DateTime from, DateTime to) async =>
      stepsSince?.call(from, to);
  @override
  Future<bool> requestAccess() async {
    requests++;
    return true;
  }

  @override
  Future<HealthDay?> day(LocalDate d) async => days[d];
}

class HungHealth extends NoHealthSource {
  @override
  Future<int?> stepsBetween(DateTime from, DateTime to) =>
      Completer<int?>().future;
  @override
  Future<bool> requestAccess() async => true;
  @override
  Future<HealthDay?> day(LocalDate d) => Completer<HealthDay?>().future;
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
    HealthSource? health,
  ]) {
    final c = ProviderContainer(
      overrides: [
        if (health != null) healthSourceProvider.overrideWithValue(health),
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

  /// A player whose assessment is not due for 14 days, so ordinary quests
  /// are the day's quest.
  PlayerState seeded({DateTime? created, int xp = 0, bool assessed = true}) {
    final made = created ?? day1;
    return PlayerState.initial(made).copyWith(
      totalXp: xp,
      assessments: assessed
          ? [
              AssessmentResult(
                date: gameDay(made),
                pushUps: 10,
                gobletSquats: 10,
                burpees3min: 10,
                sen: 0,
                rankAfter: Rank.e,
                passed: true,
              ),
            ]
          : const [],
    );
  }

  /// A repository holding an already-assessed player (no assessment due).
  MemoryRepository assessedRepo() => MemoryRepository()..player = seeded();

  group('AI System', () {
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    final aiQuest = {
      'sets': [
        {'name': 'Push-Up', 'cue': 'Tight body.', 'reps': 15},
        {'name': 'Crunch', 'reps': 30}, // core: must be dropped
        {'name': 'Goblet Squat (25 lb)', 'reps': 12},
        for (var i = 0; i < 4; i++) {'name': 'Lunge', 'reps': 10},
        for (var i = 0; i < 2; i++) {'name': 'Row', 'reps': 10},
        for (var i = 0; i < 2; i++) {'name': 'Dip', 'reps': 10},
      ],
      'minutes': 20,
      'xp': 77,
      'stats': {'str': 2, 'agi': 1}, // ignored
    };

    test('AI quest replaces the unstarted quest; core sets dropped', () async {
      final repo = assessedRepo();
      final n = _WarningNotifier();
      final brain = FakeBrain(
        DailyOrders(
          directive: const SystemDirective(
            brief: 'Your streak is noted.',
            warnings: {'finalWarning': 'Last chance.'},
          ),
          quest: aiQuest,
        ),
      );
      final c = make(repo, FixedClock(day1), n, brain);
      await view(c);
      await settle();
      final v = await view(c);
      expect(v.awaitingSystem, isFalse);
      expect(v.today.directive!.brief, 'Your streak is noted.');
      final names = v.today.quest!.sets.map((s) => s.name).toList();
      expect(names.length, 10);
      expect(names.take(2), ['Push-Up', 'Goblet Squat (25 lb)']);
      expect(names, isNot(contains('Crunch')));
      expect(v.today.quest!.xp, 77);
      expect(n.lastWarnings, {'finalWarning': 'Last chance.'});
      final saved = (await repo.loadDays(from: v.today.date))[v.today.date]!;
      expect(saved.quest, v.today.quest);
    });

    test('finishing an AI quest pays the AI reward', () async {
      final repo = assessedRepo();
      final c = make(
        repo,
        FixedClock(day1),
        null,
        FakeBrain(
          DailyOrders(directive: const SystemDirective(), quest: aiQuest),
        ),
      );
      await view(c);
      await settle();
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      final p = (await view(c)).player;
      expect(p.totalXp, 77);
      expect(p.stats, const Stats(str: 5, agi: 5, vit: 5, sen: 5));
      expect(p.unspentPoints, 0);
    });

    test('silent System: quest waits until 20:30, then fallback', () async {
      final clock = FixedClock(day1); // 10:00
      final brain = FakeBrain(null);
      final c = make(assessedRepo(), clock, null, brain);
      final fallback = (await view(c)).today.quest;
      await settle();
      expect((await view(c)).awaitingSystem, isTrue);
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);
      clock.time = DateTime(2026, 11, 26, 20, 30);
      await ctl(c).refresh();
      await settle();
      final v = await view(c);
      expect(v.awaitingSystem, isFalse);
      await ctl(c).startQuest(QuestKind.normal);
      expect((await view(c)).activeQuest!.sets, fallback!.sets);
    });

    test('quest over 90 minutes is refused', () async {
      final long = {
        'sets': [
          {'name': 'Run', 'seconds': 3600},
          {'name': 'Walk', 'seconds': 3600},
        ],
        'minutes': 120,
        'xp': 10,
      };
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        FakeBrain(DailyOrders(directive: const SystemDirective(), quest: long)),
      );
      final before = (await view(c)).today.quest;
      await settle();
      expect((await view(c)).today.quest, before);
    });

    test('muscles reach the System, and its tags are saved', () async {
      final repo = assessedRepo();
      final sets = [
        for (final s in aiQuest['sets']! as List)
          {
            ...s as Map,
            'muscles': {'main': 'back'},
          },
      ];
      final brain = FakeBrain(
        DailyOrders(
          directive: const SystemDirective(),
          quest: {...aiQuest, 'sets': sets},
        ),
      );
      final c = make(repo, FixedClock(day1), null, brain);
      await view(c);
      await settle();
      final m = brain.orderContexts.single['muscles'] as Map;
      expect((m['perMuscle'] as Map).keys, hasLength(8));
      final saved = DayRecord.fromJson(repo.days.values.last.toJson());
      expect(saved.quest!.sets.first.tag?.main, Muscle.back);
    });

    test('logging does not wait for the verdict', () async {
      final gate = Completer<void>();
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        FakeBrain(
          DailyOrders(directive: const SystemDirective(), quest: aiQuest),
          verdictText: 'Seen.',
          verdictGate: gate,
        ),
      );
      await view(c);
      await settle();
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      await settle();
      await ctl(c)
          .addWater(const WaterContainer('Glass', 300))
          .timeout(const Duration(seconds: 1));
      gate.complete();
      await settle();
      final v = await view(c);
      expect(v.today.water, hasLength(1));
      expect(v.today.directive!.verdict, 'Seen.');
    });

    test('verdict after finishing raises an event', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        FakeBrain(
          DailyOrders(directive: const SystemDirective(), quest: aiQuest),
          verdictText: 'Targets met. Barely.',
        ),
      );
      await view(c);
      await settle();
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      await settle();
      final v = await view(c);
      expect(v.today.directive!.verdict, 'Targets met. Barely.');
      expect(v.pendingEvents, contains('verdict'));
    });
  });

  test('assessed player gets normal push quest day 1', () async {
    final repo = assessedRepo();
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
      final repo = assessedRepo()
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
    final repo = assessedRepo()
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
    expect(v.player.stats, before.stats);
    expect(v.player.streak, before.streak);
    expect(v.player.totalClears, before.totalClears);
    expect(v.player.rotationIndex, before.rotationIndex);
    expect(v.activeQuest, isNull);
  });

  test('emergency only after 22:00', () async {
    final repo = assessedRepo();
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
      final repo = assessedRepo();
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.today.outcome, DayOutcome.cleared);
      expect(v.player.totalXp, rewardXp(QuestKind.normal, streak: 0));
      expect(v.player.stats, const Stats(str: 5, agi: 5, vit: 5, sen: 5));
      expect(v.player.unspentPoints, 0);
      expect(v.player.rotationIndex, 1);
      expect(v.player.streak, 1);
      expect(v.player.totalClears, 1);
      expect(v.player.ladders, isNotEmpty);
      expect(repo.days[LocalDate(2026, 11, 26)]!.outcome, DayOutcome.cleared);
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);
    },
  );

  test('level up gives an event but no stat points', () async {
    final repo = assessedRepo()
      ..player = seeded(xp: cumulativeXpForLevel(2) - 50);
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await logAll(c);
    await ctl(c).finishQuest();
    final v = await view(c);
    expect(levelForXp(v.player.totalXp), 2);
    expect(v.player.unspentPoints, 0);
    expect(v.player.stats, const Stats(str: 5, agi: 5, vit: 5, sen: 5));
    expect(v.pendingEvents, contains('levelUp:2'));
  });

  test('in-progress quest survives reload', () async {
    final repo = assessedRepo();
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

  test(
    'logging a set refreshes the evening reminder\'s what-is-left',
    () async {
      final repo = assessedRepo();
      final n = FakeNotifier();
      final c = make(repo, FixedClock(day1), n);
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 9);
      await Future<void>.delayed(Duration.zero);
      expect(
        n.lastLeft,
        matches(RegExp(r'^\d+ sets? remains?\. About \d+ min\.$')),
      );
    },
  );

  test('set timing: start/finish/rest are logged and persisted', () async {
    final repo = assessedRepo();
    final clock = FixedClock(DateTime(day1.year, day1.month, day1.day, 10));
    final c = make(repo, clock);
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await ctl(c).startSet(0);
    clock.time = clock.time.add(const Duration(seconds: 40));
    await ctl(c).logSet(0, reps: 9);
    clock.time = clock.time.add(const Duration(seconds: 60));
    await ctl(c).startSet(1);
    var v = await view(c);
    var s = v.activeQuest!.sets;
    expect(s[0].durationSeconds, 40);
    expect(s[0].restTakenSeconds, isNull);
    expect(s[1].restTakenSeconds, 60);
    v = await view(make(repo, clock));
    s = v.activeQuest!.sets;
    expect(s[0].startedAt, DateTime(day1.year, day1.month, day1.day, 10));
    expect(s[0].finishedAt, isNotNull);
    expect(s[1].restTakenSeconds, 60);
  });

  test(
    'logSet without startSet still stamps finishedAt and startedAt',
    () async {
      final c = make(assessedRepo(), FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 5);
      final s = (await view(c)).activeQuest!.sets[0];
      expect(s.finishedAt, day1);
      expect(s.startedAt, day1);
    },
  );

  test('re-logging and re-starting keep the first timing', () async {
    final clock = FixedClock(DateTime(day1.year, day1.month, day1.day, 10));
    final c = make(assessedRepo(), clock);
    await view(c);
    await ctl(c).startQuest(QuestKind.normal);
    await ctl(c).startSet(0);
    clock.time = clock.time.add(const Duration(seconds: 30));
    await ctl(c).logSet(0, reps: 8);
    final t1 = clock.time;
    clock.time = clock.time.add(const Duration(seconds: 20));
    await ctl(c).logSet(0, reps: 9);
    await ctl(c).startSet(0); // done: no-op
    var s = (await view(c)).activeQuest!.sets;
    expect(s[0].loggedReps, 9);
    expect(s[0].finishedAt, t1);
    expect(s[0].durationSeconds, 30);
    await ctl(c).startSet(1);
    final st = clock.time;
    clock.time = clock.time.add(const Duration(seconds: 15));
    await ctl(c).startSet(1); // already started: no-op
    s = (await view(c)).activeQuest!.sets;
    expect(s[1].startedAt, st);
    expect(s[1].restTakenSeconds, 20);
  });

  test('applyRollover twice', () async {
    final repo = assessedRepo()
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
    final repo = assessedRepo();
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
      final repo = assessedRepo()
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

  test('rest check-in once per day', () async {
    final repo = assessedRepo();
    final clock = FixedClock(day1);
    final c = make(repo, clock);
    await view(c);
    await expectLater(ctl(c).restCheckIn(), throwsStateError);
    clock.time = DateTime(2026, 11, 27, 0, 15);
    await ctl(c).restCheckIn();
    final v = await view(c);
    expect(v.today.date, LocalDate(2026, 11, 26));
    expect(v.player.totalXp, 10);
    expect(v.player.stats, const Stats(str: 5, agi: 5, vit: 5, sen: 5));
    await expectLater(ctl(c).restCheckIn(), throwsStateError);
  });

  test('finish at 01:05 after 23:50 start credits the new game day', () async {
    final repo = assessedRepo();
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

  test('finishing with zero logged sets throws', () async {
    final repo = assessedRepo()
      ..player = seeded(created: DateTime(2026, 11, 25, 9));
    final c = make(repo, FixedClock(day1));
    await view(c);
    await ctl(c).startQuest(QuestKind.penalty);
    await expectLater(ctl(c).finishQuest(), throwsStateError);

    final repo2 = assessedRepo();
    final c2 = make(repo2, FixedClock(day1));
    await view(c2);
    await ctl(c2).startQuest(QuestKind.normal);
    await expectLater(ctl(c2).finishQuest(), throwsStateError);
    expect((await view(c2)).today.outcome, isNull);
  });

  test('failed write leaves state unchanged and retry rewards once', () async {
    final repo = (FlakyRepository()..player = seeded());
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
      final repo = assessedRepo();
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
    final repo = assessedRepo();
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
    final repo = assessedRepo();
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

  group('exercise records', () {
    QuestPlan pushQuest() => const QuestPlan(
      kind: QuestKind.normal,
      focus: Focus.push,
      sets: [
        ExerciseSet(exerciseId: 'push_up', targetReps: 10, loggedReps: 10),
        ExerciseSet(exerciseId: 'push_up', targetReps: 10, loggedReps: 12),
      ],
      estimatedMinutes: 20,
    );

    test(
      'v1 player migrates once: records rebuilt, rulebook cleared',
      () async {
        final repo = assessedRepo()
          ..player = seeded(created: DateTime(2026, 11, 20, 9)).copyWith(
            schemaVersion: 1,
            memory: SystemMemory(
              rulebook: 'old rules',
              lastReview: LocalDate(2026, 11, 20),
              verdicts: [
                RankVerdict(
                  date: LocalDate(2026, 11, 20),
                  rank: Rank.e,
                  reason: 'ok',
                ),
              ],
            ),
          );
        for (final d in [22, 23, 24]) {
          repo.days[LocalDate(2026, 11, d)] = DayRecord(
            date: LocalDate(2026, 11, d),
            outcome: DayOutcome.cleared,
            quest: pushQuest(),
            timeZone: 'UTC',
          );
        }
        final c = make(repo, FixedClock(day1));
        final v = await view(c);
        expect(v.player.records, isNotEmpty);
        expect(v.player.memory.rulebook, isNull);
        expect(v.player.memory.lastReview, LocalDate(2026, 11, 20));
        expect(v.player.memory.verdicts, hasLength(1));
        expect(v.player.memory.verdicts.single.date, LocalDate(2026, 11, 20));
        expect(v.player.memory.verdicts.single.rank, Rank.e);
        expect(v.player.memory.verdicts.single.reason, 'ok');
        expect(v.player.schemaVersion, PlayerState.currentSchemaVersion);
        expect(repo.player!.schemaVersion, PlayerState.currentSchemaVersion);

        // v2 -> v3 clears only the rulebook: records stay as they are.
        repo.player = repo.player!.copyWith(
          memory: const SystemMemory(rulebook: 'new rules'),
          records: const {},
          schemaVersion: 2,
        );
        final c2 = make(repo, FixedClock(day1.add(const Duration(hours: 1))));
        final v2 = await view(c2);
        expect(v2.player.memory.rulebook, isNull);
        expect(v2.player.records, isEmpty);
        expect(v2.player.schemaVersion, PlayerState.currentSchemaVersion);
      },
    );

    test('migration tolerates unknown ids and skips unfinished days', () async {
      final repo = assessedRepo()
        ..player = seeded(
          created: DateTime(2026, 11, 20, 9),
        ).copyWith(schemaVersion: 1);
      repo.days[LocalDate(2026, 11, 22)] = DayRecord(
        date: LocalDate(2026, 11, 22),
        outcome: DayOutcome.cleared,
        quest: const QuestPlan(
          kind: QuestKind.normal,
          focus: Focus.push,
          sets: [
            ExerciseSet(
              exerciseId: 'retired_move',
              targetReps: 5,
              loggedReps: 5,
            ),
          ],
          estimatedMinutes: 5,
        ),
        timeZone: 'UTC',
      );
      repo.days[LocalDate(2026, 11, 26)] = DayRecord(
        date: LocalDate(2026, 11, 26),
        quest: pushQuest(),
        timeZone: 'UTC',
      );
      final c = make(repo, FixedClock(day1));
      final v = await view(c);
      expect(v.player.schemaVersion, PlayerState.currentSchemaVersion);
      expect(v.player.records.keys, ['retired-move']);
    });

    test('migration ignores a missed day with logged sets', () async {
      final repo = assessedRepo()
        ..player = seeded(
          created: DateTime(2026, 11, 20, 9),
        ).copyWith(schemaVersion: 1);
      repo.days[LocalDate(2026, 11, 22)] = DayRecord(
        date: LocalDate(2026, 11, 22),
        outcome: DayOutcome.missed,
        quest: pushQuest(),
        timeZone: 'UTC',
      );
      final c = make(repo, FixedClock(day1));
      final v = await view(c);
      expect(v.player.schemaVersion, PlayerState.currentSchemaVersion);
      expect(v.player.records, isEmpty);
    });

    test('failed backfill leaves v1 and still loads', () async {
      final repo = _FailingDays()..player = seeded().copyWith(schemaVersion: 1);
      final c = make(repo, FixedClock(day1));
      final v = await view(c);
      expect(v.player.schemaVersion, 1);
    });

    test('clearing above the previous best emits a record event', () async {
      final key = exerciseKey(lib.byId('push_up').name);
      final today = LocalDate(2026, 11, 26);
      final old = LocalDate(2026, 11, 20);
      final repo = assessedRepo()
        ..player = seeded().copyWith(
          records: {
            key: ExerciseRecord(
              key: key,
              name: lib.byId('push_up').name,
              unit: RecordUnit.reps,
              firstDate: old,
              lastDate: old,
              bestDate: old,
              firstValue: 8,
              lastValue: 8,
              bestValue: 8,
              sessions: 1,
            ),
          },
        )
        ..days[today] = DayRecord(
          date: today,
          quest: const QuestPlan(
            kind: QuestKind.normal,
            focus: Focus.push,
            sets: [ExerciseSet(exerciseId: 'push_up', targetReps: 10)],
            estimatedMinutes: 10,
          ),
          timeZone: 'UTC',
        );
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 12);
      await ctl(c).finishQuest();
      final v = await view(c);
      final name = lib.byId('push_up').name;
      expect(v.pendingEvents, contains('record:$name:12:8'));
      expect(v.player.records[key]!.bestValue, 12);
    });
  });

  group('body, diet and water', () {
    const glass = WaterContainer('Home glass', 300);
    const bottle = WaterContainer('Office bottle', 750);

    test('body check stores, sorts and validates', () async {
      final c = make(assessedRepo(), FixedClock(day1));
      await view(c);
      await ctl(c).addBodyCheck(94, 88);
      var v = await view(c);
      expect(v.player.bodyChecks.single.waistCm, 94);
      await ctl(c).addBodyCheck(93, 87.5); // same day replaces
      v = await view(c);
      expect(v.player.bodyChecks.single.weightKg, 87.5);
      await expectLater(ctl(c).addBodyCheck(39, 80), throwsArgumentError);
      await expectLater(ctl(c).addBodyCheck(201, 80), throwsArgumentError);
      await expectLater(ctl(c).addBodyCheck(90, 29), throwsArgumentError);
      await expectLater(ctl(c).addBodyCheck(90, 301), throwsArgumentError);
      expect((await view(c)).player.bodyChecks, hasLength(1));
    });

    test('diet reward is granted once per day', () async {
      final c = make(assessedRepo(), FixedClock(day1));
      final before = (await view(c)).player;
      await ctl(c).setDiet(const DietCheck(protein: true));
      await ctl(c).setDiet(const DietCheck(protein: true, noSugar: true));
      await ctl(c).setDiet(const DietCheck());
      await ctl(c).setDiet(const DietCheck(window: true));
      final v = await view(c);
      expect(v.player.totalXp, before.totalXp + wellnessXp);
      expect(v.player.stats, before.stats);
      expect(v.today.diet, const DietCheck(window: true));
    });

    test('all-no diet grants nothing', () async {
      final c = make(assessedRepo(), FixedClock(day1));
      final before = (await view(c)).player;
      await ctl(c).setDiet(const DietCheck());
      expect((await view(c)).player.totalXp, before.totalXp);
    });

    test('reaching the water target grants XP once', () async {
      final c = make(assessedRepo(), FixedClock(day1));
      final before = (await view(c)).player;
      // No weight yet: 3000 ml target.
      for (var i = 0; i < 3; i++) {
        await ctl(c).addWater(bottle);
      }
      var v = await view(c);
      expect(v.player.stats.vit, before.stats.vit);
      await ctl(c).addWater(bottle); // 3000
      await ctl(c).addWater(bottle); // over
      v = await view(c);
      expect(waterTotalMl(v.today.water), 3750);
      expect(v.player.stats, before.stats);
      expect(v.player.totalXp, before.totalXp + wellnessXp);
      await ctl(c).undoWater();
      await ctl(c).addWater(bottle);
      expect((await view(c)).player.stats, before.stats);
    });

    test('undo removes the last entry', () async {
      final c = make(assessedRepo(), FixedClock(day1));
      await view(c);
      await ctl(c).undoWater(); // nothing to undo
      await ctl(c).addWater(glass);
      await ctl(c).addWater(bottle);
      await ctl(c).undoWater();
      final w = (await view(c)).today.water;
      expect(w.single.container, 'Home glass');
      expect(w.single.ml, 300);
    });

    test('water at 23:59 stays on the game day at 00:01', () async {
      final clock = FixedClock(DateTime(2026, 11, 26, 23, 59));
      final c = make(assessedRepo(), clock);
      await view(c);
      await ctl(c).addWater(glass);
      clock.time = DateTime(2026, 11, 27, 0, 1);
      await ctl(c).addWater(glass);
      final v = await view(c);
      expect(v.today.date, LocalDate(2026, 11, 26));
      expect(v.today.water, hasLength(2));
    });

    test('brain context carries goal, body checks, diet and water', () async {
      final repo = assessedRepo();
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).addBodyCheck(94, 88);
      final ctx = brainContext(
        player: (await view(c)).player,
        days: {
          LocalDate(2026, 11, 25): DayRecord(
            date: LocalDate(2026, 11, 25),
            timeZone: 'UTC',
            diet: const DietCheck(protein: true),
            water: [
              WaterEntry(container: 'x', ml: 900, at: DateTime(2026, 11, 25)),
            ],
          ),
        },
        today: LocalDate(2026, 11, 26),
        todaysQuest: null,
        penaltyOwed: false,
      );
      final goal = ctx['goal'] as Map;
      expect(goal['by'], '2027-02-01');
      expect(goal['daysLeft'], 67);
      expect((ctx['bodyChecks'] as List).single['waistCm'], 94);
      final h = (ctx['history'] as List).last as Map;
      expect(h['waterMl'], 900);
      expect((h['diet'] as Map)['protein'], isTrue);
    });
  });

  group('appeals', () {
    FakeBrain brainFor(AppealOutcome o, {Object? quest}) => FakeBrain(
      null,
      appealReply: AppealReply(outcome: o, reply: 'Ruled.', quest: quest),
    );

    test('excused: rest day, no penalty, streak held', () async {
      final repo = assessedRepo();
      await repo.savePlayer(seeded().copyWith(streak: 5));
      final clock = FixedClock(day1);
      final c = make(repo, clock, null, brainFor(AppealOutcome.excused));
      await view(c);
      final a = await ctl(c).appeal('I have a fever.');
      expect(a!.outcome, AppealOutcome.excused);
      var v = await view(c);
      expect(v.today.outcome, DayOutcome.excused);
      expect(isClearedOutcome(v.today.outcome), isFalse);
      expect(v.today.appeal!.text, 'I have a fever.');
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);

      clock.time = DateTime(2026, 11, 27, 10);
      await ctl(c).refresh();
      v = await view(c);
      expect(v.player.streak, 5);
      expect(v.player.todayStatus, TodayStatus.normal);
      expect(v.player.totalXp, 0);
    });

    test('reduced: quest replaced, clear counts, XP halved', () async {
      final repo = assessedRepo();
      await repo.savePlayer(seeded().copyWith(streak: 3));
      final reduced = {
        'sets': [
          for (var i = 0; i < 3; i++) {'name': 'Push-Up', 'reps': 12},
          for (var i = 0; i < 3; i++) {'name': 'Squat', 'reps': 15},
        ],
        'minutes': 15,
        'xp': 999,
      };
      final c = make(
        repo,
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.reduced, quest: reduced),
      );
      await view(c);
      await ctl(c).appeal('Very tired and busy.');
      var v = await view(c);
      expect(v.today.outcome, isNull);
      final q = v.today.quest!;
      expect(q.sets.length, 6);
      expect(q.estimatedMinutes, inInclusiveRange(10, 20));
      final half = rewardXp(QuestKind.normal, streak: 3) ~/ 2;
      expect(q.xp, half);

      await ctl(c).startQuest(QuestKind.normal); // keeps the reduced quest
      expect((await view(c)).activeQuest!.sets.length, 6);
      await logAll(c);
      await ctl(c).finishQuest();
      v = await view(c);
      expect(isClearedOutcome(v.today.outcome), isTrue);
      expect(v.player.streak, 4);
      expect(v.player.totalXp, half);
    });

    test(
      'reduced with an unusable quest falls back to a short quest',
      () async {
        final c = make(
          assessedRepo(),
          FixedClock(day1),
          null,
          brainFor(AppealOutcome.reduced, quest: {'sets': []}),
        );
        await view(c);
        await ctl(c).appeal('Sore.');
        final q = (await view(c)).today.quest!;
        expect(q.estimatedMinutes, inInclusiveRange(10, 20));
        expect(q.sets.length, greaterThanOrEqualTo(4));
        expect(q.estimatedMinutes, lessThanOrEqualTo(20));
      },
    );

    test(
      'excused while a penalty is owed stays excused; penalty carries',
      () async {
        final repo = assessedRepo();
        await repo.savePlayer(
          seeded().copyWith(
            todayStatus: TodayStatus.penaltyZone,
            lastClosedDate: LocalDate.fromDateTime(day1).addDays(-1),
          ),
        );
        final clock = FixedClock(day1);
        final n = FakeNotifier();
        final c = make(repo, clock, n, brainFor(AppealOutcome.excused));
        await view(c);
        final a = await ctl(c).appeal('Food poisoning.');
        expect(a!.outcome, AppealOutcome.excused);
        var v = await view(c);
        expect(v.today.outcome, DayOutcome.excused);
        expect(n.lastCleared, contains(v.today.date)); // no warnings today
        await expectLater(
          ctl(c).startQuest(QuestKind.penalty),
          throwsStateError,
        );

        clock.time = DateTime(2026, 11, 27, 10);
        await ctl(c).refresh();
        v = await view(c);
        expect(v.player.todayStatus, TodayStatus.penaltyZone);
        expect(v.today.penaltyQuest, isNotNull);
        expect(v.today.penaltyCleared, isFalse);
      },
    );

    test('other actions run while the System is thinking', () async {
      final gate = Completer<void>();
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.denied,
          reply: 'No.',
        ),
        appealGate: gate,
      );
      final c = make(assessedRepo(), FixedClock(day1), null, brain);
      await view(c);
      final pending = ctl(c).appeal('Tired.');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(brain.appealContexts, hasLength(1));
      final bottle = (await view(c)).today.water; // still empty
      expect(bottle, isEmpty);
      await ctl(c)
          .setDiet(const DietCheck(protein: true))
          .timeout(const Duration(seconds: 2));
      expect((await view(c)).today.diet, const DietCheck(protein: true));
      gate.complete();
      final a = await pending;
      expect(a!.outcome, AppealOutcome.denied);
      expect((await view(c)).today.diet, const DietCheck(protein: true));
    });

    test(
      'quest started while the System thinks: appeal still counts',
      () async {
        final gate = Completer<void>();
        final brain = FakeBrain(
          null,
          appealReply: const AppealReply(
            outcome: AppealOutcome.excused,
            reply: 'Rest.',
          ),
          appealGate: gate,
        );
        final c = make(assessedRepo(), FixedClock(day1), null, brain);
        await view(c);
        final pending = ctl(c).appeal('Sick.');
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        await ctl(c).startQuest(QuestKind.fatigued);
        gate.complete();
        await pending;
        expect((await view(c)).today.outcome, DayOutcome.excused);
      },
    );

    test('appeal after start, reduced: done sets kept, path reduced', () async {
      final reduced = {
        'sets': [
          for (var i = 0; i < 3; i++) {'name': 'Push-Up', 'reps': 12},
          for (var i = 0; i < 3; i++) {'name': 'Squat', 'reps': 15},
        ],
        'minutes': 15,
      };
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.reduced, quest: reduced),
      );
      await view(c);
      await ctl(c).startQuest(QuestKind.fatigued);
      await ctl(c).logSet(0, reps: 8);
      await ctl(c).logSet(1, reps: 8);
      final a = await ctl(c).appeal('My shoulder hurts.');
      expect(a!.outcome, AppealOutcome.reduced);
      final v = await view(c);
      expect(v.today.path, DayPath.reduced);
      expect(v.today.quest!.sets.take(2).every((s) => s.done), isTrue);
      expect(v.today.quest!.sets.length, 8);
    });

    test('appeal after start, excused: day excused, sets kept', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.excused),
      );
      await view(c);
      await ctl(c).startQuest(QuestKind.fatigued);
      await ctl(c).logSet(0, reps: 8);
      await ctl(c).appeal('Family emergency.');
      final v = await view(c);
      expect(v.today.outcome, DayOutcome.excused);
      expect(v.today.quest!.sets.first.done, isTrue);
    });

    test('appeal outliving midnight saves nothing', () async {
      final gate = Completer<void>();
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.excused,
          reply: 'Rest.',
        ),
        appealGate: gate,
      );
      final repo = assessedRepo();
      final clock = FixedClock(DateTime(2026, 11, 26, 23, 50));
      final c = make(repo, clock, null, brain);
      await view(c);
      final pending = ctl(c).appeal('Sick.');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      clock.time = DateTime(2026, 11, 27, 1, 10);
      gate.complete();
      await expectLater(pending, throwsStateError);
      final days = await repo.loadDays(from: LocalDate(2026, 11, 20));
      expect(days.values.every((d) => d.appeal == null), isTrue);
      expect(days.values.every((d) => d.outcome != DayOutcome.excused), isTrue);
    });

    test('a second concurrent appeal never reaches the brain', () async {
      final gate = Completer<void>();
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.denied,
          reply: 'No.',
        ),
        appealGate: gate,
      );
      final c = make(assessedRepo(), FixedClock(day1), null, brain);
      await view(c);
      final first = ctl(c).appeal('One.');
      await expectLater(ctl(c).appeal('Two.'), throwsStateError);
      gate.complete();
      await first;
      expect(brain.appealContexts, hasLength(1));
    });

    test('denied changes nothing', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.denied),
      );
      final before = (await view(c)).today.quest;
      await ctl(c).appeal('I do not feel like it.');
      final v = await view(c);
      expect(v.today.quest, before);
      expect(v.today.outcome, isNull);
      expect(v.today.appeal!.outcome, AppealOutcome.denied);
    });

    test('third excuse in 7 days becomes reduced', () async {
      final repo = assessedRepo();
      for (final back in [2, 4]) {
        final d = day1.subtract(Duration(days: back));
        await repo.saveDay(
          DayRecord(
            date: LocalDate.fromDateTime(d),
            timeZone: 'UTC',
            outcome: DayOutcome.excused,
            appeal: Appeal(
              text: 'x',
              reply: 'y',
              outcome: AppealOutcome.excused,
              at: d,
            ),
          ),
        );
      }
      await repo.savePlayer(
        seeded(
          created: day1.subtract(const Duration(days: 10)),
        ).copyWith(lastClosedDate: LocalDate.fromDateTime(day1).addDays(-1)),
      );
      final c = make(
        repo,
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.excused),
      );
      await view(c);
      final a = await ctl(c).appeal('Again.');
      expect(a!.outcome, AppealOutcome.reduced);
      expect((await view(c)).today.outcome, isNull);
    });

    test('only once per day, max 500 chars, still open after start', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.denied),
      );
      await view(c);
      await expectLater(ctl(c).appeal('a' * 501), throwsStateError);
      await ctl(c).appeal('a' * 500);
      await expectLater(ctl(c).appeal('again'), throwsStateError);

      final c2 = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.denied),
      );
      await view(c2);
      await ctl(c2).startQuest(QuestKind.fatigued);
      expect(await ctl(c2).appeal('late'), isNotNull);
    });

    test('one follow-up, ruling unchanged', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        null,
        brainFor(AppealOutcome.denied),
      );
      await view(c);
      await expectLater(ctl(c).appealFollowUp('hi'), throwsStateError);
      await ctl(c).appeal('No.');
      final a = await ctl(c).appealFollowUp('But my knee hurts.');
      expect(a!.followUp, 'But my knee hurts.');
      expect(a.followUpReply, 'Ruled.');
      expect(a.outcome, AppealOutcome.denied);
      await expectLater(ctl(c).appealFollowUp('more'), throwsStateError);
    });

    test('silent System stores nothing', () async {
      final c = make(assessedRepo(), FixedClock(day1), null, FakeBrain(null));
      await view(c);
      expect(await ctl(c).appeal('Sick.'), isNull);
      expect((await view(c)).today.appeal, isNull);
      expect((await view(c)).today.outcome, isNull);
    });

    test('appeals reach the AI context', () async {
      final brain = brainFor(AppealOutcome.denied);
      final c = make(assessedRepo(), FixedClock(day1), null, brain);
      await view(c);
      await ctl(c).appeal('Sick.');
      await ctl(c).appealFollowUp('Still sick.');
      expect(brain.appealContexts.first['appeal'], {'text': 'Sick.'});
      expect(brain.appealContexts.last['appeal']['followUp'], 'Still sick.');
      expect(brain.appealContexts.last['appeals'], isA<List>());
    });
  });

  group('Health and movement', () {
    final today = gameDay(day1);
    const movement = Movement(steps: 7000, label: 'Walk 7,000 steps');
    DailyOrders orders() => DailyOrders(
      directive: const SystemDirective(brief: 'Move.'),
      quest: null,
      movement: movement,
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('movement completes once at the target, rewarded once', () async {
      final health = FakeHealth({today: const HealthDay(steps: 6500)});
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        FakeNotifier(),
        FakeBrain(orders()),
        health,
      );
      await view(c);
      await settle();
      var v = await view(c);
      expect(v.today.movement, movement);
      final before = v.player;
      await ctl(c).refreshHealth();
      v = await view(c);
      expect(v.today.movementDone, isFalse);
      expect(v.player.totalXp, before.totalXp);
      expect(v.todayHealth!.steps, 6500);

      health.days[today] = const HealthDay(steps: 7100);
      await ctl(c).refreshHealth();
      v = await view(c);
      expect(v.today.movementDone, isTrue);
      expect(v.player.totalXp, before.totalXp + movementXp);
      expect(v.player.stats, before.stats);

      health.days[today] = const HealthDay(steps: 9000);
      await ctl(c).refreshHealth();
      await ctl(c).refresh();
      v = await view(c);
      expect(v.player.totalXp, before.totalXp + movementXp);
      expect(v.player.stats, before.stats);
    });

    test('no Health data: no health context, movement hidden', () async {
      final brain = FakeBrain(orders());
      final c = make(assessedRepo(), FixedClock(day1), FakeNotifier(), brain);
      await view(c);
      await settle();
      final v = await view(c);
      expect(brain.orderContexts, isNotEmpty);
      expect(brain.orderContexts.first.containsKey('health'), isFalse);
      expect(v.today.movement, isNull);
      expect(v.todayHealth, isNull);
      await ctl(c).refreshHealth();
      expect((await view(c)).today.movementDone, isFalse);
    });

    test('context carries only summary numbers for today and last 7', () async {
      final health = FakeHealth({
        today: const HealthDay(steps: 3000, weightKg: 88.2),
        today.addDays(-1): const HealthDay(
          steps: 6000,
          distanceKm: 4.2,
          activeKcal: 300,
          workouts: [(type: 'walking', minutes: 40)],
        ),
      });
      final brain = FakeBrain(orders());
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        FakeNotifier(),
        brain,
        health,
      );
      await view(c);
      await settle();
      final h = brain.orderContexts.first['health'] as Map;
      expect((h['today'] as Map)['steps'], 3000);
      final last7 = h['last7'] as List;
      expect(last7, hasLength(1));
      expect((last7.single as Map)['date'], today.addDays(-1).toKey());
      expect((last7.single as Map)['workouts'], [
        {'type': 'walking', 'minutes': 40},
      ]);
    });

    test('a target already passed pays when the orders arrive', () async {
      final health = FakeHealth({today: const HealthDay(steps: 8000)});
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        FakeNotifier(),
        FakeBrain(orders()),
        health,
      );
      final before = (await view(c)).player;
      await settle();
      final v = await view(c);
      expect(v.today.movementDone, isTrue);
      expect(v.player.totalXp, before.totalXp + movementXp);
    });

    test('a hung Health read does not block other actions', () async {
      final c = make(
        assessedRepo(),
        FixedClock(day1),
        FakeNotifier(),
        null,
        HungHealth(),
      );
      await view(c);
      unawaited(ctl(c).refreshHealth());
      await ctl(c)
          .setDiet(const DietCheck(protein: true))
          .timeout(const Duration(seconds: 2));
      expect((await view(c)).today.diet!.protein, isTrue);
    });

    test('old day documents load without movement fields', () {
      final d = DayRecord.fromJson({'date': '2026-11-26', 'timeZone': 'UTC'});
      expect(d.movement, isNull);
      expect(d.movementDone, isFalse);
      final r = DayRecord.fromJson(
        d.copyWith(movement: movement, movementDone: true).toJson(),
      );
      expect(r.movement, movement);
      expect(r.movementDone, isTrue);
    });
  });

  group('Hunter Assessment', () {
    LocalDate d(int day) => LocalDate(2026, 11, day);
    QuestPlan pushQuest() => const QuestPlan(
      kind: QuestKind.normal,
      focus: Focus.push,
      sets: [
        ExerciseSet(exerciseId: 'push_up', targetReps: 10, loggedReps: 10),
      ],
      estimatedMinutes: 20,
    );

    /// A player who has trained every day for 14 days and never been tested.
    MemoryRepository testedFortnight({int streak = 0}) {
      final repo = MemoryRepository()
        ..player = seeded(
          created: DateTime(2026, 11, 12, 9),
          assessed: false,
        ).copyWith(streak: streak, lastClosedDate: d(11));
      for (var n = 12; n <= 25; n++) {
        repo.days[d(n)] = DayRecord(
          date: d(n),
          outcome: DayOutcome.cleared,
          quest: pushQuest(),
          timeZone: 'UTC',
        );
      }
      return repo;
    }

    test('fresh player: the assessment is today\'s quest', () async {
      final c = make(MemoryRepository(), FixedClock(day1));
      final v = await view(c);
      expect(v.today.quest!.kind, QuestKind.assessment);
      expect(v.awaitingSystem, isFalse);
      await expectLater(ctl(c).startQuest(QuestKind.normal), throwsStateError);
      await ctl(c).startQuest(QuestKind.assessment);
      expect((await view(c)).activeQuest!.kind, QuestKind.assessment);
    });

    test('26/31/41 with SEN 100% promotes to C', () async {
      final repo = testedFortnight(streak: 14);
      final c = make(repo, FixedClock(day1));
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      await ctl(c).startQuest(QuestKind.assessment);
      await ctl(c).logSet(0, reps: 26);
      await ctl(c).logSet(1, reps: 31);
      await ctl(c).logSet(2, reps: 41);
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.player.rank, Rank.c);
      expect(v.player.streak, 15);
      expect(v.today.outcome, DayOutcome.cleared);
      final a = v.player.assessments.single;
      expect(a.pushUps, 26);
      expect(a.gobletSquats, 31);
      expect(a.burpees3min, 41);
      expect(a.sen, 1.0);
      expect(a.passed, isTrue);
      expect(a.rankAfter, Rank.c);
      expect(v.pendingEvents, containsAll(['assessment', 'rankUp:c']));
      expect((await repo.loadPlayer())!.assessments, v.player.assessments);
    });

    test('a failed assessment keeps the rank and retries in 7 days', () async {
      final repo = testedFortnight();
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.assessment);
      await ctl(c).logSet(0, reps: 5);
      await ctl(c).logSet(1, reps: 5);
      await ctl(c).logSet(2, reps: 5);
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.player.rank, Rank.e);
      expect(v.player.assessments.single.passed, isFalse);
      expect(v.pendingEvents, contains('assessment'));
      expect(v.pendingEvents.where((e) => e.startsWith('rankUp')), isEmpty);
      // Rest days keep the status normal while the week passes.
      for (var n = 1; n <= 6; n++) {
        final day = d(26).addDays(n);
        repo.days[day] = DayRecord(
          date: day,
          outcome: DayOutcome.excused,
          timeZone: 'UTC',
        );
      }
      final c6 = make(repo, FixedClock(DateTime(2026, 12, 2, 10)));
      expect((await view(c6)).today.quest!.kind, QuestKind.normal);
      final c7 = make(repo, FixedClock(DateTime(2026, 12, 3, 10)));
      expect((await view(c7)).today.quest!.kind, QuestKind.assessment);
    });

    test('unfinished at day close: the assessment carries over', () async {
      final repo = testedFortnight(streak: 3);
      final c = make(repo, FixedClock(day1));
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      final next = make(repo, FixedClock(DateTime(2026, 11, 27, 10)));
      final v = await view(next);
      expect(v.today.quest!.kind, QuestKind.assessment);
      // Missed like any day: streak reset, Penalty Zone owes its quest.
      expect(v.player.streak, 0);
      expect(v.player.todayStatus, TodayStatus.penaltyZone);
      expect(v.today.penaltyQuest, isNotNull);
    });

    test(
      'a normal quest not yet started gives way to a due assessment',
      () async {
        final repo = testedFortnight();
        repo.days[d(26)] = DayRecord(
          date: d(26),
          quest: pushQuest(),
          timeZone: 'UTC',
        );
        final c = make(repo, FixedClock(day1));
        expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      },
    );

    test('fatigued and emergency cannot replace a due assessment', () async {
      final repo = testedFortnight();
      final clock = FixedClock(DateTime(2026, 11, 26, 23));
      final c = make(repo, clock);
      await view(c);
      await expectLater(
        ctl(c).startQuest(QuestKind.fatigued),
        throwsStateError,
      );
      await expectLater(
        ctl(c).startQuest(QuestKind.emergency),
        throwsStateError,
      );
      await ctl(c).startQuest(QuestKind.assessment);
      await ctl(c).logSet(0, reps: 12);
      await expectLater(
        ctl(c).startQuest(QuestKind.fatigued),
        throwsStateError,
      );
      final q = (await view(c)).today.quest!;
      expect(q.kind, QuestKind.assessment);
      expect(q.sets[0].loggedReps, 12);
    });

    test('reduced appeal clears today; the assessment carries over', () async {
      final repo = testedFortnight();
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.reduced,
          reply: 'Reduced.',
        ),
      );
      final c = make(repo, FixedClock(day1), null, brain);
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      await ctl(c).appeal('Tired.');
      expect((await view(c)).today.quest!.kind, isNot(QuestKind.assessment));
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.today.outcome, DayOutcome.clearedFatigued);
      expect(v.player.assessments, isEmpty);
      final next = make(repo, FixedClock(DateTime(2026, 11, 27, 10)));
      expect((await view(next)).today.quest!.kind, QuestKind.assessment);
    });

    test('a return day defers a stored assessment', () async {
      final repo = testedFortnight();
      final c = make(repo, FixedClock(day1));
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      repo.player = repo.player!.copyWith(
        todayStatus: TodayStatus.returnOfHunter,
      );
      final c2 = make(repo, FixedClock(day1));
      expect((await view(c2)).today.quest!.kind, QuestKind.returnOfHunter);
    });

    test('Health supplies avgSteps for the result', () async {
      final repo = testedFortnight();
      final c = make(
        repo,
        FixedClock(day1),
        null,
        null,
        FakeHealth({
          for (var n = 12; n <= 25; n++) d(n): const HealthDay(steps: 6000),
        }),
      );
      await view(c);
      await ctl(c).startQuest(QuestKind.assessment);
      await ctl(c).logSet(0, reps: 20);
      await ctl(c).finishQuest();
      expect((await view(c)).player.assessments.single.avgSteps, 6000);
    });

    test('without Health, avgSteps is null', () async {
      final repo = testedFortnight();
      final c = make(repo, FixedClock(day1));
      await view(c);
      await ctl(c).startQuest(QuestKind.assessment);
      await ctl(c).logSet(0, reps: 20);
      await ctl(c).finishQuest();
      expect((await view(c)).player.assessments.single.avgSteps, isNull);
    });
  });

  group('flexible day', () {
    final evening = DateTime(2026, 11, 26, 18);
    final today = LocalDate(2026, 11, 26);

    Future<void> saveBack(
      MemoryRepository repo,
      int back, {
      DayPath path = DayPath.tired,
    }) => repo.saveDay(
      DayRecord(
        date: today.addDays(-back),
        timeZone: 'UTC',
        outcome: DayOutcome.clearedFatigued,
        path: path,
      ),
    );

    test('tired: not before 17:00, allowed at 17:00', () async {
      final clock = FixedClock(DateTime(2026, 11, 26, 16, 59));
      final c = make(assessedRepo(), clock);
      await view(c);
      await expectLater(ctl(c).useTired(), throwsStateError);
      clock.time = DateTime(2026, 11, 26, 17);
      await ctl(c).useTired();
      expect((await view(c)).today.path, DayPath.tired);
    });

    test('tired cap: 2 tired in the last 6 days refuse a third', () async {
      final repo = assessedRepo();
      await saveBack(repo, 1);
      await saveBack(repo, 4);
      final c = make(repo, FixedClock(evening));
      await view(c);
      await expectLater(ctl(c).useTired(), throwsStateError);
      expect((await view(c)).today.path, isNull);
    });

    test('tired cap is shared with walk and appeal-reduced days', () async {
      final repo = assessedRepo();
      await saveBack(repo, 1, path: DayPath.walk);
      await repo.saveDay(
        DayRecord(
          date: today.addDays(-2),
          timeZone: 'UTC',
          appeal: Appeal(
            text: 't',
            reply: 'r',
            outcome: AppealOutcome.reduced,
            at: evening,
          ),
        ),
      );
      final c = make(repo, FixedClock(evening));
      await view(c);
      await expectLater(ctl(c).useTired(), throwsStateError);
    });

    test('an old tired day outside the window does not count', () async {
      final repo = assessedRepo();
      await saveBack(repo, 1);
      await saveBack(repo, 7);
      final c = make(repo, FixedClock(evening));
      await view(c);
      await ctl(c).useTired();
      expect((await view(c)).today.path, DayPath.tired);
    });

    test('tired is refused on assessment days', () async {
      final repo = MemoryRepository()..player = seeded(assessed: false);
      final c = make(repo, FixedClock(evening));
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      await expectLater(ctl(c).useTired(), throwsStateError);
    });

    test('appeal reduced past the shared cap becomes denied', () async {
      final repo = assessedRepo();
      await saveBack(repo, 1);
      await saveBack(repo, 2, path: DayPath.walk);
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.reduced,
          reply: 'Ruled.',
        ),
      );
      final c = make(repo, FixedClock(day1), null, brain);
      await view(c);
      final a = await ctl(c).appeal('Tired.');
      expect(a!.outcome, AppealOutcome.denied);
    });

    test(
      'morning sets are kept; clear after tired: streak +1, XP half',
      () async {
        final repo = assessedRepo();
        await repo.savePlayer(seeded().copyWith(streak: 3));
        final clock = FixedClock(DateTime(2026, 11, 26, 7));
        final c = make(repo, clock);
        await view(c);
        await ctl(c).startQuest(QuestKind.normal);
        await ctl(c).logSet(0, reps: 9);
        await ctl(c).logSet(1, reps: 8);
        final before = (await view(c)).today.quest!;
        expect(before.sets.length, greaterThan(2));

        clock.time = evening;
        await ctl(c).useTired();
        var v = await view(c);
        final q = v.today.quest!;
        expect(q.sets[0].loggedReps, 9);
        expect(q.sets[1].loggedReps, 8);
        expect(q.sets.skip(2).every((s) => !s.done), isTrue);
        expect(q.sets.length, isNot(before.sets.length));
        expect(q.xp, rewardXp(QuestKind.normal, streak: 3) ~/ 2);

        await ctl(c).startQuest(QuestKind.fatigued);
        await logAll(c);
        await ctl(c).finishQuest();
        v = await view(c);
        expect(isClearedOutcome(v.today.outcome), isTrue);
        expect(v.today.path, DayPath.tired);
        expect(v.player.streak, 4);
        expect(v.player.totalXp, rewardXp(QuestKind.normal, streak: 3) ~/ 2);
        // The morning sets feed the personal records.
        expect(v.player.records.isNotEmpty, isTrue);
      },
    );

    test(
      'pause then resume keeps progress; set timing is not stretched',
      () async {
        final clock = FixedClock(DateTime(2026, 11, 26, 7));
        final c = make(assessedRepo(), clock);
        await view(c);
        await ctl(c).startQuest(QuestKind.normal);
        await ctl(c).startSet(0);
        await ctl(c).logSet(0, reps: 7);
        await ctl(c).startSet(1);
        await ctl(c).pauseQuest();
        var q = (await view(c)).activeQuest!;
        expect(q.sets[0].loggedReps, 7);
        expect(q.sets[1].startedAt, isNull);

        clock.time = DateTime(2026, 11, 26, 19, 30);
        await ctl(c).refresh();
        q = (await view(c)).activeQuest!;
        expect(q.sets[0].loggedReps, 7);
        await ctl(c).startSet(1);
        q = (await view(c)).activeQuest!;
        expect(q.sets[1].startedAt, isNotNull);
        expect(q.sets[1].restTakenSeconds, isNull); // a break, not a rest
      },
    );

    test('reduced appeal after Tired is denied; logged sets stay', () async {
      final repo = assessedRepo();
      final probe = make(repo, FixedClock(evening));
      final q0 = (await view(probe)).today.quest!;
      probe.dispose();
      // A day with a logged set but not started (e.g. restored state).
      final logged = q0.copyWith(
        sets: [q0.sets.first.copyWith(loggedReps: 9), ...q0.sets.skip(1)],
      );
      await repo.saveDay(
        (await repo.loadDays(
          from: today,
        )).values.single.copyWith(quest: logged),
      );
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.reduced,
          reply: 'Ruled.',
        ),
      );
      final c = make(repo, FixedClock(evening), null, brain);
      await view(c);
      await ctl(c).useTired();
      final tiredSets = (await view(c)).today.quest!.sets;
      final a = await ctl(c).appeal('Tired.');
      expect(a!.outcome, AppealOutcome.denied);
      final v = await view(c);
      expect(v.today.path, DayPath.tired);
      expect(v.today.quest!.sets, tiredSets);
      expect(v.today.quest!.sets.first.loggedReps, 9);
    });

    test('reduced appeal that applies keeps already logged sets', () async {
      final repo = assessedRepo();
      final probe = make(repo, FixedClock(evening));
      final q0 = (await view(probe)).today.quest!;
      probe.dispose();
      await repo.saveDay(
        (await repo.loadDays(from: today)).values.single.copyWith(
          quest: q0.copyWith(
            sets: [q0.sets.first.copyWith(loggedReps: 9), ...q0.sets.skip(1)],
          ),
        ),
      );
      final brain = FakeBrain(
        null,
        appealReply: const AppealReply(
          outcome: AppealOutcome.reduced,
          reply: 'Ruled.',
        ),
      );
      final c = make(repo, FixedClock(evening), null, brain);
      await view(c);
      await ctl(c).appeal('Tired.');
      final v = await view(c);
      expect(v.today.path, DayPath.reduced);
      expect(v.today.quest!.sets.first.loggedReps, 9);
    });

    test('tired is refused on a penalty day even before entering it', () async {
      final repo = MemoryRepository()
        ..player = seeded().copyWith(todayStatus: TodayStatus.penaltyZone);
      final c = make(repo, FixedClock(evening));
      await view(c);
      await expectLater(ctl(c).useTired(), throwsStateError);
      expect((await view(c)).today.path, isNull);
    });

    test('fallback set logged at 05:30 survives the 06:05 consult', () async {
      final brain = FakeBrain(
        DailyOrders(
          directive: const SystemDirective(brief: 'Morning.'),
          quest: {
            'sets': [
              for (final n in ['A', 'B', 'C', 'D'])
                for (var i = 0; i < 3; i++) {'name': n, 'reps': 10},
            ],
            'minutes': 20,
            'xp': 50,
          },
        ),
      );
      final clock = FixedClock(DateTime(2026, 11, 26, 5, 30));
      final c = make(assessedRepo(), clock, null, brain);
      await view(c);
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 6);
      final before = (await view(c)).today.quest;
      clock.time = DateTime(2026, 11, 26, 6, 5);
      await ctl(c).retrySystem();
      final v = await view(c);
      expect(brain.orderCalls, 1);
      expect(v.today.directive?.brief, 'Morning.');
      expect(v.today.quest, before);
      expect(v.today.quest!.sets.first.loggedReps, 6);
    });

    test('orders consult runs at 06:05 and not at 05:55', () async {
      final brain = FakeBrain(
        DailyOrders(directive: const SystemDirective(brief: 'Morning.')),
      );
      final clock = FixedClock(DateTime(2026, 11, 26, 5, 55));
      final c = make(assessedRepo(), clock, null, brain);
      await view(c);
      await Future<void>.delayed(Duration.zero);
      expect(brain.orderCalls, 0);
      clock.time = DateTime(2026, 11, 26, 6, 5);
      await ctl(c).retrySystem();
      expect(brain.orderCalls, 1);
      expect((await view(c)).today.directive?.brief, 'Morning.');
    });
  });

  group('late walk and plan ahead', () {
    final today = LocalDate(2026, 11, 26);
    DateTime at(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

    Future<DayRecord?> storedDay(MemoryRepository repo, LocalDate d) async =>
        (await repo.loadDays(from: d))[d];

    test('walk chosen 22:25 clears when steps reach target at 00:40', () async {
      final clock = FixedClock(at(26, 22, 25));
      final health = FakeHealth({}, stepsSince: (_, _) => 4000);
      final repo = assessedRepo();
      await repo.savePlayer(seeded().copyWith(streak: 2));
      final c = make(repo, clock, null, null, health);
      await view(c);
      await ctl(c).chooseWalk();
      var v = await view(c);
      expect(v.today.path, DayPath.walk);
      expect(v.today.walk!.targetSteps, 4000);
      expect(v.today.outcome, isNull);
      clock.time = at(27, 0, 40);
      await ctl(c).refreshHealth();
      v = await view(c);
      expect(v.today.date, today);
      expect(v.today.outcome, DayOutcome.clearedFatigued);
      expect(v.today.path, DayPath.walk);
      expect(v.today.walk!.done, isTrue);
      expect(v.player.streak, 3);
      expect(v.player.totalXp, rewardXp(QuestKind.normal, streak: 2) ~/ 2);
    });

    test('steps short of target do not clear', () async {
      final clock = FixedClock(at(26, 22));
      final health = FakeHealth({}, stepsSince: (_, _) => 3999);
      final c = make(assessedRepo(), clock, null, null, health);
      await view(c);
      await ctl(c).chooseWalk();
      await ctl(c).refreshHealth();
      expect((await view(c)).today.outcome, isNull);
    });

    test('steps counted from the choice time', () async {
      final clock = FixedClock(at(26, 22));
      DateTime? from;
      final health = FakeHealth(
        {},
        stepsSince: (f, _) {
          from = f;
          return 0;
        },
      );
      final c = make(assessedRepo(), clock, null, null, health);
      await view(c);
      await ctl(c).chooseWalk();
      clock.time = at(26, 22, 20);
      await ctl(c).refreshHealth();
      expect(from, at(26, 22));
    });

    test('target reached at 01:05 is too late: the day is missed', () async {
      final clock = FixedClock(at(26, 22, 25));
      final health = FakeHealth({}, stepsSince: (_, _) => 4000);
      final repo = assessedRepo();
      final c = make(repo, clock, null, null, health);
      await view(c);
      await ctl(c).chooseWalk();
      clock.time = at(27, 1, 5);
      await ctl(c).refreshHealth();
      final v = await view(c);
      expect(v.today.date, today.addDays(1));
      expect((await storedDay(repo, today))!.outcome, DayOutcome.missed);
    });

    test('the System sets the walk target', () async {
      final brain = FakeBrain(
        DailyOrders(
          directive: const SystemDirective(brief: 'b'),
          walkSteps: 5500,
        ),
      );
      final clock = FixedClock(at(26, 10));
      final c = make(assessedRepo(), clock, null, brain);
      await view(c);
      await ctl(c).retrySystem();
      clock.time = at(26, 21, 30);
      await ctl(c).chooseWalk();
      expect((await view(c)).today.walk!.targetSteps, 5500);
    });

    test('chooseWalk window is 21:30 to 22:30', () async {
      final clock = FixedClock(at(26, 21, 29));
      final c = make(assessedRepo(), clock);
      await view(c);
      await expectLater(ctl(c).chooseWalk(), throwsStateError);
      clock.time = at(26, 22, 30);
      await expectLater(ctl(c).chooseWalk(), throwsStateError);
      clock.time = at(26, 21, 30);
      await ctl(c).chooseWalk();
      expect((await view(c)).today.path, DayPath.walk);
    });

    test('chooseWalk refused: cleared, assessment, cap, second walk', () async {
      // Assessment day.
      final repo = MemoryRepository()..player = seeded(assessed: false);
      final c = make(repo, FixedClock(at(26, 22)));
      await view(c);
      await expectLater(ctl(c).chooseWalk(), throwsStateError);
      // Cap shared with tired / walk days.
      final repo2 = assessedRepo();
      for (final back in [1, 3]) {
        await repo2.saveDay(
          DayRecord(
            date: today.addDays(-back),
            timeZone: 'UTC',
            outcome: DayOutcome.clearedFatigued,
            path: back == 1 ? DayPath.tired : DayPath.walk,
          ),
        );
      }
      final c2 = make(repo2, FixedClock(at(26, 22)));
      await view(c2);
      await expectLater(ctl(c2).chooseWalk(), throwsStateError);
      // Already on a reduced path today.
      final repo3 = assessedRepo();
      final c3 = make(repo3, FixedClock(at(26, 22)));
      await view(c3);
      await ctl(c3).chooseWalk();
      await expectLater(ctl(c3).chooseWalk(), throwsStateError);
    });

    test('manual walk: 29 minutes rejected, 30 clears', () async {
      final c = make(assessedRepo(), FixedClock(at(26, 22)));
      await view(c);
      await expectLater(ctl(c).logWalkMinutes(30), throwsStateError);
      await ctl(c).chooseWalk();
      await expectLater(ctl(c).logWalkMinutes(29), throwsStateError);
      expect((await view(c)).today.outcome, isNull);
      await ctl(c).logWalkMinutes(30);
      final v = await view(c);
      expect(v.today.outcome, DayOutcome.clearedFatigued);
      expect(v.today.walk!.done, isTrue);
      expect(v.player.streak, 1);
    });

    test('walk choice and state survive a reload', () async {
      final repo = assessedRepo();
      final c = make(repo, FixedClock(at(26, 22)));
      await view(c);
      await ctl(c).chooseWalk();
      final stored = await storedDay(repo, today);
      expect(DayRecord.fromJson(stored!.toJson()).walk, stored.walk);
    });

    test('a heavy day sets the flag and reaches tomorrow\'s orders', () async {
      final brain = FakeBrain(
        DailyOrders(directive: const SystemDirective(brief: 'b')),
      );
      final clock = FixedClock(at(26, 19));
      final repo = assessedRepo();
      final c = make(repo, clock, null, brain);
      await view(c);
      await ctl(c).planHeavyDay();
      expect((await view(c)).player.heavyDayFor, today.addDays(1));
      expect((await repo.loadPlayer())!.heavyDayFor, today.addDays(1));
      // Today's own context is not heavy.
      await ctl(c).retrySystem();
      expect(brain.orderContexts.last.containsKey('heavyDay'), isFalse);
      clock.time = at(27, 10);
      await ctl(c).refresh();
      await ctl(c).retrySystem();
      expect(brain.orderContexts.last['heavyDay'], isTrue);
    });

    test('plan-ahead needs 18:00 and refuses a third in 7 days', () async {
      final repo = assessedRepo();
      Future<void> cleared(LocalDate from, int days) async {
        for (var i = 0; i < days; i++) {
          await repo.saveDay(
            DayRecord(
              date: from.addDays(i),
              timeZone: 'UTC',
              outcome: DayOutcome.cleared,
            ),
          );
        }
      }

      final clock = FixedClock(at(26, 17, 59));
      final c = make(repo, clock);
      await view(c);
      await expectLater(ctl(c).planHeavyDay(), throwsStateError);
      clock.time = at(26, 18);
      await ctl(c).planHeavyDay();
      await expectLater(ctl(c).planHeavyDay(), throwsStateError); // same day
      await cleared(today, 1);
      clock.time = at(27, 19);
      await ctl(c).refresh();
      await ctl(c).planHeavyDay();
      await cleared(today.addDays(1), 1);
      clock.time = at(28, 19);
      await ctl(c).refresh();
      await expectLater(ctl(c).planHeavyDay(), throwsStateError);
      // A week later the earlier plans no longer count.
      await cleared(today.addDays(2), 6);
      clock.time = DateTime(2026, 12, 4, 19);
      await ctl(c).refresh();
      await ctl(c).planHeavyDay();
    });

    test('a full workout after choosing the walk releases the slot', () async {
      final clock = FixedClock(at(26, 22));
      final repo = assessedRepo();
      await repo.savePlayer(seeded().copyWith(streak: 1));
      final c = make(repo, clock);
      await view(c);
      await ctl(c).chooseWalk();
      await ctl(c).startQuest(QuestKind.normal);
      await logAll(c);
      final quest = (await view(c)).activeQuest!;
      await ctl(c).finishQuest();
      final v = await view(c);
      expect(v.today.path, DayPath.full);
      expect(v.today.walk, isNull);
      expect(v.today.outcome, DayOutcome.cleared);
      expect(
        v.player.totalXp,
        quest.xp ?? rewardXp(QuestKind.normal, streak: 1),
      );
      expect(reducedPathsInLast7(v.days, today.addDays(1)), 0);
    });

    test('planning is refused when tomorrow is an assessment day', () async {
      final repo = MemoryRepository()
        ..player = seeded().copyWith(
          lastClosedDate: today.addDays(-1),
          assessments: [
            AssessmentResult(
              date: today.addDays(-13),
              pushUps: 10,
              gobletSquats: 10,
              burpees3min: 10,
              sen: 0,
              rankAfter: Rank.e,
              passed: true,
            ),
          ],
        );
      final c = make(repo, FixedClock(at(26, 19)));
      await view(c);
      await expectLater(ctl(c).planHeavyDay(), throwsStateError);
    });

    test('planning is refused while a penalty is owed', () async {
      final repo = assessedRepo();
      await repo.savePlayer(
        seeded().copyWith(todayStatus: TodayStatus.penaltyZone),
      );
      final c = make(repo, FixedClock(at(26, 19)));
      await view(c);
      await expectLater(ctl(c).planHeavyDay(), throwsStateError);
    });

    test('untouched orders for tomorrow are rebuilt', () async {
      final repo = assessedRepo();
      await repo.saveDay(
        DayRecord(
          date: today.addDays(1),
          timeZone: 'UTC',
          directive: const SystemDirective(brief: 'old'),
          quest: buildQuest(
            QuestKind.normal,
            seeded(),
            Focus.push,
            lib,
            recoveryWeek: false,
          ),
        ),
      );
      final c = make(repo, FixedClock(at(26, 19)));
      await view(c);
      await ctl(c).planHeavyDay();
      final next = (await storedDay(repo, today.addDays(1)))!;
      expect(next.directive, isNull);
      expect(next.quest, isNull);
    });

    test('old records and players read without the new fields', () {
      final d = DayRecord(date: today, timeZone: 'UTC').toJson();
      expect(DayRecord.fromJson(d).walk, isNull);
      final p = seeded().toJson()
        ..remove('heavyDayFor')
        ..remove('heavyPlans');
      final back = PlayerState.fromJson(p);
      expect(back.heavyDayFor, isNull);
      expect(back.heavyPlans, isEmpty);
    });
  });
  group('ask the System again', () {
    final evening = DateTime(2026, 11, 26, 18);
    Map<String, dynamic> questOf(String tag) => {
      'sets': [
        for (final n in ['Push-Up', 'Squat', 'Row', 'Dip'])
          for (var i = 0; i < 3; i++) {'name': '$n $tag', 'reps': 10},
      ],
      'minutes': 20,
    };
    DailyOrders ordersOf(String tag) =>
        DailyOrders(directive: const SystemDirective(), quest: questOf(tag));

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('after 2 logged sets: sets kept, replaced, 3rd refused', () async {
      final brain = _SeqBrain([
        ordersOf('A'),
        ordersOf('B'),
        ordersOf('C'),
        ordersOf('D'),
      ]);
      final c = make(assessedRepo(), FixedClock(day1), null, brain);
      await view(c);
      await settle();
      await ctl(c).startQuest(QuestKind.normal);
      await ctl(c).logSet(0, reps: 10);
      await ctl(c).logSet(1, reps: 10);
      expect(await ctl(c).rerollQuest(), isTrue);
      var v = await view(c);
      expect(v.today.rerolls, 1);
      final sets = v.today.quest!.sets;
      expect(sets.length, 14);
      expect(sets.take(2).every((s) => s.done), isTrue);
      expect(sets.take(2).every((s) => s.name!.endsWith('A')), isTrue);
      expect(sets.skip(2).every((s) => s.name!.endsWith('B')), isTrue);
      expect(await ctl(c).rerollQuest(), isTrue);
      v = await view(c);
      expect(v.today.rerolls, 2);
      await expectLater(ctl(c).rerollQuest(), throwsStateError);
    });

    test('AI silent: nothing changes, no reroll spent', () async {
      final brain = _SeqBrain([ordersOf('A'), null]);
      final c = make(assessedRepo(), FixedClock(day1), null, brain);
      await view(c);
      await settle();
      final before = (await view(c)).today;
      expect(await ctl(c).rerollQuest(), isFalse);
      final after = (await view(c)).today;
      expect(after.rerolls, 0);
      expect(after.quest, before.quest);
    });

    test('refused on assessment day and on a reduced path', () async {
      final repo = MemoryRepository()..player = seeded(assessed: false);
      final c = make(
        repo,
        FixedClock(evening),
        null,
        _SeqBrain([ordersOf('A')]),
      );
      expect((await view(c)).today.quest!.kind, QuestKind.assessment);
      await expectLater(ctl(c).rerollQuest(), throwsStateError);

      final c2 = make(
        assessedRepo(),
        FixedClock(evening),
        null,
        _SeqBrain([ordersOf('A')]),
      );
      await view(c2);
      await settle();
      await ctl(c2).useTired();
      expect((await view(c2)).today.path, DayPath.tired);
      await expectLater(ctl(c2).rerollQuest(), throwsStateError);
    });

    test('AI orders with 1 exercise are padded to 3 distinct', () async {
      final thin = DailyOrders(
        directive: const SystemDirective(),
        quest: {
          'sets': [
            for (var i = 0; i < 5; i++) {'name': 'Push-Up', 'reps': 10},
          ],
        },
      );
      final c = make(assessedRepo(), FixedClock(day1), null, _SeqBrain([thin]));
      await view(c);
      await settle();
      final q = (await view(c)).today.quest!;
      expect(
        q.sets.map((s) => s.name ?? s.exerciseId).toSet().length,
        greaterThanOrEqualTo(3),
      );
      expect(q.sets.length, 7);
    });
  });
}

class _WarningNotifier extends FakeNotifier {
  Map<String, String> lastWarnings = const {};
  @override
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
    LocalDate? heavyDay,
    bool ordersReady = true,
    bool walkInProgress = false,
    Set<LocalDate> noWalkDates = const {},
    String? leftToday,
  }) async {
    lastWarnings = todayWarnings;
    await super.reschedule(today: today, clearedDates: clearedDates);
  }
}

class _FailingDays extends MemoryRepository {
  int calls = 0;
  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) async {
    // The first call is the normal 60-day load; the backfill call throws.
    if (calls++ == 1) throw Exception('boom');
    return super.loadDays(from: from);
  }
}

/// Hands out one order per call; the last entry repeats once the list ends.
class _SeqBrain extends FakeBrain {
  _SeqBrain(this.seq) : super(null);
  final List<DailyOrders?> seq;
  int _i = 0;
  @override
  Future<DailyOrders?> dailyOrders(
    Map<String, dynamic> c, {
    SystemLookup? lookup,
  }) async {
    orderCalls++;
    return _i < seq.length ? seq[_i++] : seq.last;
  }
}
