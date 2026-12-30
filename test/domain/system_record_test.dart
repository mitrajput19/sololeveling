import 'dart:convert';
import 'dart:io';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 29);
  final player = PlayerState.initial(DateTime(2026, 11, 1)).copyWith(
    profile: const BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male),
    bodyChecks: [
      for (var i = 10; i >= 1; i--)
        BodyCheck(date: today.addDays(-7 * i), waistCm: 90.0 + i, weightKg: 71),
    ],
  );
  Meal meal(String id, {int? kcal}) => Meal(
    id: id,
    text: 'meal $id',
    at: DateTime(2026, 12, 28, 13),
    estimate: kcal == null
        ? null
        : MealEstimate(
            low: kcal,
            high: kcal,
            items: [MealItem(name: 'x', portion: '', kcal: kcal, proteinG: 20)],
          ),
  );
  DayRecord day(LocalDate d, [List<Meal> meals = const []]) =>
      DayRecord(date: d, timeZone: 'IST', meals: meals);

  test('Health numbers that were not recorded are left out, never 0', () {
    expect(const HealthDay().toJson(), isEmpty);
    expect(const HealthDay(steps: 4000).toJson(), {'steps': 4000});
    final d = today.addDays(-1);
    final line = dayLine(d, null, player: player, health: const HealthDay());
    expect(line.containsKey('burnedKcal'), isFalse);
    final looked = lookupResult(
      RecordLookup(RecordKind.health, d, today),
      const {},
      player,
      health: {d: const HealthDay(), today: const HealthDay(steps: 900)},
    );
    expect(looked['data'], [
      {'date': today.toKey(), 'steps': 900},
    ]);
  });

  test('day line leaves out what is unknown', () {
    final yesterday = today.addDays(-1);
    final empty = dayLine(yesterday, day(yesterday), player: player);
    expect(empty['training'], 'missed');
    for (final k in ['eatenKcal', 'proteinG', 'steps', 'waterMl', 'diet']) {
      expect(empty.containsKey(k), isFalse, reason: k);
    }
    expect(empty.containsKey('burnedKcal'), isFalse);

    final some = dayLine(
      yesterday,
      day(yesterday, [meal('a', kcal: 600), meal('b')]),
      player: player,
      health: const HealthDay(steps: 6000, activeKcal: 200),
    );
    expect(some['eatenKcal'], 600);
    expect(some['proteinG'], 20);
    expect(some['uncountedMeals'], 1);
    expect(some['steps'], 6000);
    expect(some['burnedKcal'], greaterThan(1800));

    // Only uncounted meals: the total is unknown, not 0.
    final unknown = dayLine(
      yesterday,
      day(yesterday, [meal('b')]),
      player: player,
    );
    expect(unknown.containsKey('eatenKcal'), isFalse);
    expect(
      dayLine(today, day(today), player: player, isToday: true)["training"],
      "open",
    );
  });

  test('record: 14 days, all checks, no days before the start', () {
    Map<String, dynamic> record(PlayerState p) => systemRecord(
      base: const {'streak': 3},
      player: p,
      days: {today: day(today)},
      today: today,
      health: const {},
    );
    final r = record(player);
    final daily = r['daily'] as List;
    expect(daily, hasLength(14));
    expect((daily.last as Map)['date'], '2026-12-29');
    expect(r['streak'], 3);
    expect(r['bodyChecks'], hasLength(10));
    expect((r['profile'] as Map)['age'], 25);
    expect((r['calorieTarget'] as Map)['kcal'], isA<int>());
    expect(jsonEncode(r), isNot(matches(RegExp('uid|email'))));

    final fresh = record(player.copyWith(createdAt: DateTime(2026, 12, 27, 9)));
    expect(fresh['daily'], hasLength(3));
  });

  test('look-ups: junk dropped, order fixed, at most 3', () {
    Map<String, Object?> l(Object? k, Object? a, Object? b) => {
      'kind': k,
      'from': a,
      'to': b,
    };
    final got = parseLookups([
      l('secrets', '2026-12-01', '2026-12-02'),
      l('meals', 'soon', '2026-12-02'),
      l('meals', '2026-12-09', '2026-12-02'),
      l('training', '2026-12-01', '2026-12-02'),
      l('health', '2026-12-01', '2026-12-02'),
      l('water', '2026-12-01', '2026-12-02'),
    ]);
    expect(got.map((x) => x.kind), [
      RecordKind.meals,
      RecordKind.training,
      RecordKind.health,
    ]);
    expect(got.first.from, const LocalDate(2026, 12, 2));
    expect(parseLookups('nope'), isEmpty);
  });

  test('look-up detail up to 31 days, day lines beyond', () {
    final d = today.addDays(-3);
    final days = {
      d: day(d, [meal('a', kcal: 600)]),
    };
    Map<String, dynamic> get(int back, [RecordKind k = RecordKind.meals]) =>
        lookupResult(
          RecordLookup(k, today.addDays(-back), today),
          days,
          player,
        );
    final near = (get(10)['data'] as List).single as Map;
    expect((near['meals'] as List).single['text'], 'meal a');
    final far = get(40)['data'] as List;
    expect(far, hasLength(41));
    expect(jsonEncode(far), isNot(contains('meal a')));
    expect(get(40, RecordKind.bodyChecks)['data'], hasLength(5));
    expect(get(5, RecordKind.appeals)['data'], isEmpty);
  });

  test('the record names all eight muscles against the goal', () {
    final lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
    final days = {
      today: DayRecord(
        date: today,
        timeZone: 'IST',
        quest: const QuestPlan(
          kind: QuestKind.normal,
          focus: Focus.push,
          sets: [
            ExerciseSet(exerciseId: 'push_up', loggedReps: 10),
            ExerciseSet(exerciseId: 'burpees', loggedReps: 10),
          ],
          estimatedMinutes: 5,
        ),
      ),
    };
    final r = systemRecord(
      base: const {},
      player: player,
      days: days,
      today: today,
      health: const {},
      muscles: muscleWeek(days, today, Rank.e, lib),
    );
    final m = r['muscles'] as Map;
    expect(m['goalPerMuscle'], 6);
    expect(m['conditioningSets'], 1);
    final per = m['perMuscle'] as Map;
    expect(per.keys, [for (final x in Muscle.values) x.name]);
    expect(per['chest'], {
      'sets': 1.0,
      'missing': 5.0,
      'lastTrained': today.toKey(),
    });
    expect(per['back'], {'sets': 0.0, 'missing': 6.0});
    expect(() => jsonEncode(r), returnsNormally);
  });

  test('weights, trend, belly answer and water pace, each when known', () {
    Map<String, dynamic> record(
      PlayerState p, {
      Map<LocalDate, double> health = const {},
      int? behind,
    }) => systemRecord(
      base: const {},
      player: p,
      days: const {},
      today: today,
      health: const {},
      healthWeights: health,
      waterBehind: behind,
    );
    const keys = ['weights', 'bodyTrend', 'bellyVisible', 'waterBehindMl'];
    final none = record(player.copyWith(bodyChecks: const []));
    for (final k in keys) {
      expect(none.containsKey(k), isFalse, reason: k);
    }
    final p = player.copyWith(
      bodyChecks: [
        BodyCheck(
          date: today.addDays(-20),
          waistCm: 92,
          weightKg: 72,
          bellyVisible: true,
        ),
      ],
      weighIns: [
        for (var i = 0; i < 4; i++)
          WeighIn(date: today.addDays(-i * 5), weightKg: 70 + i * 0.5),
        WeighIn(date: today.addDays(-40), weightKg: 80),
      ],
    );
    final r = record(p, health: {today.addDays(-1): 70.123}, behind: 400);
    expect(r['weights'], hasLength(6));
    expect((r['weights'] as List).last, {'date': today.toKey(), 'kg': 70.0});
    expect((r['weights'] as List)[4], containsPair('kg', 70.1));
    final trend = r['bodyTrend'] as Map;
    expect(trend['weeklyKg'], lessThan(-0.5));
    expect(trend.keys, containsAll(['averageKg', 'forecastKg', 'daysLeft']));
    expect(trend.containsKey('weeklyWaistCm'), isFalse);
    expect(r['bellyVisible'], isTrue);
    expect(r['waterBehindMl'], 400);
    expect(jsonEncode(r), isNot(matches(RegExp('uid|email'))));

    final found = lookupResult(
      RecordLookup(RecordKind.bodyChecks, today.addDays(-5), today),
      const {},
      p,
    );
    expect(found['weighIns'], hasLength(2));
  });
}
