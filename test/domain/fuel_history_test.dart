import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/fuel_history.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 28);
  Meal meal(int? kcal) => Meal(
    id: 'm$kcal',
    text: 'x',
    at: DateTime(2026),
    estimate: kcal == null
        ? null
        : MealEstimate(low: kcal, high: kcal, items: const []),
  );
  DayRecord day(int back, List<int?> kcal, {int? target}) => DayRecord(
    date: today.addDays(-back),
    timeZone: '',
    targetKcal: target,
    meals: [for (final k in kcal) meal(k)],
  );
  final days = {
    for (final d in [
      day(0, [900], target: 1700),
      day(1, [1000, 800], target: 1800),
      day(2, [2000], target: 2000),
      day(3, [1000, null], target: 1800),
      day(4, [], target: 1800),
      day(5, [null], target: 1800),
    ])
      d.date: d,
  };

  test('average: only finished days with every meal counted', () {
    final list = fuelDays(PlayerState.initial(DateTime(2026)), days, today, 7);
    expect(list, hasLength(7));
    expect(list.last.date, today);
    expect(list.last.eaten, 900);
    expect(list[5].eaten, 1800);
    expect(list[2].eaten, isNull);
    expect(list[1].eaten, isNull);
    final a = fuelAverage(list)!;
    expect((a.eaten, a.target, a.used), (1900, 1900, 2));
    expect(fuelAverage([list.last]), isNull);
  });
}
