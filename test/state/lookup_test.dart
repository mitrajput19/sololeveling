import 'dart:async';
import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Brain extends NoopSystemBrain {
  _Brain({this.wanted = const [], this.gate});
  final List<RecordLookup> wanted;
  final Completer<void>? gate;
  final orders = <Map<String, dynamic>>[];
  final fuels = <Map<String, dynamic>>[];
  List<Map<String, dynamic>>? found;

  @override
  bool get enabled => true;

  @override
  Future<DailyOrders?> dailyOrders(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    orders.add(context);
    if (wanted.isNotEmpty) found = await lookup!(wanted);
    await gate?.future;
    return const DailyOrders(directive: SystemDirective(brief: 'Go.'));
  }

  @override
  Future<FuelReply?> fuel(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    fuels.add(context);
    return null;
  }
}

class _Health extends NoHealthSource {
  final reads = <LocalDate>[];
  Map<LocalDate, double>? kg = const {};
  @override
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to) async =>
      kg ?? (throw StateError('health'));
  @override
  Future<HealthDay?> day(LocalDate d) async {
    reads.add(d);
    return const HealthDay(steps: 5000);
  }
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  final now = DateTime(2026, 12, 28, 13);
  const today = LocalDate(2026, 12, 28);
  late MemoryRepository repo;
  late _Health health;
  setUp(() {
    repo = MemoryRepository()
      ..player = PlayerState.initial(DateTime(2026, 5, 1, 12)).copyWith(
        lastClosedDate: today.addDays(-1),
        // Not an assessment day: today's quest waits for the System.
        assessments: [
          AssessmentResult(
            date: today.addDays(-1),
            pushUps: 10,
            gobletSquats: 10,
            burpees3min: 10,
            sen: 0,
            rankAfter: Rank.e,
            passed: true,
          ),
        ],
      );
    health = _Health();
  });

  ProviderContainer make(_Brain brain) {
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        systemBrainProvider.overrideWithValue(brain),
        healthSourceProvider.overrideWithValue(health),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() async {
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('orders and food read the same 14-day record', () async {
    final brain = _Brain();
    final c = make(brain);
    await c.read(gameControllerProvider.future);
    await settle();
    await c.read(gameControllerProvider.notifier).addMeal('poha');
    await settle();
    for (final ctx in [brain.orders.single, brain.fuels.single]) {
      final daily = ctx['daily'] as List;
      expect(daily, hasLength(14));
      expect((daily.first as Map)['steps'], 5000);
    }
    expect(brain.fuels.single['meal'], 'poha');
    expect(brain.fuels.single['exercises'], isNotNull);
  });

  test('orders can look up a day months ago without a deadlock', () async {
    final old = today.addDays(-200);
    repo.days[old] = DayRecord(
      date: old,
      timeZone: 'IST',
      meals: [Meal(id: 'a', text: 'old thali', at: now)],
    );
    final brain = _Brain(
      wanted: [
        RecordLookup(RecordKind.meals, old, old),
        RecordLookup(RecordKind.health, const LocalDate(2020, 1, 1), today),
      ],
    );
    final c = make(brain);
    await c.read(gameControllerProvider.future);
    await settle();
    expect('${brain.found![0]['data']}', contains('old thali'));
    // Clipped to the first day, and to the newest 92 days for Health.
    expect(brain.found![1]['note'], isNotNull);
    expect(health.reads, isNot(contains(today.addDays(-92))));
    expect(health.reads, contains(today.addDays(-91)));
    expect(
      (await c.read(gameControllerProvider.future)).today.directive!.brief,
      'Go.',
    );
  });

  test('a meal is saved while orders are still being prepared', () async {
    final gate = Completer<void>();
    final c = make(_Brain(gate: gate));
    await c.read(gameControllerProvider.future);
    await settle();
    await c
        .read(gameControllerProvider.notifier)
        .addMeal('chai')
        .timeout(const Duration(seconds: 2));
    var v = await c.read(gameControllerProvider.future);
    expect(v.today.meals.single.text, 'chai');
    expect(v.awaitingSystem, isTrue);
    gate.complete();
    await settle();
    v = await c.read(gameControllerProvider.future);
    expect(v.today.directive!.brief, 'Go.');
    expect(v.today.meals.single.text, 'chai');
  });

  test(
    'the System gets Apple Health weights; a failure costs only them',
    () async {
      repo.player = repo.player!.copyWith(
        weighIns: [WeighIn(date: today.addDays(-2), weightKg: 70)],
      );
      health.kg = {today.addDays(-1): 69};
      final brain = _Brain();
      await make(brain).read(gameControllerProvider.future);
      await settle();
      expect(brain.orders.single['weights'], hasLength(2));

      health.kg = null;
      repo.days.clear();
      final second = _Brain();
      await make(second).read(gameControllerProvider.future);
      await settle();
      expect(second.orders.single['weights'], hasLength(1));
      expect(second.orders.single['daily'], isNotEmpty);
    },
  );
}
