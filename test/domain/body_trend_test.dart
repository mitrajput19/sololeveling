import 'package:arise/core/local_date.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 30);
  PlayerState player({
    Map<int, double> own = const {},
    List<BodyCheck> checks = const [],
    LocalDate from = today,
  }) => PlayerState.initial(DateTime(2026, 9, 1)).copyWith(
    weighIns: [
      for (final e in own.entries)
        WeighIn(date: from.addDays(-e.key), weightKg: e.value),
    ],
    bodyChecks: checks,
  );
  BodyCheck check(int back, double waist, [double kg = 70]) =>
      BodyCheck(date: today.addDays(-back), waistCm: waist, weightKg: kg);

  test('one weight a day: check, then own, then Apple Health', () {
    final m = mergedWeights(
      player(own: {0: 71, 1: 72}, checks: [check(0, 90)]),
      {today: 73, today.addDays(-1): 74, today.addDays(-2): 75},
    );
    expect(m.keys.toList(), [today.addDays(-2), today.addDays(-1), today]);
    expect(m[today], (kg: 70.0, source: WeightSource.check));
    expect(m[today.addDays(-1)], (kg: 72.0, source: WeightSource.own));
    expect(m[today.addDays(-2)], (kg: 75.0, source: WeightSource.health));
  });

  test('the average uses only days with a weight', () {
    final kg = {today: 70.0, today.addDays(-6): 72.0, today.addDays(-7): 90.0};
    expect(averageOn(kg, today), 71);
    expect(averageOn(kg, today.addDays(20)), isNull);
  });

  test('a steady loss gives its change and forecast', () {
    final t = bodyTrend(
      player(own: {for (var i = 0; i < 28; i++) i: 70 + i * 0.1}),
      const {},
      today,
    );
    expect(t.daysLeft, 33);
    expect(t.averageKg, closeTo(70.3, 0.001));
    expect(t.weeklyKg, closeTo(-0.7, 0.001));
    expect(t.forecastKg, closeTo(67.0, 0.01));
    expect((t.weightsMissing, t.daysMissing), (0, 0));
    expect(t.tooFast, isFalse);
  });

  test('too little to say: what is missing', () {
    final three = bodyTrend(player(own: {0: 70, 10: 71, 20: 72}), {}, today);
    expect(three.weeklyKg, isNull);
    expect((three.weightsMissing, three.daysMissing), (1, 0));
    final close = bodyTrend(
      player(own: {0: 70, 4: 71, 8: 72, 13: 73}),
      {},
      today,
    );
    expect(close.weeklyKg, isNull);
    expect((close.weightsMissing, close.daysMissing), (0, 1));
    final one = bodyTrend(player(checks: [check(0, 90)]), {today: 80}, today);
    expect((one.averageKg, one.weightsMissing, one.daysMissing), (70, 3, 14));
    final none = bodyTrend(player(), {}, today);
    expect((none.averageKg, none.weightsMissing), (null, 4));
  });

  test('flat, rising and old weights', () {
    final flat = bodyTrend(
      player(own: {0: 70, 5: 70, 10: 70, 20: 70}),
      {},
      today,
    );
    expect(flat.weeklyKg, closeTo(0, 0.0001));
    expect(flat.forecastKg, isNull);
    final up = bodyTrend(
      player(own: {0: 72, 7: 71, 14: 70, 21: 69, 28: 200}),
      {},
      today,
    );
    expect(up.weeklyKg, closeTo(1, 0.001));
    expect(up.forecastKg, isNull);
  });

  test('waist needs three checks of the last eight weeks', () {
    final two = bodyTrend(
      player(checks: [check(60, 99), check(7, 91), check(0, 90)]),
      {},
      today,
    );
    expect((two.weeklyWaistCm, two.checksMissing), (null, 1));
    final three = bodyTrend(
      player(checks: [check(14, 92), check(7, 91), check(0, 90)]),
      {},
      today,
    );
    expect(three.weeklyWaistCm, closeTo(-1, 0.001));
    expect(three.forecastWaistCm, closeTo(90 - 33 / 7, 0.01));
    expect(three.checksMissing, 0);
  });

  test('on and after the goal date there is no forecast', () {
    for (final d in [fatLossGoalDate, const LocalDate(2027, 3, 1)]) {
      final t = bodyTrend(
        player(own: {for (var i = 0; i < 28; i++) i: 70 + i * 0.1}, from: d),
        {},
        d,
      );
      expect(t.daysLeft, 0);
      expect(t.weeklyKg, isNotNull);
      expect(t.forecastKg, isNull);
    }
  });

  test('more than one percent a week is too fast', () {
    BodyTrend at(double weekly) => bodyTrend(
      player(own: {for (var i = 0; i < 28; i++) i: 70 + i * weekly / 7}),
      {},
      today,
    );
    expect(at(1).tooFast, isTrue);
    expect(at(0.6).tooFast, isFalse);
  });

  test('saved, and old records still load', () {
    final p = player(
      own: {0: 70.4},
      checks: const [
        BodyCheck(date: today, waistCm: 90, weightKg: 70, bellyVisible: true),
      ],
    );
    expect(PlayerState.fromJson(p.toJson()), p);
    expect(p == p.copyWith(weighIns: const []), isFalse);
    final old = player(checks: [check(0, 90)]).toJson();
    expect(old.containsKey('weighIns'), isFalse);
    expect((old['bodyChecks'] as List).single, isNot(contains('bellyVisible')));
    expect(PlayerState.fromJson(old).weighIns, isEmpty);
  });
}
