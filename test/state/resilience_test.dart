import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class ThrowingNotifier implements SystemNotifier {
  @override
  Future<void> requestPermission() async => throw Exception('perm');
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
  }) async => throw Exception('schedule');
}

void main() {
  final now = DateTime(2026, 11, 28, 10);
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );

  test('notification failure never fails refresh or finishQuest', () async {
    final repo = MemoryRepository()
      ..player = PlayerState.initial(now).copyWith(
        assessments: [
          AssessmentResult(
            date: gameDay(now),
            pushUps: 10,
            gobletSquats: 10,
            burpees3min: 10,
            sen: 0,
            rankAfter: Rank.e,
            passed: true,
          ),
        ],
      );
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        notificationServiceProvider.overrideWithValue(ThrowingNotifier()),
      ],
    );
    addTearDown(c.dispose);
    final ctl = c.read(gameControllerProvider.notifier);
    await c.read(gameControllerProvider.future);
    await ctl.refresh();
    await ctl.startQuest(QuestKind.normal);
    await ctl.logSet(0, reps: 5, seconds: 5);
    await ctl.finishQuest();
    expect(repo.days.values.single.outcome, DayOutcome.cleared);
  });

  test('after 70 days away the oldest unclosed day keeps its data', () async {
    final today = gameDay(now);
    final old = today.addDays(-70);
    final repo = MemoryRepository()
      ..player = PlayerState.initial(
        now.subtract(const Duration(days: 100)),
      ).copyWith(lastClosedDate: old.addDays(-1))
      ..days[old] = DayRecord(
        date: old,
        timeZone: 'IST',
        outcome: DayOutcome.cleared,
        meals: [
          Meal(
            id: 'm',
            text: 'thali',
            at: now.subtract(const Duration(days: 70)),
          ),
        ],
      );
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
      ],
    );
    addTearDown(c.dispose);
    await c.read(gameControllerProvider.future);
    expect(repo.days[old]!.outcome, DayOutcome.cleared);
    expect(repo.days[old]!.meals, hasLength(1));
    expect(repo.days[old.addDays(1)]!.outcome, DayOutcome.missed);
  });

  test('rebuild clears queued events', () async {
    final repo = MemoryRepository()
      ..player = PlayerState.initial(
        now,
      ).copyWith(totalXp: cumulativeXpForLevel(2) - 1);
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
      ],
    );
    addTearDown(c.dispose);
    await c.read(gameControllerProvider.future);
    final n = c.read(gameControllerProvider.notifier);
    await n.startQuest(QuestKind.assessment);
    await n.logSet(0, reps: 5);
    await n.finishQuest();
    expect(
      (await c.read(gameControllerProvider.future)).pendingEvents,
      contains('levelUp:2'),
    );
    // Rebuild (as on a user switch) must drop the queued events.
    c.invalidate(gameControllerProvider);
    expect(
      (await c.read(gameControllerProvider.future)).pendingEvents,
      isEmpty,
    );
  });
}
