import 'dart:async' show unawaited;

import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/ladder.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/rollover.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/domain/trials.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/state/settings.dart';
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
  });

  final PlayerState player;
  final DayRecord today;
  final QuestPlan? activeQuest;

  /// 'levelUp:12', 'rankUp:c', 'rankTrialAvailable:d', 'penalty', 'return',
  /// 'jobChange', 'verdict'.
  final List<String> pendingEvents;

  /// Loaded day records (about the last 60 days), keyed by game day.
  final Map<LocalDate, DayRecord> days;

  /// Today's quest is still being prepared by the AI System.
  final bool awaitingSystem;

  /// Today's Apple Health summary (null: not connected or no data).
  final HealthDay? todayHealth;
}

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
    await _load();
    _consultLater();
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
      try {
        await refreshHealth();
      } catch (e) {
        debugPrint('Health refresh failed: $e');
      }
      _consultLater();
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
    final h = await ref.read(healthSourceProvider).day(date);
    await _serial(() => _applyHealth(date, h));
  }

  Future<void> _applyHealth(LocalDate date, HealthDay? h) async {
    await _sync();
    if (_today.date != date) return;
    _health = h;
    _healthDate = date;
    await _payMovement();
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
    final p = _player.copyWith(
      totalXp: _player.totalXp + movementXp,
      stats: _player.stats.add(StatType.agi, 1),
    );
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
    final days = await repo.loadDays(from: today.addDays(-60));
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
        final all = await repo.loadDays(from: gameDay(p.createdAt));
        // Only finished work counts; an in-progress quest is applied on finish.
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
        final next = p.copyWith(
          records: rebuildRecords(done, (s) => exerciseName(s, lib)),
          memory: SystemMemory(
            lastReview: p.memory.lastReview,
            verdicts: p.memory.verdicts,
          ),
          schemaVersion: PlayerState.currentSchemaVersion,
        );
        await repo.savePlayer(next);
        migrated = next;
      } catch (e) {
        // Stay on v1 and retry next launch rather than blocking the app.
        debugPrint('Records migration failed: $e');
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
    if (rec.quest == null) {
      final kind = p.todayStatus == TodayStatus.returnOfHunter
          ? QuestKind.returnOfHunter
          : QuestKind.normal;
      rec = rec.copyWith(quest: _build(kind, lib, today));
    }
    if (p.todayStatus == TodayStatus.penaltyZone &&
        !rec.penaltyCleared &&
        rec.penaltyQuest == null) {
      rec = rec.copyWith(penaltyQuest: _build(QuestKind.penalty, lib, today));
    }
    await _saveToday(rec);
    await _reschedule();
  }

  /// Reloads when the game day has moved on since the last load.
  Future<void> _sync() async {
    await future;
    if (gameDay(_now()) != _today.date) await _load();
  }

  // ------------------------------------------------------------ AI System

  DateTime? _lastConsult;
  static const _consultCooldown = Duration(minutes: 10);

  void _consultLater({bool force = false}) => unawaited(
    _serial(() => _consult(force: force)).catchError((Object e) {
      debugPrint('System consult failed: $e');
    }),
  );

  /// Manual "ask the System again" from the waiting card.
  Future<void> retrySystem() => _serial(() => _consult(force: true));

  /// True while today's main quest waits for the AI System (until 20:30;
  /// after that the stored rule-based quest takes over).
  bool get _awaitingSystem =>
      ref.read(systemBrainProvider).enabled &&
      _today.directive == null &&
      _today.startedAt == null &&
      _today.outcome == null &&
      _today.appeal?.outcome != AppealOutcome.reduced &&
      !pastAiCutoff(_now());

  /// Asks the AI System for today's orders (and the weekly rank review).
  /// Repeats on resume, at most every 10 minutes, until it answers or the
  /// 20:30 cutoff passes. The stored rule-based quest is the fallback.
  Future<void> _consult({bool force = false}) async {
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
    await _reviewRank(brain);
    if (_today.directive != null || pastAiCutoff(now)) return;

    final date = _today.date;
    final ctx = await _context(_today.quest);
    final orders = await brain.dailyOrders(ctx);
    if (orders == null || _today.date != date || _today.directive != null) {
      _emit();
      return;
    }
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
          rec.outcome == null &&
          rec.appeal?.outcome != AppealOutcome.reduced) {
        final q = parseAiQuest(
          orders.quest,
          kind: base.kind,
          focus: base.focus,
          baseXp: rewardXp(base.kind, streak: _player.streak),
        );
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
    if (!rec.awakeningDone && !pastAiCutoff(_now())) {
      final a = parseAiQuest(
        orders.awakening,
        kind: QuestKind.awakening,
        focus: Focus.recovery,
        baseXp: rewardXp(QuestKind.awakening, streak: _player.streak),
      );
      if (a != null && a.estimatedMinutes <= maxAwakeningMinutes) {
        rec = rec.copyWith(awakeningQuest: a);
      }
    }
    await _saveToday(rec);
    // A target already passed today pays at once.
    if (_healthDate == _today.date) await _payMovement();
    await _reschedule();
    _emit();
  }

  /// Weekly: the AI judges the rank against its own stored rulebook.
  Future<void> _reviewRank(SystemBrain brain) async {
    final today = _today.date;
    if (!_player.memory.reviewDue(today)) return;
    final mem = _player.memory;
    final review = await brain.rankReview({
      ...await _context(null),
      'rulebook': mem.rulebook,
      'pastVerdicts': [for (final v in mem.verdicts) v.toJson()],
    });
    if (review == null || _today.date != today) return;
    final before = _player;
    final after = before.copyWith(
      rank: review.rank,
      memory: mem.record(
        RankVerdict(date: today, rank: review.rank, reason: review.reason),
        rulebook: mem.rulebook == null ? review.rulebook : null,
      ),
    );
    await _commit(
      before,
      after,
      _today,
      extraEvents: [if (review.rank == before.rank) 'rankHeld'],
    );
    _emit();
  }

  Future<Map<String, dynamic>> _context(QuestPlan? quest) async => {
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
    'awakeningDoneToday': _today.awakeningDone,
    ...await _healthContext(),
  };

  /// `{health: {today, last7}}` of summary numbers, or nothing when the
  /// source has no data (not connected, denied, Android).
  Future<Map<String, dynamic>> _healthContext() async {
    final source = ref.read(healthSourceProvider);
    final date = _today.date;
    try {
      final days = await Future.wait([
        for (var i = 0; i <= 7; i++) source.day(date.addDays(-i)),
      ]);
      final today = days[0];
      if (today == null) return const {};
      _health = today;
      _healthDate = date;
      final last7 = <Map<String, dynamic>>[
        for (var i = 7; i >= 1; i--)
          if (days[i] != null)
            {'date': date.addDays(-i).toKey(), ...days[i]!.toJson()},
      ];
      return {
        'health': {'today': today.toJson(), 'last7': last7},
      };
    } catch (e) {
      debugPrint('Health context failed: $e');
      return const {};
    }
  }

  /// Asks for a verdict on the quest just finished on [date].
  Future<void> _judge(LocalDate date, QuestPlan quest) async {
    await future;
    final v = await ref
        .read(systemBrainProvider)
        .verdict(await _context(quest));
    if (v == null || _today.date != date) return;
    final d = (_today.directive ?? const SystemDirective()).withVerdict(v);
    await _saveToday(_today.copyWith(directive: d));
    _events.add('verdict');
    _emit();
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
        return buildTrial(nextRankEligible(_player)!, lib);
      case QuestKind.jobChange:
        return buildJobChange(_player, focus, lib);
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

  static bool _isMonarch(QuestPlan q) =>
      q.kind == QuestKind.rankTrial &&
      q.sets.any((s) => s.exerciseId == 'pistol_squat');

  bool _retryOk() {
    final r = _player.trialRetryAfter;
    return r == null || _today.date.compareTo(r) >= 0;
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
      case QuestKind.rankTrial:
        if (nextRankEligible(_player) == null) {
          throw StateError('No rank trial available');
        }
        if (!_retryOk()) throw StateError('Rank trial on cooldown');
      case QuestKind.jobChange:
        if (!jobChangeUnlocked(_player)) {
          throw StateError('Job change locked');
        }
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
      final keep =
          existing != null &&
          !_isMonarch(existing) &&
          (existing.kind == kind || reduced);
      if (!keep) rec = rec.copyWith(quest: _build(kind, lib, rec.date));
    }
    await _saveToday(rec);
    _emit();
  }

  Future<void> startMonarchTrial() => _serial(() => _startMonarchTrial());

  Future<void> _startMonarchTrial() async {
    await _sync();
    _checkStartable();
    if (_inPenalty) {
      throw StateError('Penalty Zone: clear the penalty quest first');
    }
    if (!monarchTrialUnlocked(_player, _today.date) ||
        _player.titles.contains('Monarch')) {
      throw StateError('Monarch trial locked');
    }
    if (!_retryOk()) throw StateError('Trial on cooldown');
    final lib = await _lib();
    final existing = _today.quest;
    await _saveToday(
      _today.copyWith(
        startedAt: _today.startedAt ?? _now(),
        quest: existing != null && _isMonarch(existing)
            ? existing
            : buildMonarchTrial(lib),
      ),
    );
    _emit();
  }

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
      restTakenSeconds: prev == null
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
    _emit();
  }

  Future<void> finishQuest({double? walkRunKm}) =>
      _serial(() => _finishQuest(walkRunKm: walkRunKm));

  Future<void> _finishQuest({double? walkRunKm}) async {
    await future;
    final active = _active;
    if (active == null) {
      // Retrying a finish that already committed is a no-op.
      if (_today.outcome != null || _today.penaltyCleared) return;
      throw StateError('No active quest');
    }
    final isPenalty = _inPenalty;
    if (active.kind != QuestKind.rankTrial && !active.sets.any((s) => s.done)) {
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
        stats: _addStats(
          p.stats,
          active.stats ?? statGainsFor(QuestKind.penalty, active.focus),
        ),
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
    final rankBefore = nextRankEligible(p);
    final jobBefore = jobChangeUnlocked(p);

    final kind = quest.kind;
    final today = _today.date;

    int best(Set<String> ids, {bool seconds = false}) {
      var v = 0;
      for (final s in quest.sets) {
        if (!ids.contains(s.exerciseId)) continue;
        final x = (seconds ? s.loggedSeconds : s.loggedReps) ?? 0;
        if (x > v) v = x;
      }
      return v;
    }

    switch (kind) {
      case QuestKind.rankTrial:
        if (_isMonarch(quest)) {
          final passed = monarchTrialPassed(
            pushReps: best({'push_up'}),
            archerPerSide: best({'archer_push_up'}) ~/ 2,
            pistolPerLeg: best({'pistol_squat'}) ~/ 2,
            walkRunKm: walkRunKm ?? 0,
          );
          p = applyMonarchTrialResult(p, passed, today);
        } else {
          final target = nextRankEligible(p);
          if (target == null) throw StateError('No rank trial available');
          final passed = trialPassed(
            target,
            pushReps: best({'knee_push_up', 'push_up'}),
            squats: best({'bodyweight_squat'}),
            plankSeconds: best({'plank'}, seconds: true),
            archerPerSide: best({'archer_push_up'}) ~/ 2,
            elevatedPikeReps: best({'elevated_pike_push_up'}),
          );
          p = applyTrialResult(p, target, passed, today);
        }
      case QuestKind.jobChange:
        p = applyJobChangeClear(p);
      default:
        p = p.copyWith(
          totalXp: p.totalXp + (quest.xp ?? rewardXp(kind, streak: p.streak)),
        );
    }

    final newRecords = applyQuest(p.records, quest, today, nameOf);
    p = p.copyWith(
      stats: _addStats(p.stats, quest.stats ?? statGainsFor(kind, quest.focus)),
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
    final next = nextRankEligible(p);
    final pending = _inPenalty;
    await _commit(
      before,
      p,
      _today.copyWith(
        outcome: outcome,
        finishedAt: now,
        quest: quest,
        // Penalty still owed: free startedAt so the penalty can be started.
        startedAt: pending ? null : _today.startedAt,
      ),
      extraEvents: [
        ..._recordEventStrings(before.records, newRecords),
        if (next != null && rankBefore == null)
          'rankTrialAvailable:${next.name}',
        if (jobChangeUnlocked(p) && !jobBefore) 'jobChange',
      ],
    );
    await _reschedule();
    _emit();
    final judgedDate = _today.date;
    unawaited(
      _serial(() => _judge(judgedDate, quest)).catchError((Object e) {
        debugPrint('System verdict failed: $e');
      }),
    );
  }

  // --------------------------------------------------------------- appeals

  /// Speak to the System. Only before today's quest is started or closed,
  /// once per day. Returns the stored appeal, or null when the System is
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
    final ctx = await _serial(() async {
      await _sync();
      _checkAppealText(t);
      if (_today.appeal != null) throw StateError('Already spoke today');
      if (_today.startedAt != null || _today.outcome != null) {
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
    final reply = await ref.read(systemBrainProvider).appeal(ctx.context);
    if (reply == null) return null;
    return _serial(() async {
      await _sync();
      if (_today.date != ctx.date) throw StateError('Too late to appeal');
      if (_today.appeal != null) throw StateError('Already spoke today');
      if (_today.startedAt != null || _today.outcome != null) {
        throw StateError('Too late to appeal');
      }
      final date = _today.date;
      // The code-side guardrail: a third excuse in 7 days becomes reduced.
      // An excuse stays excused even while a penalty is owed: the penalty
      // carries over to the next day that is not excused.
      final outcome = enforceExcuseLimit(reply.outcome, _days, date);
      final now = _now();
      var rec = _today;
      if (outcome == AppealOutcome.excused) {
        rec = rec.copyWith(outcome: DayOutcome.excused, finishedAt: now);
      } else if (outcome == AppealOutcome.reduced) {
        rec = rec.copyWith(quest: await _reducedQuest(reply.quest, rec));
      }
      final appeal = Appeal(
        text: t,
        reply: reply.reply,
        outcome: outcome,
        at: now,
      );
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
    final reply = await ref.read(systemBrainProvider).appeal(prep.context);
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

  /// Minutes for a reduced quest.
  static const reducedMinutes = (10, 20);

  /// The AI's shorter quest when it parses (10-20 min, 2+ exercises, 4+
  /// sets), else the built-in emergency circuit. Counts as a full clear.
  Future<QuestPlan> _reducedQuest(Object? raw, DayRecord rec) async {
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
        ai.estimatedMinutes >= reducedMinutes.$1 &&
        ai.estimatedMinutes <= reducedMinutes.$2) {
      return QuestPlan(
        kind: ai.kind,
        focus: ai.focus,
        sets: ai.sets,
        estimatedMinutes: ai.estimatedMinutes,
        xp: xp,
        stats: ai.stats,
      );
    }
    // Built-in: the emergency circuit, repeated until it lasts 10+ minutes.
    final short = _build(QuestKind.emergency, lib, rec.date);
    final round = short.sets.take(3).toList();
    var plan = QuestPlan(
      kind: QuestKind.fatigued,
      focus: short.focus,
      sets: round,
      estimatedMinutes: 0,
      xp: xp,
    );
    // Grow round by round to at least 10 minutes, never past 20.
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
        minutesFor(rounds) < reducedMinutes.$1 &&
        minutesFor(rounds + 1) <= reducedMinutes.$2) {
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

  /// [done] is the awakening with its sets logged; they feed the records.
  Future<void> completeAwakening({QuestPlan? done}) =>
      _serial(() => _completeAwakening(done));

  Future<void> _completeAwakening(QuestPlan? done) async {
    await _sync();
    if (_today.awakeningDone) throw StateError('Awakening already done');
    final lib = await _lib();
    final records = done == null
        ? _player.records
        : applyQuest(
            _player.records,
            done,
            _today.date,
            (s) => exerciseName(s, lib),
          );
    final p = _player.copyWith(
      records: records,
      totalXp:
          _player.totalXp +
          rewardXp(QuestKind.awakening, streak: _player.streak),
      stats: _player.stats.add(StatType.sen, 1),
    );
    await _commit(
      _player,
      p,
      _today.copyWith(awakeningDone: true),
      extraEvents: _recordEventStrings(_player.records, records),
    );
    _emit();
  }

  // ------------------------------------------------- body, diet and water

  /// Records this week's waist and weight (replaces a check from today).
  Future<void> addBodyCheck(double waistCm, double weightKg) =>
      _serial(() => _addBodyCheck(waistCm, weightKg));

  Future<void> _addBodyCheck(double waistCm, double weightKg) async {
    if (!waistCm.isFinite || waistCm < minWaistCm || waistCm > maxWaistCm) {
      throw ArgumentError.value(waistCm, 'waistCm', 'must be 40-200 cm');
    }
    if (!weightKg.isFinite ||
        weightKg < minWeightKg ||
        weightKg > maxWeightKg) {
      throw ArgumentError.value(weightKg, 'weightKg', 'must be 30-300 kg');
    }
    await _sync();
    final check = BodyCheck(
      date: _today.date,
      waistCm: waistCm,
      weightKg: weightKg,
    );
    final checks = [
      for (final b in _player.bodyChecks)
        if (b.date != check.date) b,
      check,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final p = _player.copyWith(bodyChecks: checks);
    await _repo.savePlayer(p);
    _player = p;
    _emit();
  }

  /// Stores today's diet answers. The first "yes" of the day pays out once.
  Future<void> setDiet(DietCheck diet) => _serial(() => _setDiet(diet));

  Future<void> _setDiet(DietCheck diet) async {
    await _sync();
    var rec = _today.copyWith(diet: diet);
    if (diet.yesCount >= 1 && !_today.dietRewarded) {
      rec = rec.copyWith(dietRewarded: true);
      final p = _player.copyWith(
        totalXp: _player.totalXp + wellnessXp,
        stats: _player.stats.add(StatType.sen, 1),
      );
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
    var rec = _today.copyWith(
      water: [
        ..._today.water,
        WaterEntry(container: container.name, ml: container.ml, at: now),
      ],
    );
    // Reward is judged against the target at log time; a later quest clear
    // raising the target (+0.5 L) neither revokes nor re-grants it (intended).
    if (!rec.waterRewarded && waterTotalMl(rec.water) >= _waterTarget(rec)) {
      rec = rec.copyWith(waterRewarded: true);
      final p = _player.copyWith(
        totalXp: _player.totalXp + wellnessXp,
        stats: _player.stats.add(StatType.vit, 1),
      );
      await _commit(_player, p, rec);
    } else {
      await _saveToday(rec);
    }
    await _rescheduleWater();
    _emit();
  }

  /// Removes the last water entry of today (a reward already paid stays).
  Future<void> undoWater() => _serial(() => _undoWater());

  Future<void> _undoWater() async {
    await _sync();
    if (_today.water.isEmpty) return;
    await _saveToday(
      _today.copyWith(water: _today.water.sublist(0, _today.water.length - 1)),
    );
    await _rescheduleWater();
    _emit();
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
      stats: _player.stats.add(StatType.vit, 1),
    );
    await _commit(_player, p, _today.copyWith(restCheckIn: true));
    _emit();
  }

  Future<void> allocatePoint(StatType t) => _serial(() => _allocatePoint(t));

  Future<void> _allocatePoint(StatType t) async {
    await future;
    if (_player.unspentPoints <= 0) throw StateError('No unspent points');
    final p = _player.copyWith(
      stats: _player.stats.add(t, 1),
      unspentPoints: _player.unspentPoints - 1,
    );
    await _repo.savePlayer(p);
    _player = p;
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

  static Stats _addStats(Stats a, Stats b) => Stats(
    str: a.str + b.str,
    agi: a.agi + b.agi,
    vit: a.vit + b.vit,
    sen: a.sen + b.sen,
  );

  /// Atomically saves the player and the day, crediting stat points and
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
      p = p.copyWith(
        unspentPoints: p.unspentPoints + (to - from) * pointsPerLevel,
      );
      for (var l = from + 1; l <= to; l++) {
        events.add('levelUp:$l');
      }
    }
    if (after.rank != before.rank) events.add('rankUp:${after.rank.name}');
    await _repo.saveDayAndPlayer(rec, p);
    _player = p;
    _today = rec;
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
          );
    } catch (e) {
      debugPrint('reschedule failed: $e');
    }
    await _rescheduleWater();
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
  );

  void _emit() => state = AsyncData(_view());
}
