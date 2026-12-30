import 'dart:async' show unawaited;

import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/extra_quest.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/fuel_context.dart';
import 'package:arise/domain/ladder.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/rollover.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/day_paths.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Schedules the System's reminders/warnings (implemented in Task 11).
abstract class SystemNotifier {
  Future<void> requestPermission();

  /// [todayWarnings] replaces today's warning texts (keys from
  /// [directiveWarningKeys]); missing keys keep the built-in copy.
  Future<void> reschedule({
    required LocalDate today,
    required Set<LocalDate> clearedDates,
    Map<String, String> todayWarnings = const {},
    LocalDate? heavyDay,
    bool ordersReady = true,
    bool walkInProgress = false,
    Set<LocalDate> noWalkDates = const {},
    String? leftToday,
  });

  /// One-shot reminder for when the rest between sets ends (app backgrounded).
  Future<void> scheduleRestEnd(Duration inDuration);
  Future<void> cancelRestEnd();

  /// Replaces the day's gentle water reminders with one per time in [at]
  /// (empty cancels them).
  Future<void> scheduleWaterReminders(List<DateTime> at);
}

class NoopSystemNotifier implements SystemNotifier {
  const NoopSystemNotifier();

  @override
  Future<void> requestPermission() async {}

  @override
  Future<void> scheduleRestEnd(Duration inDuration) async {}

  @override
  Future<void> cancelRestEnd() async {}

  @override
  Future<void> scheduleWaterReminders(List<DateTime> at) async {}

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
  }) async {}
}

class GameView {
  const GameView({
    required this.player,
    required this.today,
    required this.activeQuest,
    required this.pendingEvents,
    this.days = const {},
    this.awaitingSystem = false,
    this.todayHealth,
    this.estimatingMeals = const {},
    this.answeringChat,
  });

  final PlayerState player;
  final DayRecord today;
  final QuestPlan? activeQuest;

  /// 'levelUp:12', 'rankUp:c', 'penalty', 'return', 'verdict'.
  final List<String> pendingEvents;

  /// Loaded day records (about the last 60 days), keyed by game day.
  final Map<LocalDate, DayRecord> days;

  /// Today's quest is still being prepared by the AI System.
  final bool awaitingSystem;

  /// Today's Apple Health summary (null: not connected or no data).
  final HealthDay? todayHealth;

  /// Ids of meals the AI is estimating right now.
  final Set<String> estimatingMeals;

  /// Id of the chat message the AI is answering right now.
  final String? answeringChat;
}

/// A meal or message without an answer is retried for this many days.
const mealRetryDays = 7;

/// Fixed reward for the movement side quest (plus AGI 1).
const movementXp = 20;

/// "Small XP" for a diet check-in or reaching the water target.
const wellnessXp = 10;

const _clearedOutcomes = {
  DayOutcome.cleared,
  DayOutcome.clearedFatigued,
  DayOutcome.clearedEmergency,
};

class GameController extends AsyncNotifier<GameView> {
  late PlayerState _player;
  late DayRecord _today;
  final Map<LocalDate, DayRecord> _days = {};
  final List<String> _events = [];
  HealthDay? _health;
  LocalDate? _healthDate;

  GameRepository get _repo => ref.read(repositoryProvider);
  DateTime _now() => ref.read(clockProvider).now();
  Future<ExerciseLibrary> _lib() => ref.read(libraryProvider.future);

  @override
  Future<GameView> build() async {
    // Watch so a user switch rebuilds the controller with fresh state.
    ref.watch(repositoryProvider);
    // A user switch must never surface the previous user's events.
    _events.clear();
    _health = null;
    _pastHealth.clear();
    _healthWeights = const {};
    // Calls made for the previous user no longer hold up this one.
    _consulting = null;
    _lastConsult = null;
    _chatRun++;
    _chatRunning = false;
    _answering = null;
    await _load();
    _consultLater();
    unawaited(retryMeals());
    unawaited(retryChat());
    unawaited(
      refreshHealth().catchError((Object e) {
        debugPrint('Health refresh failed: $e');
      }),
    );
    return _view();
  }

  // ---------------------------------------------------------------- loading

  bool _refreshing = false;

  /// Reloads (e.g. on app resume). Skipped while a refresh is in progress.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await _serial(() async {
        await future;
        await _load();
        _emit();
      });
      ref.invalidate(healthWeightsProvider);
      try {
        await refreshHealth();
      } catch (e) {
        debugPrint('Health refresh failed: $e');
      }
      _consultLater();
      unawaited(retryMeals());
      unawaited(retryChat());
    } finally {
      _refreshing = false;
    }
  }

  /// Re-reads today's Health numbers; completes the movement quest once the
  /// target is reached. Never prompts: it reads only what was granted.
  Future<void> refreshHealth() async {
    await future;
    // The read can be slow: do it outside the action queue.
    final date = _today.date;
    final source = ref.read(healthSourceProvider);
    final h = await source.day(date);
    // A pending walk counts steps since it was chosen (only while its day
    // is still open: after 01:00 the day is missed).
    final walk = _today.walk;
    int? walkSteps;
    if (walk != null && !walk.done && gameDay(_now()) == date) {
      try {
        walkSteps = await source
            .stepsBetween(walk.chosenAt, _now())
            .timeout(healthReadTimeout, onTimeout: () => null);
      } catch (e) {
        debugPrint('Walk steps failed: $e');
      }
    }
    await _serial(() => _applyHealth(date, h, walkSteps, walk?.chosenAt));
  }

  Future<void> _applyHealth(
    LocalDate date,
    HealthDay? h, [
    int? walkSteps,
    DateTime? walkChosenAt,
  ]) async {
    await _sync();
    if (_today.date != date) {
      // The game day moved on while reading: show the new day.
      _emit();
      return;
    }
    _health = h;
    _healthDate = date;
    await _payMovement();
    final walk = _today.walk;
    if (walkSteps != null &&
        walk != null &&
        !walk.done &&
        walk.chosenAt == walkChosenAt &&
        walk.targetSteps != null &&
        walkSteps >= walk.targetSteps!) {
      await _completeWalk();
    }
    _emit();
  }

  /// Completes the movement quest once today's Health numbers reach it.
  Future<void> _payMovement() async {
    final h = _health;
    final m = _today.movement;
    if (h == null || m == null || _today.movementDone || !_reached(m, h)) {
      return;
    }
    final rec = _today.copyWith(movementDone: true);
    final p = _player.copyWith(totalXp: _player.totalXp + movementXp);
    await _commit(_player, p, rec);
  }

  static bool _reached(Movement m, HealthDay h) =>
      (m.steps != null && h.steps >= m.steps!) ||
      (m.steps == null && m.minutes != null && h.workoutMinutes >= m.minutes!);

  // Actions run one at a time: a second tap waits for the first to finish
  // (and then sees its result) instead of interleaving with it.
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _load() async {
    final repo = _repo;
    final lib = await _lib();
    final now = _now();
    final today = gameDay(now);

    var p = await repo.loadPlayer();
    if (p == null) {
      p = PlayerState.initial(now);
      await repo.savePlayer(p);
    }
    // Back to the first day not closed yet: rollover rewrites those days, so
    // it has to see what is saved in them.
    final open = p.lastClosedDate?.addDays(1) ?? gameDay(p.createdAt);
    final recent = today.addDays(-60);
    final days = await repo.loadDays(
      from: open.compareTo(recent) < 0 ? open : recent,
    );
    final statusBefore = p.todayStatus;
    final r = rollover(player: p, days: days, today: today);
    for (final d in r.closedDays) {
      days[d.date] = d;
      await repo.saveDay(d);
    }
    // Only write when rollover changed something.
    if (r.player != p) await repo.savePlayer(r.player);
    p = r.player;
    if (p.schemaVersion < PlayerState.currentSchemaVersion) {
      PlayerState? migrated;
      try {
        var next = p;
        if (p.schemaVersion < 2) {
          final all = await repo.loadDays(from: gameDay(p.createdAt));
          // Only finished work counts; an in-progress quest is applied on
          // finish.
          final done = <LocalDate, DayRecord>{
            for (final e in all.entries)
              e.key: DayRecord(
                date: e.key,
                timeZone: e.value.timeZone,
                quest: _clearedOutcomes.contains(e.value.outcome)
                    ? e.value.quest
                    : null,
                penaltyQuest: e.value.penaltyCleared
                    ? e.value.penaltyQuest
                    : null,
              ),
          };
          next = next.copyWith(
            records: rebuildRecords(done, (s) => exerciseName(s, lib)),
          );
        }
        // v3: the AI rulebook is retired. Nothing else changes.
        next = next.copyWith(
          memory: SystemMemory(
            lastReview: p.memory.lastReview,
            verdicts: p.memory.verdicts,
          ),
          schemaVersion: PlayerState.currentSchemaVersion,
        );
        await repo.savePlayer(next);
        migrated = next;
      } catch (e) {
        // Stay on the old version and retry next launch rather than
        // blocking the app.
        debugPrint('Player migration failed: $e');
      }
      if (migrated != null) p = migrated;
    }
    if (p.todayStatus != statusBefore) {
      if (p.todayStatus == TodayStatus.penaltyZone) _events.add('penalty');
      if (p.todayStatus == TodayStatus.returnOfHunter) _events.add('return');
    }

    _player = p;
    _days
      ..clear()
      ..addAll(days);

    var rec = days[today] ?? DayRecord(date: today, timeZone: now.timeZoneName);
    final assessmentDue =
        p.todayStatus != TodayStatus.returnOfHunter &&
        nextAssessmentDue(p.assessments, today).compareTo(today) <= 0;
    if (rec.quest == null) {
      final kind = p.todayStatus == TodayStatus.returnOfHunter
          ? QuestKind.returnOfHunter
          : assessmentDue
          ? QuestKind.assessment
          : QuestKind.normal;
      rec = rec.copyWith(quest: _build(kind, lib, today));
    } else if (assessmentDue &&
        rec.quest!.kind == QuestKind.normal &&
        rec.startedAt == null &&
        rec.outcome == null) {
      // The assessment replaces a normal quest that has not been started.
      rec = rec.copyWith(quest: _build(QuestKind.assessment, lib, today));
    } else if (p.todayStatus == TodayStatus.returnOfHunter &&
        rec.quest!.kind == QuestKind.assessment &&
        rec.startedAt == null &&
        rec.outcome == null) {
      // A return day defers the assessment.
      rec = rec.copyWith(quest: _build(QuestKind.returnOfHunter, lib, today));
    }
    if (p.todayStatus == TodayStatus.penaltyZone &&
        !rec.penaltyCleared &&
        rec.penaltyQuest == null) {
      rec = rec.copyWith(penaltyQuest: _build(QuestKind.penalty, lib, today));
    }
    await _saveToday(_stamped(rec, p));
    await _reschedule();
  }

  /// Writes the calorie target into the day it belongs to.
  static DayRecord _stamped(DayRecord rec, PlayerState p) =>
      rec.copyWith(targetKcal: currentTarget(p, rec.date));

  /// Reloads when the game day has moved on since the last load.
  Future<void> _sync() async {
    await future;
    if (gameDay(_now()) != _today.date) await _load();
  }

  // ------------------------------------------------------------ AI System

  DateTime? _lastConsult;
  static const _consultCooldown = Duration(minutes: 10);

  void _consultLater({bool force = false}) => unawaited(
    _consult(force: force).catchError((Object e) {
      debugPrint('System consult failed: $e');
    }),
  );

  /// Manual "ask the System again" from the waiting card.
  Future<void> retrySystem() => _consult(force: true);

  /// True while today's main quest waits for the AI System (until 20:30;
  /// after that the stored rule-based quest takes over).
  bool get _awaitingSystem =>
      ref.read(systemBrainProvider).enabled &&
      _today.directive == null &&
      _today.startedAt == null &&
      _today.outcome == null &&
      _today.quest?.kind != QuestKind.assessment &&
      _today.appeal?.outcome != AppealOutcome.reduced &&
      !pastAiCutoff(_now());

  /// Asks the AI System for today's orders.
  /// Repeats on resume, at most every 10 minutes, until it answers or the
  /// 20:30 cutoff passes. The stored rule-based quest is the fallback.
  /// Runs outside the action queue while the AI thinks, so the Player can
  /// keep logging; one at a time.
  Future<void> _consult({bool force = false}) async {
    final running = _consulting;
    if (running != null) {
      await running;
      if (!force) return;
    }
    final run = _askOrders(force: force);
    _consulting = run;
    try {
      await run;
    } finally {
      if (identical(_consulting, run)) _consulting = null;
    }
  }

  Future<void>? _consulting;

  Future<void> _askOrders({required bool force}) async {
    await future;
    final brain = ref.read(systemBrainProvider);
    if (!brain.enabled) return;
    final now = _now();
    if (!force &&
        _lastConsult != null &&
        now.difference(_lastConsult!) < _consultCooldown) {
      return;
    }
    _lastConsult = now;
    if (_today.directive != null || pastAiCutoff(now)) return;

    final repo = _repo;
    await _warmHealth();
    final (date, ctx) = await _serial(
      () async => (_today.date, await _context(_today.quest)),
    );
    final orders = await brain.dailyOrders(ctx, lookup: _lookup);
    if (!ref.mounted || !identical(_repo, repo)) return;
    await _serial(() => _applyOrders(date, ctx, orders));
  }

  Future<void> _applyOrders(
    LocalDate date,
    Map<String, dynamic> ctx,
    DailyOrders? orders,
  ) async {
    if (orders == null || _today.date != date || _today.directive != null) {
      _emit();
      return;
    }
    _walkDate = date;
    _walkTarget = orders.walkSteps;
    var rec = _today.copyWith(directive: orders.directive);
    // The side quest needs Health data to track it; without it, none.
    if (ctx.containsKey('health') && orders.movement != null) {
      rec = rec.copyWith(movement: orders.movement);
    }
    // Only replace quests the Player has not started, and never after the
    // cutoff (the fallback may already be in the Player's hands).
    if (rec.startedAt == null && !pastAiCutoff(_now())) {
      final base = rec.quest;
      // A quest the System reduced after an appeal is never replaced.
      if (base != null &&
          base.kind != QuestKind.assessment &&
          rec.outcome == null &&
          rec.appeal?.outcome != AppealOutcome.reduced) {
        final q = await _aiMainQuest(orders.quest, base);
        if (q != null) rec = rec.copyWith(quest: q);
      }
      final pen = rec.penaltyQuest;
      if (pen != null && !rec.penaltyCleared) {
        final q = parseAiQuest(
          orders.penalty,
          kind: QuestKind.penalty,
          focus: pen.focus,
          baseXp: rewardXp(QuestKind.penalty, streak: _player.streak),
        );
        if (q != null) rec = rec.copyWith(penaltyQuest: q);
      }
    }
    await _saveToday(rec);
    // A target already passed today pays at once.
    if (_healthDate == _today.date) await _payMovement();
    await _reschedule();
    _emit();
  }

  /// The AI's main quest for a day built as [base]. A normal or Return day
  /// whose orders hold fewer than [minDayExercises] distinct exercises is
  /// padded with floor-level sets from other ladders rather than refused.
  /// Not with [pad] false: a wish could be about what the padding brings back.
  Future<QuestPlan?> _aiMainQuest(
    Object? raw,
    QuestPlan base, {
    bool pad = true,
  }) async {
    final xp = rewardXp(base.kind, streak: _player.streak);
    final q = parseAiQuest(raw, kind: base.kind, focus: base.focus, baseXp: xp);
    if (q != null || !pad) return q;
    if (base.kind != QuestKind.normal &&
        base.kind != QuestKind.returnOfHunter) {
      return null;
    }
    final thin = parseAiQuest(
      raw,
      kind: base.kind,
      focus: base.focus,
      baseXp: xp,
      minExercises: 1,
      minSets: 1,
    );
    if (thin == null) return null;
    final distinct = {
      for (final x in thin.sets) exerciseKey(x.name ?? x.exerciseId),
    }.length;
    if (distinct >= minDayExercises) return null;
    return padToFloor(thin, _player, await _lib());
  }

  /// Fresh orders asked for twice a day at most.
  static const maxRerolls = 2;

  /// Why "Ask the System again" is refused now, or null when it is open.
  String? _rerollBlock() {
    final rec = _today;
    final q = rec.quest;
    if (!ref.read(systemBrainProvider).enabled) return 'The System is offline';
    if (rec.outcome != null) return 'Today is already cleared';
    if (q == null) return 'No quest to replace';
    if (q.kind != QuestKind.normal && q.kind != QuestKind.returnOfHunter) {
      return 'This quest cannot be re-rolled';
    }
    if (_inPenalty) return 'Penalty Zone: clear the penalty first';
    if (rec.path != null && rec.path != DayPath.full) {
      return 'Today already uses a reduced path';
    }
    if (rec.rerolls >= maxRerolls) return 'No more new orders today';
    if (_pastRerollCutoff(_now())) return 'The System has closed for today';
    return null;
  }

  /// Unlike [pastAiCutoff], the small hours before 06:00 are open: they
  /// force the consult the early fallback skipped.
  bool _pastRerollCutoff(DateTime now) =>
      now.hour > 20 || (now.hour == 20 && now.minute >= 30);

  /// True when [rerollQuest] is open right now (for the Home button).
  static bool canReroll(GameView v, DateTime now, {required bool enabled}) {
    final rec = v.today;
    final q = rec.quest;
    return enabled &&
        rec.outcome == null &&
        q != null &&
        (q.kind == QuestKind.normal || q.kind == QuestKind.returnOfHunter) &&
        (rec.path == null || rec.path == DayPath.full) &&
        rec.rerolls < maxRerolls &&
        !(now.hour > 20 || (now.hour == 20 && now.minute >= 30)) &&
        v.activeQuest?.kind != QuestKind.penalty &&
        v.player.todayStatus != TodayStatus.penaltyZone;
  }

  /// "Ask the System again": fresh orders replace today's main quest, the
  /// sets already done staying in front. Returns false when the System is
  /// silent (nothing changes, nothing is spent). The slow AI call runs
  /// outside the action queue; state is re-validated before saving.
  /// [note] is what the Player asks for in them.
  Future<bool> rerollQuest({String? note}) async {
    await _warmHealth();
    final prep = await _serial(() async {
      await _sync();
      final why = _rerollBlock();
      if (why != null) throw StateError(why);
      return (
        date: _today.date,
        rerolls: _today.rerolls,
        context: {
          ...await _context(_today.quest),
          if (note != null && note.isNotEmpty) 'playerRequest': note,
        },
      );
    });
    final orders = await ref
        .read(systemBrainProvider)
        .dailyOrders(prep.context, lookup: _lookup);
    if (orders == null) return false;
    return _serial(() async {
      await _sync();
      if (_today.date != prep.date || _today.rerolls != prep.rerolls) {
        throw StateError('Too late for new orders');
      }
      final why = _rerollBlock();
      if (why != null) throw StateError(why);
      final base = _today.quest!;
      final fresh = await _aiMainQuest(
        orders.quest,
        base,
        pad: note == null || note.isEmpty,
      );
      if (fresh == null) return false;
      _walkDate = prep.date;
      _walkTarget = orders.walkSteps;
      var rec = _today.copyWith(
        directive: orders.directive,
        quest: _keepDone(base, fresh),
        rerolls: _today.rerolls + 1,
      );
      if (prep.context.containsKey('health') && orders.movement != null) {
        rec = rec.copyWith(movement: orders.movement);
      }
      await _stopRest();
      await _saveToday(rec);
      await _reschedule();
      _emit();
      return true;
    });
  }

  /// A rest timer must not outlive the quest it was timing.
  Future<void> _stopRest() async {
    try {
      await ref.read(notificationServiceProvider).cancelRestEnd();
    } catch (e) {
      debugPrint('cancelRestEnd failed: $e');
    }
  }

  /// The System's late-walk target for [_walkDate] (not persisted: a restart
  /// falls back to the default).
  LocalDate? _walkDate;
  int? _walkTarget;

  Future<Map<String, dynamic>> _context(QuestPlan? quest) async => systemRecord(
    base: {
      ...brainContext(
        player: _player,
        days: _days,
        today: _today.date,
        todaysQuest: quest,
        penaltyOwed: _inPenalty,
        lib: await _lib(),
      ),
      'stats': _player.stats.toJson(),
      'titles': _player.titles.toList(),
      if (_player.heavyDayFor == _today.date) 'heavyDay': true,
      ..._healthContext(),
    },
    player: _player,
    days: _days,
    today: _today.date,
    health: _knownHealth(),
    healthWeights: _healthWeights,
    waterBehind: waterBehindMl(
      loggedMl: waterTotalMl(_today.water),
      targetMl: _waterTarget(_today),
      at: _now(),
    ),
    muscles: muscleWeek(
      {..._days, _today.date: _today},
      _today.date,
      _player.rank,
      await _lib(),
    ),
  );

  /// Past days already read from Health; they no longer change.
  final Map<LocalDate, HealthDay> _pastHealth = {};

  /// Apple Health weights as last read.
  Map<LocalDate, double> _healthWeights = const {};

  Map<LocalDate, HealthDay> _knownHealth() => {
    ..._pastHealth,
    if (_health != null && _healthDate == _today.date) _today.date: _health!,
  };

  /// Reads today and the days of the shared record from Health. Can be slow:
  /// call it before entering the action queue. Never throws.
  Future<void> _warmHealth() async {
    await future;
    final date = _today.date;
    final source = ref.read(healthSourceProvider);
    final weights = source
        .weights(date.addDays(1 - healthWeightDays), date)
        .timeout(healthReadTimeout)
        .then((w) => _healthWeights = w)
        .catchError((Object e) {
          debugPrint('Health weights failed: $e');
          return _healthWeights;
        });
    try {
      final now = await source.day(date).timeout(healthReadTimeout);
      if (now == null) return;
      _health = now;
      _healthDate = date;
      await _readPast([
        for (var i = 1; i < recordDays; i++) date.addDays(-i),
      ]).timeout(healthReadTimeout);
    } catch (e) {
      debugPrint('Health context failed: $e');
    } finally {
      await weights;
    }
  }

  Future<void> _readPast(List<LocalDate> dates) async => _pastHealth.addAll(
    await readHealthDays(ref.read(healthSourceProvider), [
      for (final d in dates)
        if (!_pastHealth.containsKey(d)) d,
    ]),
  );

  /// `{health: {today, last7}}` of summary numbers, or nothing when the
  /// source has no data (not connected, denied, Android).
  Map<String, dynamic> _healthContext() {
    final date = _today.date;
    final today = _healthDate == date ? _health : null;
    if (today == null) return const {};
    return {
      'health': {
        'today': today.toJson(),
        'last7': [
          for (var i = 7; i >= 1; i--)
            if (_pastHealth[date.addDays(-i)]?.toJson() case final h?
                when h.isNotEmpty)
              {'date': date.addDays(-i).toKey(), ...h},
        ],
      },
    };
  }

  /// Longest stretch of Health days one look-up reads.
  static const _healthLookupDays = 92;

  /// Answers the AI's look-ups from any past date. Must stay outside the
  /// action queue: the caller may hold it.
  Future<List<Map<String, dynamic>>> _lookup(List<RecordLookup> wanted) async {
    final today = _today.date;
    final player = _player;
    final first = gameDay(player.createdAt);
    LocalDate clip(LocalDate d) => d.compareTo(first) < 0
        ? first
        : d.compareTo(today) > 0
        ? today
        : d;
    return [
      for (final w in wanted)
        await () async {
          var l = RecordLookup(w.kind, clip(w.from), clip(w.to));
          try {
            String? note;
            if (l.kind == RecordKind.health) {
              if (l.from.daysUntil(l.to) >= _healthLookupDays) {
                l = RecordLookup(
                  l.kind,
                  l.to.addDays(1 - _healthLookupDays),
                  l.to,
                );
                note = 'Only the newest $_healthLookupDays days were read.';
              }
              await _readPast([
                for (var d = l.from; d.compareTo(l.to) <= 0; d = d.addDays(1))
                  if (d != today) d,
              ]);
            }
            final older = l.from.compareTo(today.addDays(-60)) < 0
                ? await _repo.loadHistory(from: l.from)
                : null;
            if (older?.complete == false) {
              note = 'Offline: some older days may be missing.';
            }
            final days = {...?older?.days, ..._days};
            return {
              ...lookupResult(
                l,
                days,
                player,
                health: _knownHealth(),
                today: today,
              ),
              'note': ?note,
            };
          } catch (e) {
            debugPrint('Look-up failed: $e');
            return {...l.toJson(), 'error': 'unavailable'};
          }
        }(),
    ];
  }

  /// Asks for a verdict on the quest just finished on [date]. Runs outside the
  /// action queue while the AI thinks, so the Player can keep logging.
  Future<void> _judge(LocalDate date, QuestPlan quest) async {
    final brain = ref.read(systemBrainProvider);
    if (!brain.enabled) return;
    final repo = _repo;
    await _warmHealth();
    if (!ref.mounted || !identical(_repo, repo)) return;
    final ctx = await _serial(
      () async => _today.date == date ? await _context(quest) : null,
    );
    if (ctx == null) return;
    final v = await brain.verdict(ctx);
    if (v == null || !ref.mounted || !identical(_repo, repo)) return;
    await _serial(() async {
      if (_today.date != date) return;
      final d = (_today.directive ?? const SystemDirective()).withVerdict(v);
      await _saveToday(_today.copyWith(directive: d));
      _events.add('verdict');
      _emit();
    });
  }

  // ------------------------------------------------------------ plan logic

  Focus _focus(LocalDate today) {
    final monday = today.addDays(-(today.weekday - 1));
    final recoveryThisWeek = _days.values.any(
      (d) =>
          d.date.compareTo(monday) >= 0 &&
          d.date.compareTo(today) < 0 &&
          _clearedOutcomes.contains(d.outcome) &&
          d.quest?.focus == Focus.recovery,
    );
    return focusFor(_player, today, recoveryThisWeek: recoveryThisWeek);
  }

  QuestPlan _build(QuestKind kind, ExerciseLibrary lib, LocalDate today) {
    final focus = _focus(today);
    switch (kind) {
      case QuestKind.rankTrial:
      case QuestKind.jobChange:
        throw StateError('$kind cannot be built here');
      case QuestKind.assessment:
        return buildAssessment(lib);
      default:
        return buildQuest(
          kind,
          _player,
          focus,
          lib,
          recoveryWeek: isRecoveryWeek(programWeek(_player, today)),
        );
    }
  }

  /// An excused day owes nothing: the penalty waits for the next day.
  bool get _inPenalty =>
      _player.todayStatus == TodayStatus.penaltyZone &&
      !_today.penaltyCleared &&
      _today.outcome != DayOutcome.excused;

  QuestPlan? get _active {
    if (_today.startedAt == null) return null;
    // A pending penalty stays startable even after a carried-over clear.
    if (_inPenalty) return _today.penaltyQuest;
    if (_today.outcome != null) return null;
    return _today.quest;
  }

  void _checkStartable() {
    if (_today.outcome != null) {
      throw StateError('Today is already cleared');
    }
  }

  // --------------------------------------------------------------- actions

  Future<void> startQuest(QuestKind kind) => _serial(() => _startQuest(kind));

  Future<void> _startQuest(QuestKind kind) async {
    await _sync();
    if (kind != QuestKind.penalty) _checkStartable();
    if (_inPenalty && kind != QuestKind.penalty) {
      throw StateError('Penalty Zone: clear the penalty quest first');
    }
    final now = _now();
    // The assessment cannot be swapped for an easier quest: only itself and
    // the penalty may be started (the day's logged sets are never replaced).
    if (_today.quest?.kind == QuestKind.assessment &&
        kind != QuestKind.assessment &&
        kind != QuestKind.penalty) {
      throw StateError('The Hunter Assessment is due: start it first');
    }
    switch (kind) {
      case QuestKind.penalty:
        if (!_inPenalty) throw StateError('No penalty quest pending');
      case QuestKind.normal:
        if (_awaitingSystem) {
          throw StateError('The System is preparing the quest');
        }
        if (_player.todayStatus == TodayStatus.returnOfHunter) {
          throw StateError('Return of the Hunter day: normal quest locked');
        }
      case QuestKind.returnOfHunter:
        if (_awaitingSystem) {
          throw StateError('The System is preparing the quest');
        }
        if (_player.todayStatus != TodayStatus.returnOfHunter) {
          throw StateError('Not a Return of the Hunter day');
        }
      case QuestKind.fatigued:
        break;
      case QuestKind.emergency:
        if (now.hour < 22 && now.hour >= 1) {
          throw StateError('Emergency quest unlocks at 22:00');
        }
      case QuestKind.assessment:
        if (_today.quest?.kind != QuestKind.assessment) {
          throw StateError('No assessment due today');
        }
      case QuestKind.rankTrial:
      case QuestKind.jobChange:
        throw StateError('$kind cannot be started yet');
      case QuestKind.awakening:
        throw StateError('Use completeAwakening()');
    }

    final lib = await _lib();
    var rec = _today.copyWith(startedAt: _today.startedAt ?? now);
    if (kind == QuestKind.penalty) {
      rec = rec.copyWith(
        penaltyQuest:
            rec.penaltyQuest ?? _build(QuestKind.penalty, lib, rec.date),
      );
    } else {
      final existing = rec.quest;
      final reduced =
          _today.appeal?.outcome == AppealOutcome.reduced &&
          (kind == QuestKind.normal || kind == QuestKind.returnOfHunter);
      final keep = existing != null && (existing.kind == kind || reduced);
      if (!keep) rec = rec.copyWith(quest: _build(kind, lib, rec.date));
    }
    await _saveToday(rec);
    unawaited(_reschedule());
    _emit();
  }

  /// "Pause for later": progress is already saved per set. The set on
  /// screen (started, not logged) is un-started so a later resume times it
  /// afresh instead of counting the break.
  Future<void> pauseQuest() => _serial(_pauseQuest);

  Future<void> _pauseQuest() async {
    await _sync();
    final active = _active;
    if (active == null) return;
    if (!active.sets.any((s) => !s.done && s.startedAt != null)) return;
    final sets = [
      for (final s in active.sets)
        s.done || s.startedAt == null
            ? s
            : s.copyWith(startedAt: null, restTakenSeconds: null),
    ];
    final plan = active.copyWith(sets: sets);
    await _saveToday(
      _inPenalty
          ? _today.copyWith(penaltyQuest: plan)
          : _today.copyWith(quest: plan),
    );
    _emit();
  }

  /// A longer gap than this between sets is a break, not a rest.
  static const _maxRestSeconds = 30 * 60;

  /// Marks set [index] as started now and records the rest taken since the
  /// previous set finished.
  Future<void> startSet(int index) => _serial(() => _startSet(index));

  Future<void> _startSet(int index) async {
    await _sync();
    final active = _active;
    if (active == null) {
      _emit();
      throw StateError('No active quest');
    }
    if (index < 0 || index >= active.sets.length) {
      throw RangeError.index(index, active.sets, 'index');
    }
    if (active.sets[index].startedAt != null || active.sets[index].done) {
      return; // already started or logged: keep the first timing
    }
    final now = _now();
    final prev = index > 0 ? active.sets[index - 1].finishedAt : null;
    final sets = [...active.sets];
    sets[index] = sets[index].copyWith(
      startedAt: now,
      restTakenSeconds:
          prev == null || now.difference(prev).inSeconds > _maxRestSeconds
          ? null
          : now.difference(prev).inSeconds.clamp(0, 1 << 30),
    );
    final plan = active.copyWith(sets: sets);
    await _saveToday(
      _inPenalty
          ? _today.copyWith(penaltyQuest: plan)
          : _today.copyWith(quest: plan),
    );
    _emit();
  }

  Future<void> logSet(int index, {int? reps, int? seconds}) =>
      _serial(() => _logSet(index, reps: reps, seconds: seconds));

  Future<void> _logSet(int index, {int? reps, int? seconds}) async {
    await _sync();
    final active = _active;
    if (active == null) {
      _emit(); // a day rollover in _sync must still reach the UI
      throw StateError('No active quest');
    }
    if (index < 0 || index >= active.sets.length) {
      throw RangeError.index(index, active.sets, 'index');
    }
    final sets = [...active.sets];
    var s = sets[index];
    if (reps != null) s = s.copyWith(loggedReps: reps);
    if (seconds != null) s = s.copyWith(loggedSeconds: seconds);
    final now = _now();
    s = s.copyWith(
      startedAt: s.startedAt ?? now,
      finishedAt: s.finishedAt ?? now,
    );
    sets[index] = s;
    final plan = active.copyWith(sets: sets);
    await _saveToday(
      _inPenalty
          ? _today.copyWith(penaltyQuest: plan)
          : _today.copyWith(quest: plan),
    );
    // Keeps the evening reminder's "what is left" current.
    unawaited(_reschedule());
    _emit();
  }

  Future<void> finishQuest() async {
    // The Health read can be slow: do it outside the action queue.
    final steps = await _assessmentSteps();
    return _serial(() => _finishQuest(avgSteps: steps));
  }

  /// Average daily steps over the last 14 days, only while an assessment is
  /// the quest in hand. Null without Health data.
  Future<int?> _assessmentSteps() async {
    await future;
    if (_today.quest?.kind != QuestKind.assessment) return null;
    try {
      final source = ref.read(healthSourceProvider);
      final date = _today.date;
      final days = await Future.wait([
        for (var i = 1; i <= 14; i++) source.day(date.addDays(-i)),
      ]);
      final steps = [
        for (final d in days)
          if (d != null) d.steps,
      ];
      if (steps.isEmpty) return null;
      return (steps.reduce((a, b) => a + b) / steps.length).round();
    } catch (e) {
      debugPrint('Assessment steps failed: $e');
      return null;
    }
  }

  Future<void> _finishQuest({int? avgSteps}) async {
    await future;
    final active = _active;
    if (active == null) {
      // Retrying a finish that already committed is a no-op.
      if (_today.outcome != null || _today.penaltyCleared) return;
      throw StateError('No active quest');
    }
    final isPenalty = _inPenalty;
    if (!active.sets.any((s) => s.done)) {
      throw StateError('Log at least one set before finishing');
    }
    final now = _now();

    // Game day moved on while the quest was open: let rollover close the old
    // day under its normal rules, then credit the session to the new day.
    if (gameDay(now) != _today.date) {
      final startedAt = _today.startedAt;
      await _load();
      if (isPenalty) {
        if (!_inPenalty) {
          _emit();
          throw StateError('Penalty quest expired with its game day');
        }
        await _saveToday(
          _today.copyWith(penaltyQuest: active, startedAt: startedAt),
        );
      } else {
        if (_today.outcome != null) {
          _emit();
          throw StateError('Today is already cleared');
        }
        await _saveToday(_today.copyWith(quest: active, startedAt: startedAt));
      }
    }

    final before = _player;
    var p = _player;

    final lib = await _lib();
    String nameOf(ExerciseSet s) => exerciseName(s, lib);

    if (isPenalty) {
      final recs = applyQuest(p.records, active, _today.date, nameOf);
      p = p.copyWith(
        records: recs,
        totalXp:
            p.totalXp +
            (active.xp ?? rewardXp(QuestKind.penalty, streak: p.streak)),
      );
      // startedAt is reset so the day's main quest can be started afresh.
      await _commit(
        before,
        p,
        _today.copyWith(
          penaltyQuest: active,
          penaltyCleared: true,
          startedAt: null,
        ),
        extraEvents: _recordEventStrings(before.records, recs),
      );
      await _reschedule();
      _emit();
      return;
    }
    final quest = active;

    final kind = quest.kind;
    final today = _today.date;

    p = p.copyWith(
      totalXp: p.totalXp + (quest.xp ?? rewardXp(kind, streak: p.streak)),
    );

    final newRecords = applyQuest(p.records, quest, today, nameOf);
    p = p.copyWith(
      ladders: _advanceLadders(p.ladders, quest, lib),
      records: newRecords,
      rotationIndex:
          const {
            QuestKind.normal,
            QuestKind.fatigued,
            QuestKind.emergency,
            QuestKind.returnOfHunter,
          }.contains(kind)
          ? p.rotationIndex + 1
          : p.rotationIndex,
      streak: p.streak + 1,
      totalClears: p.totalClears + 1,
    );

    final outcome = switch (kind) {
      QuestKind.fatigued => DayOutcome.clearedFatigued,
      QuestKind.emergency => DayOutcome.clearedEmergency,
      _ => DayOutcome.cleared,
    };
    final extra = <String>[];
    if (kind == QuestKind.assessment) {
      final result = scoreAssessment(
        quest,
        date: today,
        sen: senScore(_days, today: today, createdAt: gameDay(p.createdAt)),
        waistCm: p.bodyChecks.isEmpty
            ? null
            : p.bodyChecks
                  .reduce((a, b) => b.date.compareTo(a.date) >= 0 ? b : a)
                  .waistCm,
        avgSteps: avgSteps,
        current: before.rank,
      );
      p = p.copyWith(
        assessments: [...p.assessments, result],
        rank: result.rankAfter,
      );
      extra.add('assessment');
    }
    final pending = _inPenalty;
    await _commit(
      before,
      p,
      _today.copyWith(
        outcome: outcome,
        finishedAt: now,
        quest: quest,
        // A full workout after choosing the walk drops the walk: the day
        // is a full clear and the reduced slot is released.
        walk: _today.walk?.done == false ? null : _today.walk,
        path: _today.path == DayPath.walk && _today.walk?.done == false
            ? DayPath.full
            : _today.path ??
                  (kind == QuestKind.assessment
                      ? DayPath.assessment
                      : DayPath.full),
        // Penalty still owed: free startedAt so the penalty can be started.
        startedAt: pending ? null : _today.startedAt,
      ),
      extraEvents: [
        ..._recordEventStrings(before.records, newRecords),
        ...extra,
      ],
    );
    await _reschedule();
    _emit();
    final judgedDate = _today.date;
    unawaited(
      _judge(judgedDate, quest).catchError((Object e) {
        debugPrint('System verdict failed: $e');
      }),
    );
  }

  // --------------------------------------------------------------- appeals

  /// Speak to the System. Before or during today's quest, never once it is
  /// closed, once per day. Returns the stored appeal, or null when the System is
  /// silent (nothing is stored then). The slow AI call runs outside the
  /// action queue; state is re-validated before anything is saved.
  Future<Appeal?> appeal(String text) => _guardAppeal(() => _appeal(text));

  bool _appealPending = false;

  /// One System conversation at a time: a second call throws at once.
  Future<Appeal?> _guardAppeal(Future<Appeal?> Function() run) async {
    if (_appealPending) throw StateError('The System is already listening');
    _appealPending = true;
    try {
      return await run();
    } finally {
      _appealPending = false;
    }
  }

  Future<Appeal?> _appeal(String text) async {
    final t = text.trim();
    await _warmHealth();
    final ctx = await _serial(() async {
      await _sync();
      _checkAppealText(t);
      if (_today.appeal != null) throw StateError('Already spoke today');
      if (_today.outcome != null || (_inPenalty && _today.startedAt != null)) {
        throw StateError('Too late to appeal');
      }
      return (
        date: _today.date,
        context: {
          ...await _context(_today.quest),
          'appeal': {'text': t},
          'excusedLast7Days': excusedInLast7(_days, _today.date),
        },
      );
    });
    final reply = await ref
        .read(systemBrainProvider)
        .appeal(ctx.context, lookup: _lookup);
    if (reply == null) return null;
    return _serial(() async {
      await _sync();
      if (_today.date != ctx.date) throw StateError('Too late to appeal');
      if (_today.appeal != null) throw StateError('Already spoke today');
      if (_today.outcome != null || (_inPenalty && _today.startedAt != null)) {
        throw StateError('Too late to appeal');
      }
      final date = _today.date;
      // The code-side guardrail: a third excuse in 7 days becomes reduced.
      // An excuse stays excused even while a penalty is owed: the penalty
      // carries over to the next day that is not excused.
      // Reduced shares one cap with tired and walk: past it, the quest stands.
      var outcome = enforceExcuseLimit(reply.outcome, _days, date);
      // A day already on a reduced path (tired, walk, reduced) cannot be
      // reduced a second time either.
      if (outcome == AppealOutcome.reduced &&
          (!reducedAvailable(_days, date) ||
              (_today.path != null && _today.path != DayPath.full))) {
        outcome = AppealOutcome.denied;
      }
      final now = _now();
      var rec = _today;
      if (outcome == AppealOutcome.excused) {
        rec = rec.copyWith(outcome: DayOutcome.excused, finishedAt: now);
      } else if (outcome == AppealOutcome.reduced) {
        rec = rec.copyWith(
          quest: _keepDone(rec.quest, await _reducedQuest(reply.quest, rec)),
          path: DayPath.reduced,
        );
      }
      final appeal = Appeal(
        text: t,
        reply: reply.reply,
        outcome: outcome,
        at: now,
      );
      if (rec != _today) await _stopRest();
      await _saveToday(rec.copyWith(appeal: appeal));
      await _reschedule();
      _emit();
      return appeal;
    });
  }

  void _checkAppealText(String t) {
    if (t.isEmpty) throw StateError('Say what is happening');
    if (t.length > maxAppealLength) throw StateError('Appeal too long');
  }

  /// One follow-up to today's appeal. The ruling stands; the System answers.
  Future<Appeal?> appealFollowUp(String text) =>
      _guardAppeal(() => _appealFollowUp(text));

  Future<Appeal?> _appealFollowUp(String text) async {
    final t = text.trim();
    await _warmHealth();
    final prep = await _serial(() async {
      await _sync();
      _checkAppealText(t);
      final a = _today.appeal;
      if (a == null) throw StateError('No appeal to follow up');
      if (a.followUp != null) throw StateError('Already followed up');
      return (
        date: _today.date,
        appeal: a,
        context: {
          ...await _context(_today.quest),
          'appeal': {
            'text': a.text,
            'outcome': a.outcome.name,
            'reply': a.reply,
            'followUp': t,
          },
          'excusedLast7Days': excusedInLast7(_days, _today.date),
        },
      );
    });
    final reply = await ref
        .read(systemBrainProvider)
        .appeal(prep.context, lookup: _lookup);
    if (reply == null) return null;
    return _serial(() async {
      await _sync();
      if (_today.date != prep.date) throw StateError('Too late to appeal');
      final a = _today.appeal;
      if (a == null || a != prep.appeal) return null;
      if (a.followUp != null) throw StateError('Already followed up');
      final next = a.withFollowUp(t, reply.reply);
      await _saveToday(_today.copyWith(appeal: next));
      _emit();
      return next;
    });
  }

  // ------------------------------------------------------- walk, plan ahead

  /// "Finish with a walk", 21:30-22:30: the day is cleared by walking
  /// (System steps, else 4,000 steps / 40 min) at half XP. Steps count from
  /// now. Shares the reduced cap; never on assessment days or in penalty.
  Future<void> chooseWalk() => _serial(_chooseWalk);

  Future<void> _chooseWalk() async {
    await _sync();
    final now = _now();
    final rec = _today;
    if (rec.outcome != null) throw StateError('Today is already cleared');
    if (rec.quest?.kind == QuestKind.assessment) {
      throw StateError('The Hunter Assessment cannot be replaced');
    }
    if (_inPenalty) throw StateError('Penalty Zone: clear the penalty first');
    if (!walkWindowOpen(now)) {
      throw StateError('The walk opens at 21:30 and closes at 22:30');
    }
    if (rec.path != null && rec.path != DayPath.full) {
      throw StateError('Today already uses a reduced path');
    }
    if (!reducedAvailable(_days, rec.date)) {
      throw StateError('Reduced days used up: 2 per 7 days');
    }
    final target = _walkDate == rec.date ? _walkTarget : null;
    await _saveToday(
      rec.copyWith(
        path: DayPath.walk,
        walk: WalkState(
          chosenAt: now,
          targetSteps: target ?? defaultWalkSteps,
          targetMinutes: defaultWalkMinutes,
        ),
      ),
    );
    await _reschedule();
    _emit();
  }

  /// Manual "Walk done" for a Player without Health: at least 30 minutes
  /// (or the target when it is shorter).
  Future<void> logWalkMinutes(int minutes) =>
      _serial(() => _logWalkMinutes(minutes));

  Future<void> _logWalkMinutes(int minutes) async {
    await _sync();
    final walk = _today.walk;
    if (walk == null) throw StateError('No walk chosen today');
    if (walk.done || _today.outcome != null) {
      throw StateError('Today is already cleared');
    }
    final need =
        walk.targetMinutes == null || walk.targetMinutes! > minWalkMinutes
        ? minWalkMinutes
        : walk.targetMinutes!;
    if (minutes < need) throw StateError('Walk at least $need minutes');
    await _completeWalk();
    _emit();
  }

  /// Clears today by the walk: streak +1, half XP. Caller holds `_serial`.
  Future<void> _completeWalk() async {
    final walk = _today.walk;
    if (walk == null || walk.done || _today.outcome != null) return;
    if (_inPenalty) return;
    final before = _player;
    final p = before.copyWith(
      totalXp:
          before.totalXp +
          rewardXp(QuestKind.normal, streak: before.streak) ~/ 2,
      streak: before.streak + 1,
      totalClears: before.totalClears + 1,
    );
    await _commit(
      before,
      p,
      _today.copyWith(
        walk: walk.copyWith(done: true),
        outcome: DayOutcome.clearedFatigued,
        finishedAt: _now(),
        path: DayPath.walk,
      ),
      extraEvents: const ['walk'],
    );
    await _reschedule();
  }

  /// "Tomorrow is heavy", 18:00-01:00, at most 2 per rolling 7 days: the
  /// next day's orders are built short (morning block + evening block).
  Future<void> planHeavyDay() => _serial(_planHeavyDay);

  /// Why planning tomorrow as heavy is refused now, or null.
  String? _heavyBlock() {
    if (!planAheadWindowOpen(_now())) return 'Planning ahead opens at 18:00';
    final tomorrow = _today.date.addDays(1);
    if (_inPenalty) return 'Penalty Zone: clear the penalty first';
    if (_player.todayStatus != TodayStatus.returnOfHunter &&
        nextAssessmentDue(_player.assessments, tomorrow).compareTo(tomorrow) <=
            0) {
      return 'Tomorrow is a Hunter Assessment day';
    }
    if (_player.heavyDayFor == tomorrow) return 'Tomorrow is already planned';
    if (heavyPlansInLast7(_player.heavyPlans, tomorrow) >= maxHeavyPerWeek) {
      return 'Plan-ahead used up: 2 per 7 days';
    }
    return null;
  }

  Future<void> _planHeavyDay() async {
    await _sync();
    final why = _heavyBlock();
    if (why != null) throw StateError(why);
    final tomorrow = _today.date.addDays(1);
    final plans = [
      for (final d in _player.heavyPlans)
        if (d.compareTo(tomorrow.addDays(-6)) >= 0) d,
      tomorrow,
    ];
    await _repo.savePlayer(
      _player.copyWith(heavyDayFor: tomorrow, heavyPlans: plans),
    );
    _player = _player.copyWith(heavyDayFor: tomorrow, heavyPlans: plans);
    // Orders that already exist for tomorrow and are untouched are rebuilt.
    final next = _days[tomorrow];
    if (next != null &&
        next.startedAt == null &&
        next.outcome == null &&
        next.directive != null) {
      // The quest goes too: it is rebuilt when the day loads.
      final cleared = next.copyWith(directive: null, quest: null);
      await _repo.saveDay(cleared);
      _days[tomorrow] = cleared;
    }
    unawaited(_reschedule());
    _emit();
  }

  // ---------------------------------------------------------------- tired

  /// Minutes for the Tired path.
  static const tiredMinutes = (15, 20);

  /// One-tap "Tired": from 17:00, the undone sets become a 15-20 minute
  /// version. Sets already logged (e.g. a morning block) stay. Clears the day
  /// for the streak at half XP. Shares the reduced cap (2 per rolling 7 days)
  /// with walk and appeal-reduced days. Never on assessment days.
  Future<void> useTired() => _serial(_useTired);

  /// Why the short version is refused now, or null.
  String? _tiredBlock() {
    final rec = _today;
    final quest = rec.quest;
    if (quest == null) return 'No quest to reduce';
    if (rec.outcome != null) return 'Today is already cleared';
    if (quest.kind == QuestKind.assessment) {
      return 'The Hunter Assessment cannot be reduced';
    }
    if (_inPenalty) return 'Penalty Zone: clear the penalty first';
    if (!tiredWindowOpen(_now())) return 'Tired opens at 17:00';
    if (rec.path != null && rec.path != DayPath.full) {
      return 'Today already uses a reduced path';
    }
    if (!reducedAvailable(_days, rec.date)) {
      return 'Reduced days used up: 2 per 7 days';
    }
    if (quest.sets.every((s) => s.done)) return 'Nothing left to reduce';
    return null;
  }

  Future<void> _useTired() async {
    await _sync();
    final why = _tiredBlock();
    if (why != null) throw StateError(why);
    final rec = _today;
    final quest = rec.quest!;
    final reduced = await _reducedQuest(null, rec, range: tiredMinutes);
    // The slow part is over: re-check nothing moved while it ran.
    if (_today.outcome != null || _today.date != rec.date) {
      throw StateError('Today is already cleared');
    }
    final plan = _keepDone(quest, reduced);
    await _saveToday(_today.copyWith(quest: plan, path: DayPath.tired));
    await _reschedule();
    _emit();
  }

  /// [reduced] with the sets already logged in [old] kept in front, so a
  /// reduced path never loses work.
  QuestPlan _keepDone(QuestPlan? old, QuestPlan reduced) {
    final kept = [
      for (final s in old?.sets ?? const <ExerciseSet>[])
        if (s.done) s,
    ];
    if (kept.isEmpty) return reduced;
    final draft = reduced.copyWith(sets: [...kept, ...reduced.sets]);
    return draft.copyWith(estimatedMinutes: estimateMinutes(draft));
  }

  /// Minutes for a reduced quest.
  static const reducedMinutes = (10, 20);

  /// The AI's shorter quest when it parses (10-20 min, 2+ exercises, 4+
  /// sets), else the built-in emergency circuit. Counts as a full clear.
  Future<QuestPlan> _reducedQuest(
    Object? raw,
    DayRecord rec, {
    (int, int) range = reducedMinutes,
  }) async {
    final base = rec.quest;
    final focus = base?.focus ?? _focus(rec.date);
    final xp = rewardXp(QuestKind.normal, streak: _player.streak) ~/ 2;
    final ai = parseAiQuest(
      raw,
      kind: QuestKind.fatigued,
      focus: focus,
      baseXp: xp,
      minExercises: 2,
      minSets: 4,
    );
    final lib = await _lib();
    if (ai != null &&
        ai.estimatedMinutes >= range.$1 &&
        ai.estimatedMinutes <= range.$2) {
      return QuestPlan(
        kind: ai.kind,
        focus: ai.focus,
        sets: ai.sets,
        estimatedMinutes: ai.estimatedMinutes,
        xp: xp,
      );
    }
    // Built-in: the emergency circuit, repeated until it lasts the minimum.
    final short = _build(QuestKind.emergency, lib, rec.date);
    final round = short.sets.take(3).toList();
    var plan = QuestPlan(
      kind: QuestKind.fatigued,
      focus: short.focus,
      sets: round,
      estimatedMinutes: 0,
      xp: xp,
    );
    // Grow round by round to at least the minimum, never past the maximum.
    var rounds = 1;
    int minutesFor(int r) => estimateMinutes(
      QuestPlan(
        kind: plan.kind,
        focus: plan.focus,
        sets: [for (var i = 0; i < r; i++) ...round],
        estimatedMinutes: 0,
      ),
    );
    while (rounds < 12 &&
        minutesFor(rounds) < range.$1 &&
        minutesFor(rounds + 1) <= range.$2) {
      rounds++;
    }
    final sets = [for (var i = 0; i < rounds; i++) ...round];
    return QuestPlan(
      kind: plan.kind,
      focus: plan.focus,
      sets: sets,
      estimatedMinutes: minutesFor(rounds),
      xp: xp,
    );
  }

  // ------------------------------------------------- body, diet and water

  /// Records this week's waist and weight (replaces a check from today).
  /// [bellyVisible] answers "Is belly fat still visible?"; null: skipped.
  Future<void> addBodyCheck(
    double waistCm,
    double weightKg, {
    bool? bellyVisible,
  }) => _serial(() => _addBodyCheck(waistCm, weightKg, bellyVisible));

  static void _checkWeight(double weightKg) {
    if (!weightKg.isFinite ||
        weightKg < minWeightKg ||
        weightKg > maxWeightKg) {
      throw ArgumentError.value(weightKg, 'weightKg', 'must be 30-300 kg');
    }
  }

  Future<void> _addBodyCheck(
    double waistCm,
    double weightKg,
    bool? bellyVisible,
  ) async {
    if (!waistCm.isFinite || waistCm < minWaistCm || waistCm > maxWaistCm) {
      throw ArgumentError.value(waistCm, 'waistCm', 'must be 40-200 cm');
    }
    _checkWeight(weightKg);
    await _sync();
    final check = BodyCheck(
      date: _today.date,
      waistCm: waistCm,
      weightKg: weightKg,
      bellyVisible: bellyVisible,
    );
    final checks = [
      for (final b in _player.bodyChecks)
        if (b.date != check.date) b,
      check,
    ]..sort((a, b) => a.date.compareTo(b.date));
    // Weekly: only when the check before this one is a week old. A suggestion
    // answered today is not made again; an open one is out of date.
    final others = checks.where((b) => b.date != check.date).toList();
    final old = _player.targetSuggestion;
    final answered = old != null && old.answered && old.date == check.date;
    // Nor is a target accepted in the chat moved again the same day.
    final settled =
        answered && (!old.fromChat || _player.acceptedKcal == old.kcal);
    final reached = bellyVisible == false;
    final ask =
        !reached &&
        !settled &&
        others.isNotEmpty &&
        bodyCheckDue(others, check.date);
    // A "no" corrected the same day, or a later "yes", takes its offer back.
    final fromNo = _fromNo(old);
    final corrected =
        fromNo &&
        !old!.answered &&
        (old.date == check.date || bellyVisible == true);
    var p = _player.copyWith(
      bodyChecks: checks,
      targetSuggestion: ask || corrected ? null : old,
    );
    if (reached && (!answered || old.fromChat)) {
      p = p.copyWith(
        targetSuggestion: maintenanceSuggestion(
          p,
          check.date,
          SystemCopy.maintenanceReason,
        ),
      );
    } else if (!reached && answered && fromNo) {
      p = _offerWayBack(p, old);
    }
    await _commit(_player, p, _stamped(_today, p));
    _emit();
    if (ask) unawaited(_suggestTarget(check));
  }

  /// Whether [s] was the maintenance offer after a "no".
  bool _fromNo(TargetSuggestion? s) =>
      s != null &&
      !s.fromChat &&
      _player.bodyChecks.any(
        (b) => b.date == s.date && b.bellyVisible == false,
      );

  /// When [old] was accepted and is still in force, offers what was before.
  PlayerState _offerWayBack(PlayerState p, TargetSuggestion old) {
    if (p.acceptedKcal != old.kcal) return p;
    final back = wayBack(p, _today.date, old, SystemCopy.wayBackReason);
    return back == null ? p : p.copyWith(targetSuggestion: back);
  }

  /// Removes the check of [date]. Targets stored on past days stay.
  Future<void> removeBodyCheck(LocalDate date) => _serial(() async {
    await _sync();
    final left = [
      for (final b in _player.bodyChecks)
        if (b.date != date) b,
    ];
    if (left.length == _player.bodyChecks.length) {
      _emit(); // the day may have changed
      return;
    }
    final s = _player.targetSuggestion;
    var p = _player.copyWith(
      bodyChecks: left,
      targetSuggestion:
          s != null && !s.answered && !s.fromChat && s.date == date ? null : s,
    );
    if (s != null && s.answered && s.date == date && _fromNo(s)) {
      p = _offerWayBack(p, s);
    }
    await _commit(_player, p, _stamped(_today, p));
    _emit();
  });

  /// Saves today's weight, replacing one from today.
  Future<void> addWeighIn(double weightKg) => _serial(() async {
    _checkWeight(weightKg);
    await _sync();
    await _saveWeighIns(_weighInsWith(_today.date, weightKg, _now()));
  });

  Future<void> removeWeighIn(LocalDate date) => _serial(() async {
    await _sync();
    await _saveWeighIns(_weighInsWith(date, null));
  });

  /// The weigh-ins with that of [date] replaced; null removes it.
  List<WeighIn> _weighInsWith(
    LocalDate date,
    double? weightKg, [
    DateTime? at,
  ]) => [
    for (final w in _player.weighIns)
      if (w.date != date) w,
    if (weightKg != null) WeighIn(date: date, weightKg: weightKg, at: at),
  ]..sort((a, b) => a.date.compareTo(b.date));

  Future<void> _saveWeighIns(List<WeighIn> list) async {
    final p = _player.copyWith(weighIns: list);
    if (p != _player) {
      await _repo.savePlayer(p);
      _player = p;
    }
    _emit(); // even unchanged: the day may have
  }

  /// Asks for a new calorie target after [check]. Never throws.
  Future<void> _suggestTarget(BodyCheck check) async {
    try {
      final brain = ref.read(systemBrainProvider);
      if (!brain.enabled) return;
      final repo = _repo;
      await _warmHealth();
      final ctx = await _serial(() => _context(_today.quest));
      final r = await brain.suggestTarget(ctx, lookup: _lookup);
      if (r == null || !ref.mounted || !identical(_repo, repo)) return;
      await _serial(() async {
        // Corrected meanwhile: that check asks for itself.
        if (!_player.bodyChecks.contains(check)) return;
        // Changed in the chat meanwhile: one step a day is enough.
        if (_player.targetAcceptedOn == check.date) return;
        final s = boundSuggestion(
          proposed: r.kcal,
          reason: r.reason,
          player: _player,
          today: check.date,
        );
        if (s == null) return;
        final p = _player.copyWith(targetSuggestion: s);
        await _repo.savePlayer(p);
        _player = p;
        _emit();
      });
    } catch (e) {
      debugPrint('Target suggestion failed: $e');
    }
  }

  /// Stores today's diet answers. The first "yes" of the day pays out once.
  Future<void> setDiet(DietCheck diet) => _serial(() => _setDiet(diet));

  Future<void> _setDiet(DietCheck diet) async {
    await _sync();
    var rec = _today.copyWith(diet: diet);
    if (diet.yesCount >= 1 && !_today.dietRewarded) {
      rec = rec.copyWith(dietRewarded: true);
      final p = _player.copyWith(totalXp: _player.totalXp + wellnessXp);
      await _commit(_player, p, rec);
    } else {
      await _saveToday(rec);
    }
    _emit();
  }

  /// Logs one [container] of water. Reaching the day's target pays out once.
  Future<void> addWater(WaterContainer container) =>
      _serial(() => _addWater(container));

  Future<void> _addWater(WaterContainer container) async {
    await _sync();
    final now = _now();
    final (rec, p) = _withWater(_today, _player, [
      WaterEntry(container: container.name, ml: container.ml, at: now),
    ]);
    identical(p, _player)
        ? await _saveToday(rec)
        : await _commit(_player, p, rec);
    await _rescheduleWater();
    _emit();
  }

  /// [rec] with [drinks] added, and the reward for reaching its target once.
  /// Judged against the target at log time; a later quest clear raising the
  /// target (+0.5 L) neither revokes nor re-grants it (intended).
  (DayRecord, PlayerState) _withWater(
    DayRecord rec,
    PlayerState p,
    List<WaterEntry> drinks,
  ) {
    final next = rec.copyWith(water: [...rec.water, ...drinks]);
    return next.waterRewarded || waterTotalMl(next.water) < _waterTarget(next)
        ? (next, p)
        : (
            next.copyWith(waterRewarded: true),
            p.copyWith(totalXp: p.totalXp + wellnessXp),
          );
  }

  /// Removes one drink of today (a reward already paid stays). One that is
  /// gone, or of a day now over, is left alone.
  Future<void> removeWater(WaterEntry entry) => _serial(() async {
    await _sync();
    final i = _today.water.indexOf(entry);
    if (i < 0) {
      _emit(); // the day may have changed
      return;
    }
    await _saveToday(_today.copyWith(water: [..._today.water]..removeAt(i)));
    _emit();
    await _rescheduleWater();
  });

  // ---------------------------------------------------------------- fuel

  /// How many past days keep retrying meals that are not counted yet.

  final Set<String> _estimating = {};
  int _mealSeq = 0;

  String _newMealId() => '${_now().microsecondsSinceEpoch}-${_mealSeq++}';

  /// Height, age and sex for the calorie target.
  Future<void> setProfile(BodyProfile profile) => _serial(() async {
    if (!profile.valid) throw ArgumentError.value(profile, 'profile');
    await _sync();
    final p = _player.copyWith(profile: profile);
    await _commit(_player, p, _stamped(_today, p));
    _emit();
  });

  /// The Player's answer to the System's target suggestion. Accepting applies
  /// from today; a suggestion is answered once.
  Future<void> answerTarget(bool accept) => _serial(() async {
    await _sync();
    final s = _player.targetSuggestion;
    if (s == null || s.answered) return;
    await _saveAnswer(s, accept, _today);
  });

  Future<void> _saveAnswer(
    TargetSuggestion s,
    bool accept,
    DayRecord day,
  ) async {
    final p = _player.copyWith(
      acceptedKcal: accept ? s.kcal : null,
      targetAcceptedOn: accept ? _today.date : null,
      targetSuggestion: s.asAnswered(),
    );
    await _commit(_player, p, _stamped(day, p));
    _emit();
  }

  static String _mealText(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > maxMealTextLength) {
      throw ArgumentError.value(raw, 'text', 'must be 1-$maxMealTextLength');
    }
    return t;
  }

  /// Saves the meal at once; the AI's estimate follows in the background.
  Future<void> addMeal(String text) async {
    final t = _mealText(text);
    final (date, id) = await _serial(() async {
      await _sync();
      final meal = Meal(id: _newMealId(), text: t, at: _now());
      await _saveMeals([..._today.meals, meal]);
      return (_today.date, meal.id);
    });
    unawaited(_estimateMeal(date, id));
  }

  /// Rewords one of today's meals. It gets a new id, so an estimate still in
  /// flight for the old words is dropped.
  Future<void> editMeal(String id, String text) async {
    final t = _mealText(text);
    final edited = await _serial(() async {
      await _sync();
      final old = _today.meals.where((m) => m.id == id).firstOrNull;
      if (old == null || old.text == t) return null;
      final meal = Meal(id: _newMealId(), text: t, at: old.at);
      await _saveMeals([for (final m in _today.meals) m.id == id ? meal : m]);
      return (_today.date, meal.id);
    });
    if (edited != null) unawaited(_estimateMeal(edited.$1, edited.$2));
  }

  Future<void> deleteMeal(String id) => _serial(() async {
    await _sync();
    await _saveMeals([
      for (final m in _today.meals)
        if (m.id != id) m,
    ]);
  });

  /// Stores today's meals. Advice given for the old list no longer holds.
  Future<void> _saveMeals(List<Meal> meals) async {
    await _saveToday(
      _withdrawExtra(
        _today.copyWith(meals: meals, fuelAdvice: null, fuelSwaps: const []),
      ),
    );
    _emit();
  }

  int _overTarget(DayRecord day) => kcalOver(day.meals, targetOn(_player, day));

  /// Takes back an offer nobody touched once the day is no longer over.
  DayRecord _withdrawExtra(DayRecord day) =>
      day.extraQuest != null &&
          !day.extraDeclined &&
          !day.extraQuest!.sets.any((s) => s.done) &&
          _overTarget(day) < extraFromKcal
      ? day.copyWith(extraQuest: null)
      : day;

  bool _extraAllowed(DayRecord day) =>
      day.date == _today.date &&
      extraOfferable(day, now: _now(), inPenalty: _inPenalty);

  /// Offers extra work when the counted meals are far enough over.
  DayRecord _offerExtra(DayRecord day, Object? raw) {
    if (!_extraAllowed(day) || _overTarget(day) < extraFromKcal) return day;
    // Tired or sore today: only a walk.
    final gentle = day.appeal != null;
    return day.copyWith(
      extraQuest: (gentle ? null : parseExtraQuest(raw)) ?? extraWalk(),
    );
  }

  /// Ticks or unticks one exercise of the extra quest. All ticked pays the
  /// same as the movement quest, once; after that it is locked.
  Future<void> setExtraDone(String exerciseId, bool done) => _serial(() async {
    await _sync();
    final q = _today.extraQuest;
    if (q == null || _today.extraRewarded) return;
    final next = q.copyWith(
      sets: [
        for (final s in q.sets)
          s.exerciseId != exerciseId
              ? s
              : s.copyWith(
                  loggedReps: done ? s.targetReps : null,
                  loggedSeconds: done ? s.targetSeconds : null,
                ),
      ],
    );
    final rec = _today.copyWith(extraQuest: next);
    if (next.sets.every((s) => s.done)) {
      await _commit(
        _player,
        _player.copyWith(totalXp: _player.totalXp + movementXp),
        rec.copyWith(extraRewarded: true),
      );
    } else {
      await _saveToday(rec);
    }
    _emit();
  });

  /// "Not today". No penalty, and no second offer today.
  Future<void> declineExtra() => _serial(() async {
    await _sync();
    if (_today.extraQuest == null || _today.extraRewarded) return;
    await _saveToday(_today.copyWith(extraDeclined: true));
    _emit();
  });

  /// Estimates meals still not counted, oldest first, one at a time. Stops at
  /// the first failure: the next app open tries again. Never throws.
  Future<void> retryMeals() async {
    try {
      await future;
      final pending = [
        for (var i = mealRetryDays; i >= 0; i--)
          for (final m
              in _record(_today.date.addDays(-i))?.meals ?? const <Meal>[])
            if (!m.counted) (_today.date.addDays(-i), m.id),
      ];
      for (final (date, id) in pending) {
        if (!await _estimateMeal(date, id)) return;
      }
    } catch (e) {
      debugPrint('Meal retry failed: $e');
    }
  }

  /// Saves today or a loaded past day.
  Future<void> _saveDay(DayRecord rec) async {
    if (rec.date == _today.date) return _saveToday(rec);
    await _repo.saveDay(rec);
    _days[rec.date] = rec;
  }

  DayRecord? _record(LocalDate d) => d == _today.date ? _today : _days[d];

  Future<Map<String, dynamic>> _fuelContext(
    DayRecord day, [
    Meal? meal,
    DateTime? at,
  ]) async => {
    ...await _context(_today.quest),
    ...fuelContext(
      player: _player,
      days: _days,
      day: day,
      now: at ?? meal?.at ?? _now(),
      meal: meal,
      extraAllowed: _extraAllowed(day),
    ),
    if (_health != null && _healthDate == day.date)
      'activityToday': _health!.toJson(),
  };

  /// Estimates one stored meal. False when the AI gave no answer. Never
  /// throws: the meal simply stays "not counted yet".
  Future<bool> _estimateMeal(LocalDate date, String id) async {
    final brain = ref.read(systemBrainProvider);
    if (!brain.enabled) return false;
    if (!_estimating.add(id)) return true; // already being asked
    try {
      _emit();
      await _warmHealth();
      final sent = await _serial(() async {
        final day = _record(date);
        final meal = day?.meals.where((m) => m.id == id).firstOrNull;
        if (day == null || meal == null || meal.counted) return null;
        return (day.meals, await _fuelContext(day, meal));
      });
      if (sent == null) return true;
      final r = await brain.fuel(sent.$2, lookup: _lookup);
      if (r == null) return false;
      final estimate = r.estimate;
      if (estimate == null) return true; // not food, as far as it can tell
      if (!ref.mounted) return false;
      await _serial(() async {
        final day = _record(date);
        // Deleted or reworded meanwhile: drop the late answer.
        if (day == null || !day.meals.any((m) => m.id == id)) return;
        // Advice only holds if no other meal changed while asking.
        final fresh = identical(day.meals, sent.$1);
        final counted = day.copyWith(
          meals: [
            for (final m in day.meals)
              m.id == id
                  ? Meal(id: m.id, text: m.text, at: m.at, estimate: estimate)
                  : m,
          ],
          fuelAdvice: fresh ? r.advice : null,
          fuelSwaps: fresh ? r.swaps : const [],
        );
        final next = _offerExtra(counted, r.extra);
        await _saveDay(next);
      });
      return true;
    } catch (e) {
      debugPrint('Meal estimate failed: $e');
      return false;
    } finally {
      _estimating.remove(id);
      if (ref.mounted) _emit();
    }
  }

  // ---------------------------------------------------------------- chat

  String? _answering;
  bool _chatRunning = false, _chatAgain = false;

  /// Changes with every rebuild, so an older answer loop stops.
  int _chatRun = 0;

  /// Saves the Player's message at once; the answer follows in the background.
  Future<void> sendChat(String text, {ChatPage? page, String? about}) async {
    final t = text.trim();
    if (t.isEmpty || t.length > maxChatText) {
      throw ArgumentError.value(text, 'text', 'must be 1-$maxChatText');
    }
    await _serial(() async {
      await _sync();
      await _addChat(
        _today,
        ChatMessage(
          id: _newMealId(),
          fromPlayer: true,
          text: t,
          at: _now(),
          pending: true,
          page: page,
          about: about,
        ),
      );
    });
    unawaited(retryChat());
  }

  Future<void> _addChat(DayRecord day, ChatMessage m) async {
    await _saveToday(day.copyWith(chat: trimChat([...day.chat, m])));
    _emit();
  }

  /// Removes a message that was never answered, so the next can be.
  Future<void> deleteChat(String id) async {
    await _serial(() async {
      for (final day in _chatDays()) {
        if (!day.chat.any((m) => m.id == id && m.pending)) continue;
        await _saveDay(
          day.copyWith(
            chat: [
              for (final m in day.chat)
                if (m.id != id) m,
            ],
          ),
        );
        _emit();
        return;
      }
    });
    unawaited(retryChat());
  }

  /// Logs a meal eaten before again, with its known numbers. Needs no AI.
  Future<void> logAgain(Meal meal) => _logKnown(meal.text, meal.estimate!);

  /// "I ate this" on one of the System's suggestions.
  Future<void> logOption(MealOption o) => _logKnown(o.text, o.estimate);

  Future<void> _logKnown(String text, MealEstimate estimate) =>
      _serial(() async {
        await _sync();
        final at = _now();
        final r = applyActions(
          _today.meals,
          [ChatAction(kind: ChangeKind.log, text: text, estimate: estimate)],
          at: at,
          newId: _newMealId,
        );
        await _addChat(
          _withMeals(_today, r.meals, null),
          ChatMessage(
            id: _newMealId(),
            fromPlayer: false,
            text: '',
            at: at,
            changes: r.changes,
          ),
        );
      });

  /// [day] with other meals: old advice goes, and the extra quest offer
  /// follows the new total.
  DayRecord _withMeals(DayRecord day, List<Meal> meals, Object? extra) =>
      _offerExtra(
        _withdrawExtra(
          day.copyWith(meals: meals, fuelAdvice: null, fuelSwaps: const []),
        ),
        extra,
      );

  /// Takes back one meal change of today.
  Future<void> undoChat(String messageId, int change) => _serial(() async {
    await _sync();
    final msg = _today.chat.where((m) => m.id == messageId).firstOrNull;
    if (msg == null || !canUndo(msg.changes[change], _today.meals)) {
      throw StateError('Too late to undo');
    }
    final meals = undoChange(msg.changes[change], _today.meals);
    await _saveToday(
      _withdrawExtra(
        _today.copyWith(
          meals: meals,
          fuelAdvice: null,
          fuelSwaps: const [],
          chat: [
            for (final m in _today.chat)
              m.id != messageId
                  ? m
                  : m.copyWith(
                      changes: [
                        for (final (i, c) in m.changes.indexed)
                          i == change ? c.asUndone() : c,
                      ],
                    ),
          ],
        ),
      ),
    );
    _emit();
  });

  /// False once undone, or when the drink or weight has changed since.
  static bool canUndoEntry(ChatEntry e, GameView v) =>
      _canUndoEntry(e, v.today, v.player);

  static bool _canUndoEntry(ChatEntry e, DayRecord today, PlayerState p) {
    if (e.undone) return false;
    return e.drink != null
        ? today.water.contains(e.drink)
        : p.weighIns.contains(WeighIn(date: today.date, weightKg: e.weightKg!));
  }

  /// Takes back one drink or weight of today.
  Future<void> undoEntry(String messageId, int entry) => _serial(() async {
    await _sync();
    final msg = _today.chat.where((m) => m.id == messageId).firstOrNull;
    final e = msg?.entries[entry];
    if (e == null || !_canUndoEntry(e, _today, _player)) {
      throw StateError('Too late to undo');
    }
    final day = _today.copyWith(
      water: e.drink == null ? null : ([..._today.water]..remove(e.drink)),
      chat: _withEntryUndone(messageId, entry),
    );
    if (e.drink != null) {
      await _saveToday(day);
      _emit();
      await _rescheduleWater();
      return;
    }
    final p = _player.copyWith(
      weighIns: _weighInsWith(_today.date, e.replaced),
    );
    await _commit(_player, p, day);
    _emit();
  });

  List<ChatMessage> _withEntryUndone(String messageId, int entry) => [
    for (final m in _today.chat)
      m.id != messageId
          ? m
          : m.copyWith(
              entries: [
                for (final (i, e) in m.entries.indexed)
                  i == entry ? e.asUndone() : e,
              ],
            ),
  ];

  /// What the System may offer for [date] now, under the same limits as the
  /// app's own buttons.
  Set<OfferKind> _openOffers(LocalDate date) => date != _today.date
      ? const {}
      : {
          if (!_awaitingSystem && _rerollBlock() == null) OfferKind.newOrders,
          // Its fixed circuit would undo orders adapted to a wish.
          if (_tiredBlock() == null && !_adapted) OfferKind.shorter,
          if (_heavyBlock() == null) OfferKind.heavyTomorrow,
          if (chatTargetOpen(_player.targetAcceptedOn, date) &&
              currentTarget(_player, date) != null)
            OfferKind.target,
          OfferKind.openPage,
        };

  /// The last answer to "Is belly fat still visible?" was no.
  bool get _goalReached =>
      _player.bodyChecks
          .where((b) => b.bellyVisible != null)
          .lastOrNull
          ?.bellyVisible ==
      false;

  bool get _adapted => _today.chat.any(
    (m) => m.offers.any(
      (o) =>
          o.kind == OfferKind.newOrders &&
          o.state == OfferState.taken &&
          o.note.isNotEmpty,
    ),
  );

  /// Pages a card may open; the appeal only while it can be made.
  List<ChatPage> _openPages() => [
    for (final p in ChatPage.values)
      if (p.canOpen &&
          (p != ChatPage.appeal ||
              (_today.appeal == null &&
                  _today.outcome == null &&
                  !(_inPenalty && _today.startedAt != null))))
        p,
  ];

  /// How often [kind] can still be used in its own period; null: no count.
  static int? offersLeft(
    OfferKind kind,
    DayRecord today,
    Map<LocalDate, DayRecord> days,
    PlayerState player,
  ) => switch (kind) {
    OfferKind.newOrders => maxRerolls - today.rerolls,
    OfferKind.shorter =>
      maxReducedPerWeek - reducedPathsInLast7(days, today.date),
    OfferKind.heavyTomorrow =>
      maxHeavyPerWeek -
          heavyPlansInLast7(player.heavyPlans, today.date.addDays(1)),
    OfferKind.target || OfferKind.openPage => null,
  };

  final Set<String> _taking = {};

  /// An open card of today, or a [StateError].
  ChatOffer _openOffer(String messageId, int offer) {
    final o = _today.chat
        .where((m) => m.id == messageId)
        .firstOrNull
        ?.offers[offer];
    if (o == null || o.state != OfferState.open) {
      throw StateError('That offer is closed');
    }
    return o;
  }

  DayRecord _withOffer(String messageId, int offer, OfferState state) =>
      _today.copyWith(
        chat: [
          for (final m in _today.chat)
            m.id != messageId
                ? m
                : m.copyWith(
                    offers: [
                      for (final (i, o) in m.offers.indexed)
                        i == offer ? o.withState(state) : o,
                    ],
                  ),
        ],
      );

  /// The suggestion behind a target card, while it still waits.
  TargetSuggestion? _suggestionOf(ChatOffer o) {
    final s = _player.targetSuggestion;
    return s != null && s.fromChat && !s.answered && s.kcal == o.kcal
        ? s
        : null;
  }

  /// Does what a card offers, as the app's own button would. False when the
  /// System was silent and nothing changed. A second tap while the first is
  /// at work does nothing.
  Future<bool> takeOffer(String messageId, int offer) async {
    final key = '$messageId/$offer';
    if (!_taking.add(key)) return true;
    try {
      final o = await _serial(() async {
        await _sync();
        final o = _openOffer(messageId, offer);
        if (o.kind != OfferKind.target) return o;
        final s = _suggestionOf(o);
        if (s == null) throw StateError('That offer is closed');
        await _saveAnswer(
          s,
          true,
          _withOffer(messageId, offer, OfferState.taken),
        );
        return o;
      });
      switch (o.kind) {
        case OfferKind.target:
        case OfferKind.openPage: // the page is opened by the card
          return true;
        case OfferKind.newOrders:
          if (!await rerollQuest(note: o.note)) return false;
        case OfferKind.shorter:
          await useTired();
        case OfferKind.heavyTomorrow:
          await planHeavyDay();
      }
      await _serial(() async {
        if (!_today.chat.any((m) => m.id == messageId)) return;
        await _saveToday(_withOffer(messageId, offer, OfferState.taken));
        _emit();
      });
      return true;
    } finally {
      _taking.remove(key);
    }
  }

  /// "Not now" on a card.
  Future<void> dismissOffer(String messageId, int offer) => _serial(() async {
    await _sync();
    final o = _openOffer(messageId, offer);
    final day = _withOffer(messageId, offer, OfferState.dismissed);
    final s = o.kind == OfferKind.target ? _suggestionOf(o) : null;
    if (s != null) return _saveAnswer(s, false, day);
    await _saveToday(day);
    _emit();
  });

  /// Days whose messages may still be waiting, oldest first.
  Iterable<DayRecord> _chatDays() => [
    for (var i = mealRetryDays; i >= 0; i--) ?_record(_today.date.addDays(-i)),
  ];

  (LocalDate, ChatMessage)? _nextChat() {
    for (final day in _chatDays()) {
      for (final m in day.chat) {
        if (m.pending) return (day.date, m);
      }
    }
    return null;
  }

  /// Answers waiting messages, oldest first, one at a time. Stops at the
  /// first one without an answer: the next app open tries again.
  Future<void> retryChat() async {
    _chatAgain = true;
    if (_chatRunning) return;
    _chatRunning = true;
    final run = _chatRun;
    try {
      await future;
      if (!ref.read(systemBrainProvider).enabled) return;
      while (_chatAgain && run == _chatRun) {
        _chatAgain = false;
        while (run == _chatRun && _nextChat() != null) {
          if (!await _answerNext()) return;
        }
      }
    } catch (e) {
      debugPrint('Chat failed: $e');
    } finally {
      if (run == _chatRun) {
        _chatRunning = false;
        _answering = null;
        if (ref.mounted) _emit();
      }
    }
  }

  /// False when the AI gave no answer.
  Future<bool> _answerNext() async {
    final repo = _repo;
    // Shown as being answered from the start, not as "Not sent yet".
    _answering = _nextChat()?.$2.id;
    _emit();
    await _warmHealth();
    final containers = await ref.read(waterContainersProvider.future);
    final sent = await _serial(() async {
      final next = _nextChat();
      if (next == null) return null;
      _answering = next.$2.id;
      _emit();
      return (
        next.$1,
        next.$2,
        await _chatContext(next.$1, next.$2, containers),
      );
    });
    if (sent == null) return true;
    final (date, msg, ctx) = sent;
    final r = await ref.read(systemBrainProvider).chat(ctx, lookup: _lookup);
    if (r == null || !ref.mounted || !identical(_repo, repo)) return false;
    await _serial(() async {
      // The day may have ended while the app stayed open.
      await _sync();
      final day = _record(date);
      // Deleted or answered meanwhile: drop the late answer.
      if (day == null || !day.chat.any((m) => m.id == msg.id && m.pending)) {
        return;
      }
      final done = applyActions(
        day.meals,
        r.actions,
        at: msg.at,
        newId: _newMealId,
      );
      final drinks = [
        for (final d in r.drinks)
          WaterEntry(
            container: d.container.isEmpty ? SystemCopy.chatDrink : d.container,
            ml: d.ml,
            at: msg.at,
          ),
      ];
      final kg = r.weightKg;
      // A body check outranks a weigh-in of the same day.
      final checked = _player.bodyChecks.any((b) => b.date == date);
      // One entered while the message waited is newer.
      final newer = _player.weighIns.any(
        (w) => w.date == date && (w.at?.isAfter(msg.at) ?? false),
      );
      final weigh = kg != null && !checked && !newer;
      final entries = [
        for (final d in drinks) ChatEntry.drink(d),
        if (weigh)
          ChatEntry.weight(
            kg,
            replaced: _player.weighIns
                .where((w) => w.date == date)
                .firstOrNull
                ?.weightKg,
          ),
      ];
      // The words must never claim a change that was not made.
      final text = r.dropped + done.dropped > 0
          ? done.changes.isEmpty && entries.isEmpty
                ? SystemCopy.chatNothingChanged
                : SystemCopy.chatPartly
          : kg != null && checked
          ? SystemCopy.chatWeightOnCheckDay
          : kg != null && newer
          ? SystemCopy.chatWeightNewer
          : r.text;
      final open = _openOffers(date);
      TargetSuggestion? suggestion;
      final offers = <ChatOffer>[];
      for (final o in r.offers) {
        if (!open.contains(o.kind)) continue;
        if (o.page != null && !_openPages().contains(o.page)) continue;
        if (o.kind != OfferKind.target) {
          offers.add(o);
          continue;
        }
        final s = boundSuggestion(
          proposed: o.kcal!,
          reason: o.note,
          player: _player,
          today: date,
          fromChat: true,
        );
        // At the goal there is nothing left to cut.
        if (s == null || (s.kcal < s.from && _goalReached)) continue;
        suggestion = s;
        offers.add(ChatOffer(kind: o.kind, note: o.note, kcal: s.kcal));
      }
      final closed =
          offers.length < r.offers.length ||
          (r.droppedOffers > 0 && offers.isEmpty);
      final reply = ChatMessage(
        id: _newMealId(),
        fromPlayer: false,
        text: [
          if (text.isNotEmpty) text,
          if (closed) SystemCopy.chatOfferClosed,
        ].join(' '),
        offers: offers,
        at: _now(),
        changes: done.changes,
        entries: entries,
        options: r.options,
        swaps: r.swaps,
      );
      final chat = [
        for (final m in day.chat)
          if (m.id == msg.id) ...[m.copyWith(pending: false), reply] else m,
      ];
      final next = done.changes.isEmpty
          ? day
          : _withMeals(day, done.meals, r.extra);
      var (rec, p) = _withWater(
        next.copyWith(chat: trimChat(chat)),
        _player,
        drinks,
      );
      if (weigh) {
        p = p.copyWith(weighIns: _weighInsWith(date, kg, msg.at));
      }
      if (suggestion != null) p = p.copyWith(targetSuggestion: suggestion);
      identical(p, _player)
          ? await _saveDay(rec)
          : await _commit(_player, p, rec);
      _answering = null;
      _emit();
      if (drinks.isNotEmpty && date == _today.date) await _rescheduleWater();
    });
    return true;
  }

  Future<Map<String, dynamic>> _chatContext(
    LocalDate date,
    ChatMessage msg,
    List<WaterContainer> containers,
  ) async {
    final day = _record(date)!;
    final before = day.chat.takeWhile((m) => m.id != msg.id).toList();
    final skip = before.length - chatContextMessages;
    return {
      ...await _fuelContext(day, null, msg.at),
      'todaysMeals': [
        for (final m in day.meals)
          {'id': m.id, 'text': m.text, 'kcal': ?m.estimate?.kcal},
      ],
      'page': ?msg.page?.name,
      'about': ?msg.about,
      'todaysWater': [
        for (final w in day.water)
          {
            'container': w.container,
            'ml': w.ml,
            'at': w.at.toIso8601String().substring(11, 16),
          },
      ],
      'todaysWeightKg': ?_player.weighIns
          .where((w) => w.date == date)
          .firstOrNull
          ?.weightKg,
      'containers': [for (final c in containers) c.toJson()],
      'possible': [
        for (final k in _openOffers(date))
          {
            'kind': k.name,
            'left': ?offersLeft(k, _today, _days, _player),
            if (k == OfferKind.openPage)
              'pages': [for (final p in _openPages()) p.name],
          },
      ],
      'chat': {
        'message': msg.text,
        'history': [
          for (final m in before.skip(skip < 0 ? 0 : skip))
            {
              'from': m.fromPlayer ? 'player' : 'system',
              if (m.text.isNotEmpty) 'text': m.text,
              if (m.changes.isNotEmpty)
                'changes': [
                  for (final c in m.changes)
                    '${c.kind.name}: ${(c.after ?? c.before)!.text}'
                        '${c.undone ? ' (undone)' : ''}',
                ],
              if (m.entries.isNotEmpty)
                'logged': [
                  for (final e in m.entries)
                    '${switch (e.drink) {
                          final d? => 'drink: ${d.container}, ${d.ml} ml',
                          null => 'weight: ${e.weightKg} kg',
                        }}'
                        '${e.undone ? ' (undone)' : ''}',
                ],
              if (m.offers.isNotEmpty)
                'offered': [
                  for (final o in m.offers) '${o.kind.name}: ${o.state.name}',
                ],
              if (m.options.isNotEmpty)
                'suggested': [for (final o in m.options) o.text],
            },
        ],
      },
    };
  }

  int _waterTarget(DayRecord rec) => waterTargetMl(
    weightKg: latestWeightKg(_player.bodyChecks),
    questCleared: isClearedOutcome(rec.outcome),
  );

  Future<void> restCheckIn() => _serial(() => _restCheckIn());

  Future<void> _restCheckIn() async {
    await _sync();
    final now = _now();
    final inWindow = (now.hour == 23 && now.minute >= 30) || now.hour < 1;
    if (!inWindow) throw StateError('Rest check-in opens at 23:30');
    if (_today.restCheckIn) throw StateError('Rest check-in already done');
    final p = _player.copyWith(
      totalXp:
          _player.totalXp +
          rewardXp(QuestKind.awakening, streak: _player.streak),
    );
    await _commit(_player, p, _today.copyWith(restCheckIn: true));
    _emit();
  }

  /// Removes and returns the queued events (the UI shows them once).
  List<String> consumeEvents() {
    final out = [..._events];
    _events.clear();
    if (state.hasValue) _emit();
    return out;
  }

  // --------------------------------------------------------------- helpers

  Map<String, LadderPosition> _advanceLadders(
    Map<String, LadderPosition> current,
    QuestPlan plan,
    ExerciseLibrary lib,
  ) {
    final out = {...current};
    for (final ladder in lib.ladders) {
      final defaultStep = ladder.id == 'push' ? 2 : 0;
      final pos =
          current[ladder.id] ??
          LadderPosition(
            step: defaultStep,
            reps: ladder.timedAt(defaultStep) ? secondsFloor : repFloor,
            hitStreak: 0,
          );
      final id = ladder.steps[pos.step];
      final logged = [
        for (final s in plan.sets)
          if (s.exerciseId == id && s.done) (s.loggedReps ?? s.loggedSeconds)!,
      ];
      if (logged.isEmpty) continue;
      out[ladder.id] = advance(
        pos,
        ladder,
        finalSetAmrap: logged.last,
        loggedPerSet: logged,
      );
    }
    return out;
  }

  /// Atomically saves the player and the day, crediting
  /// events for levels gained. Memory is updated only after the write.
  Future<void> _commit(
    PlayerState before,
    PlayerState after,
    DayRecord rec, {
    List<String> extraEvents = const [],
  }) async {
    final from = levelForXp(before.totalXp);
    final to = levelForXp(after.totalXp);
    var p = after;
    final events = <String>[];
    if (to > from) {
      for (var l = from + 1; l <= to; l++) {
        events.add('levelUp:$l');
      }
    }
    if (after.rank != before.rank) events.add('rankUp:${after.rank.name}');
    await _repo.saveDayAndPlayer(rec, p);
    _player = p;
    // A late chat answer belongs to an earlier day.
    if (rec.date == _today.date) _today = rec;
    _days[rec.date] = rec;
    _events
      ..addAll(events)
      ..addAll(extraEvents);
  }

  List<String> _recordEventStrings(
    Map<String, ExerciseRecord> before,
    Map<String, ExerciseRecord> after,
  ) => [
    for (final e in recordEvents(before, after))
      e.kind == RecordEventKind.newRecord
          ? 'record:${e.name}:${e.value}:${e.previous}'
          : 'firstClear:${e.name}:${e.value}',
  ];

  Future<void> _saveToday(DayRecord rec) async {
    await _repo.saveDay(rec);
    _today = rec;
    _days[rec.date] = rec;
  }

  /// Best-effort: a notification failure must never fail an action whose
  /// state has already been saved.
  Future<void> _reschedule() async {
    try {
      await ref
          .read(notificationServiceProvider)
          .reschedule(
            today: _today.date,
            clearedDates: {
              for (final d in _days.values)
                if ((_clearedOutcomes.contains(d.outcome) ||
                        d.outcome == DayOutcome.excused) &&
                    // An owed penalty keeps today's warnings armed.
                    !(d.date == _today.date && _inPenalty))
                  d.date,
            },
            todayWarnings: _today.directive?.warnings ?? const {},
            heavyDay: _player.heavyDayFor,
            ordersReady: _today.quest != null,
            walkInProgress:
                _today.walk != null &&
                !_today.walk!.done &&
                _today.outcome == null,
            noWalkDates: _noWalkDates(),
            leftToday: _leftToday(),
          );
    } catch (e) {
      debugPrint('reschedule failed: $e');
    }
    await _rescheduleWater();
  }

  /// Dates (today and the planning horizon) with no 21:30 walk offer:
  /// assessment days, and today when penalty or the reduced cap rules it out.
  Set<LocalDate> _noWalkDates() {
    final out = <LocalDate>{};
    final due = _player.todayStatus == TodayStatus.returnOfHunter
        ? null
        : nextAssessmentDue(_player.assessments, _today.date);
    for (var i = 0; i < 7; i++) {
      final d = _today.date.addDays(i);
      if (due != null && due.compareTo(d) <= 0) out.add(d);
    }
    if (_today.quest?.kind == QuestKind.assessment ||
        _inPenalty ||
        !reducedAvailable(_days, _today.date)) {
      out.add(_today.date);
    }
    return out;
  }

  /// "What is left" for the evening reminder, or null when nothing started.
  String? _leftToday() {
    final q = _today.quest;
    if (q == null || _today.outcome != null) return null;
    final left = q.sets.where((s) => !s.done).length;
    if (left == 0 || left == q.sets.length) return null;
    return SystemCopy.eveningLeft(left, minutesLeft(q));
  }

  /// Best-effort: schedules today's behind-pace water reminders.
  Future<void> _rescheduleWater() async {
    try {
      var on = false;
      try {
        on = await ref.read(waterRemindersProvider.future);
      } catch (_) {}
      final at = on
          ? waterReminderTimes(
              today: _today.date,
              now: _now(),
              loggedMl: waterTotalMl(_today.water),
              targetMl: _waterTarget(_today),
            )
          : const <DateTime>[];
      await ref.read(notificationServiceProvider).scheduleWaterReminders(at);
    } catch (e) {
      debugPrint('water reminders failed: $e');
    }
  }

  GameView _view() => GameView(
    player: _player,
    today: _today,
    activeQuest: _active,
    pendingEvents: List.unmodifiable(_events),
    days: Map.unmodifiable(_days),
    awaitingSystem: _awaitingSystem,
    todayHealth: _healthDate == _today.date ? _health : null,
    estimatingMeals: Set.unmodifiable(_estimating),
    answeringChat: _answering,
  );

  void _emit() => state = AsyncData(_view());
}
