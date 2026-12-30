import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/health_range.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Brain extends NoopSystemBrain {
  int asks = 0;
  @override
  bool get enabled => true;
  @override
  Future<({int kcal, String reason})?> suggestTarget(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    asks++;
    return null;
  }
}

class _Health extends NoHealthSource {
  Map<LocalDate, double>? kg = const {};
  @override
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to) async =>
      kg ?? (throw StateError('health'));
}

void main() {
  const today = LocalDate(2026, 12, 28);
  const profile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);
  late ExerciseLibrary lib;
  setUpAll(
    () => lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    ),
  );

  late MemoryRepository repo;
  late FixedClock clock;
  late _Brain brain;
  late _Health health;
  late ProviderContainer c;
  Future<void> open({
    List<BodyCheck>? checks,
    TargetSuggestion? suggestion,
    int? accepted,
  }) async {
    clock = FixedClock(DateTime(2026, 12, 28, 13));
    brain = _Brain();
    health = _Health();
    repo = MemoryRepository()
      ..player = PlayerState.initial(DateTime(2026, 12, 1, 12)).copyWith(
        lastClosedDate: today.addDays(-1),
        profile: profile,
        bodyChecks:
            checks ??
            [BodyCheck(date: today.addDays(-7), waistCm: 92, weightKg: 71)],
        targetSuggestion: suggestion,
        acceptedKcal: accepted,
      );
    c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        systemBrainProvider.overrideWithValue(brain),
        healthSourceProvider.overrideWithValue(health),
      ],
    );
    addTearDown(c.dispose);
    await c.read(gameControllerProvider.future);
  }

  GameController ctl() => c.read(gameControllerProvider.notifier);
  GameView view() => c.read(gameControllerProvider).value!;
  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  group('weigh-ins', () {
    test('saved, replaced the same day, and the target stays', () async {
      await open();
      final before = view();
      final target = currentTarget(before.player, today);
      await ctl().addWeighIn(65);
      await ctl().addWeighIn(64.5);
      final p = view().player;
      expect(p.weighIns, const [WeighIn(date: today, weightKg: 64.5)]);
      expect(repo.player!.weighIns, p.weighIns);
      expect(currentTarget(p, today), target);
      expect(latestWeightKg(p.bodyChecks), 71);
      expect(view().today.targetKcal, before.today.targetKcal);
      expect(brain.asks, 0);
    });

    test('impossible weights are refused', () async {
      await open();
      for (final bad in [29.9, 300.1, double.nan]) {
        await expectLater(ctl().addWeighIn(bad), throwsArgumentError);
      }
      expect(view().player.weighIns, isEmpty);
    });

    test('removed; one that is gone is fine', () async {
      await open();
      await ctl().addWeighIn(65);
      await ctl().removeWeighIn(today);
      await ctl().removeWeighIn(today);
      expect(view().player.weighIns, isEmpty);
    });
  });

  test('removing the only check: no target, its suggestion closed', () async {
    const check = BodyCheck(date: today, waistCm: 92, weightKg: 71);
    await open(
      checks: [check],
      suggestion: const TargetSuggestion(
        from: 1800,
        kcal: 1700,
        reason: 'x',
        date: today,
      ),
    );
    final old = today.addDays(-3);
    repo.days[old] = DayRecord(date: old, timeZone: 'IST', targetKcal: 1850);
    await ctl().removeBodyCheck(today);
    expect(view().player.bodyChecks, isEmpty);
    expect(view().player.targetSuggestion, isNull);
    expect(currentTarget(view().player, today), isNull);
    expect(repo.days[old]!.targetKcal, 1850);
  });

  group('one drink', () {
    const glass = WaterContainer('Home glass', 300);
    test('takes one of two equal ones and keeps the reward', () async {
      await open();
      await ctl().addWater(const WaterContainer('Jug', 4000));
      await ctl().addWater(glass);
      await ctl().addWater(glass);
      final xp = view().player.totalXp;
      final drink = view().today.water.last;
      expect(view().today.water[1], drink);
      await ctl().removeWater(drink);
      expect([for (final w in view().today.water) w.ml], [4000, 300]);
      await ctl().removeWater(view().today.water.first);
      expect(view().player.totalXp, xp);
      expect(view().today.waterRewarded, isTrue);
    });

    test('yesterday\'s drink is never touched', () async {
      await open();
      await ctl().addWater(glass);
      final drink = view().today.water.single;
      clock.time = DateTime(2026, 12, 29, 1, 5);
      await ctl().removeWater(drink);
      expect(view().today.date, today.addDays(1));
      expect(repo.days[today]!.water, [drink]);
    });
  });

  group('is belly fat still visible', () {
    test('no: maintenance is offered, nothing moves until accepted', () async {
      await open(
        suggestion: TargetSuggestion(
          from: 1800,
          kcal: 1700,
          reason: 'old',
          date: today.addDays(-7),
        ),
      );
      await ctl().addBodyCheck(85, 70, bellyVisible: false);
      await settle();
      final p = view().player;
      final keep = maintenanceKcal(profile, 70);
      expect(p.bodyChecks.last.bellyVisible, isFalse);
      expect(p.targetSuggestion!.kcal, keep);
      expect(p.targetSuggestion!.answered, isFalse);
      expect(currentTarget(p, today), lessThan(keep - maxTargetStep));
      expect(brain.asks, 0);
      await ctl().answerTarget(true);
      expect(currentTarget(view().player, today), keep);
      await ctl().addBodyCheck(85, 70, bellyVisible: false);
      expect(view().player.targetSuggestion!.answered, isTrue);
    });

    test('already at maintenance: nothing to offer', () async {
      await open(accepted: 9000);
      await ctl().addBodyCheck(85, 70, bellyVisible: false);
      expect(view().player.targetSuggestion, isNull);
    });

    test('corrected from no to yes the same day: the offer goes', () async {
      await open(
        checks: [BodyCheck(date: today.addDays(-2), waistCm: 90, weightKg: 70)],
      );
      await ctl().addBodyCheck(85, 70, bellyVisible: false);
      expect(view().player.targetSuggestion, isNotNull);
      await ctl().addBodyCheck(85, 70, bellyVisible: true);
      expect(view().player.targetSuggestion, isNull);
    });

    test('yes or skipped: the System is asked as before', () async {
      for (final answer in [true, null]) {
        await open();
        await ctl().addBodyCheck(85, 70, bellyVisible: answer);
        await settle();
        expect(brain.asks, 1);
        expect(view().player.bodyChecks.last.bellyVisible, answer);
      }
    });
  });

  test(
    'past 01:00 a removal shows the new day even with nothing to take',
    () async {
      await open();
      await ctl().addWater(const WaterContainer('Home glass', 300));
      await settle();
      final drink = view().today.water.single;
      clock.time = DateTime(2026, 12, 29, 1, 5);
      await ctl().removeWater(drink);
      expect(view().today.date, today.addDays(1));
      clock.time = DateTime(2026, 12, 30, 1, 5);
      await settle();
      await ctl().removeWeighIn(today);
      expect(view().today.date, today.addDays(2));
      clock.time = DateTime(2026, 12, 31, 1, 5);
      await settle();
      await ctl().removeBodyCheck(today);
      expect(view().today.date, today.addDays(3));
    },
  );

  test('a later yes takes an open offer from a no back', () async {
    await open(
      checks: [BodyCheck(date: today.addDays(-2), waistCm: 90, weightKg: 70)],
    );
    await ctl().addBodyCheck(85, 70, bellyVisible: false);
    clock.time = DateTime(2026, 12, 31, 13);
    await ctl().addBodyCheck(85, 70);
    expect(view().player.targetSuggestion, isNotNull);
    await ctl().addBodyCheck(85, 70, bellyVisible: true);
    expect(view().player.targetSuggestion, isNull);
  });

  test(
    'an accepted no, corrected or removed: the way back is offered',
    () async {
      for (final remove in [true, false]) {
        await open();
        final before = currentTarget(view().player, today)!;
        await ctl().addBodyCheck(85, 71, bellyVisible: false);
        await ctl().answerTarget(true);
        final keep = currentTarget(view().player, today)!;
        expect(keep, greaterThan(before));
        await (remove
            ? ctl().removeBodyCheck(today)
            : ctl().addBodyCheck(85, 71, bellyVisible: true));
        final s = view().player.targetSuggestion!;
        expect((s.from, s.kcal, s.answered), (keep, before, false));
        expect(currentTarget(view().player, today), keep);
        await ctl().answerTarget(true);
        expect(currentTarget(view().player, today), before);
      }
    },
  );

  test('Health weights: new on resume, kept when a read fails', () async {
    await open();
    health.kg = {today: 70};
    final p = healthWeightsProvider(today);
    c.listen(p, (_, _) {});
    expect(await c.read(p.future), {today: 70});
    health.kg = {today: 69};
    await ctl().refresh();
    await settle();
    expect(c.read(p).value, {today: 69});
    health.kg = null;
    await ctl().refresh();
    await settle();
    expect(c.read(p).value, {today: 69});
  });
}
