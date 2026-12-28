import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/fuel_context.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const profile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);
  const dec28 = LocalDate(2026, 12, 28);

  Meal meal(String id, {int? low, int? high, int protein = 0}) => Meal(
    id: id,
    text: 'meal $id',
    at: DateTime(2026, 12, 28, 13),
    estimate: low == null
        ? null
        : MealEstimate(
            low: low,
            high: high!,
            items: [
              MealItem(
                name: 'Roti',
                portion: '3',
                kcal: low,
                proteinG: protein,
              ),
            ],
          ),
  );

  group('target', () {
    int? at(LocalDate d, {BodyProfile? p = profile, double? kg = 70.5}) =>
        kcalTarget(profile: p, weightKg: kg, today: d);

    test('1750 up to the goal date, 1900 after it', () {
      expect(at(dec28), 1750);
      expect(at(fatLossGoalDate), 1750);
      expect(at(fatLossGoalDate.addDays(1)), 1900);
    });

    test('unknown profile or weight: no target', () {
      expect(at(dec28, p: null), isNull);
      expect(at(dec28, kg: null), isNull);
    });

    test('never below resting burn', () {
      expect(kcalFloor(profile, 70.5), 1650);
      const small = BodyProfile(heightCm: 150, age: 60, sex: Sex.female);
      expect(at(dec28, p: small, kg: 45), kcalFloor(small, 45));
    });

    test('profile limits', () {
      expect(profile.valid, isTrue);
      BodyProfile p(double h, int a) =>
          BodyProfile(heightCm: h, age: a, sex: Sex.male);
      expect(p(119, 25).valid, isFalse);
      expect(p(221, 25).valid, isFalse);
      expect(p(double.nan, 25).valid, isFalse);
      expect(p(170, 17).valid, isFalse);
      expect(p(170, 101).valid, isFalse);
    });
  });

  group('parseFuelReply', () {
    Map<String, dynamic> raw(Object? low, Object? high) => {
      'items': [
        {'name': 'Roti', 'portion': '3', 'kcal': 285, 'proteinG': 9},
      ],
      'low': low,
      'high': high,
      'advice': ' Dal fits. ',
      'swaps': [
        {'product': 'Amul High Protein Paneer', 'why': 'Less fat.'},
        {'product': ''},
        'junk',
      ],
    };

    test('parses estimate, advice and swaps', () {
      final r = parseFuelReply(raw(700, 900))!;
      expect(r.estimate!.kcal, 800);
      expect(r.estimate!.proteinG, 9);
      expect(r.advice, 'Dal fits.');
      expect(r.swaps.single.product, 'Amul High Protein Paneer');
    });

    test('orders a reversed range and clamps absurd numbers', () {
      final r = parseFuelReply(raw(900, 700))!.estimate!;
      expect((r.low, r.high, r.kcal), (700, 900, 800));
      final big = parseFuelReply(raw(-5, 99999))!.estimate!;
      expect((big.low, big.high), (0, maxMealKcal));
    });

    test('no items or no numbers: advice only', () {
      expect(parseFuelReply({'items': [], 'low': 1, 'high': 2}), isNull);
      final r = parseFuelReply(raw(null, 'x'))!;
      expect(r.estimate, isNull);
      expect(r.advice, 'Dal fits.');
      expect(parseFuelReply('x'), isNull);
    });
  });

  test('totals skip meals that are not counted yet', () {
    final meals = [
      meal('a', low: 700, high: 900, protein: 20),
      meal('b'),
      meal('c', low: 200, high: 300, protein: 5),
    ];
    expect(eatenKcal(meals), 1050);
    expect(eatenProteinG(meals), 25);
    expect(meals[1].counted, isFalse);
  });

  test('day and player round-trip; old saves load', () {
    final day = DayRecord(
      date: dec28,
      timeZone: 'IST',
      meals: [meal('a', low: 700, high: 900), meal('b')],
      fuelAdvice: 'Dal fits.',
      fuelSwaps: const [FoodSwap(product: 'Skyr', why: 'Protein.')],
    );
    expect(DayRecord.fromJson(day.toJson()), day);
    expect(day.copyWith(rerolls: 1).meals, day.meals);
    final old = day.toJson()
      ..remove('meals')
      ..remove('fuelAdvice')
      ..remove('fuelSwaps');
    expect(DayRecord.fromJson(old).meals, isEmpty);

    final p = PlayerState.initial(DateTime(2026)).copyWith(profile: profile);
    expect(PlayerState.fromJson(p.toJson()), p);
    expect(PlayerState.fromJson(p.toJson()..remove('profile')).profile, isNull);
  });

  test('context: target, remaining and past meals, no pending ones', () {
    final player = PlayerState.initial(DateTime(2026)).copyWith(
      profile: profile,
      bodyChecks: const [BodyCheck(date: dec28, waistCm: 94, weightKg: 70.5)],
    );
    final yesterday = DayRecord(
      date: dec28.addDays(-1),
      timeZone: 'IST',
      meals: [meal('y', low: 700, high: 900), meal('z')],
    );
    final day = DayRecord(
      date: dec28,
      timeZone: 'IST',
      meals: [meal('a', low: 900, high: 1100)],
    );
    final c = fuelContext(
      player: player,
      days: {yesterday.date: yesterday, dec28: day},
      day: day,
      now: DateTime(2026, 12, 28, 15, 5),
      meal: meal('n'),
    );
    expect(c['targetKcal'], 1750);
    expect(c['eatenKcal'], 1000);
    expect(c['remainingKcal'], 750);
    expect(c['proteinTargetG'], 113);
    expect(c['time'], '15:05');
    expect(c['meal'], 'meal n');
    expect(c['recentMeals'], [
      {'date': '2026-12-27', 'text': 'meal y', 'kcal': 800},
    ]);
  });
}
