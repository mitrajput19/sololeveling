import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/water_history.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 30);
  DayRecord day(int back, List<int> ml, {DayOutcome? outcome}) => DayRecord(
    date: today.addDays(-back),
    timeZone: 'IST',
    outcome: outcome,
    water: [
      for (final m in ml)
        WaterEntry(container: 'x', ml: m, at: DateTime(2026, 12, 30, 9)),
    ],
  );
  final player = PlayerState.initial(DateTime(2026, 11, 1)).copyWith(
    bodyChecks: [
      BodyCheck(date: today.addDays(-3), waistCm: 90, weightKg: 100),
    ],
  );
  Map<LocalDate, DayRecord> map(List<DayRecord> l) => {
    for (final d in l) d.date: d,
  };

  test('each day against its own target; nothing logged is unknown', () {
    final list = waterDays(
      map([
        day(0, [1000, 500]),
        day(1, [4000], outcome: DayOutcome.cleared),
        day(2, const []),
        day(5, [3000]),
        day(7, [900]),
      ]),
      player,
      today,
      7,
    );
    expect(list, hasLength(7));
    expect(list.last, (date: today, ml: 1500, target: 3500));
    expect(list[5], (date: today.addDays(-1), ml: 4000, target: 4000));
    expect(list[4].ml, isNull);
    expect(list[3].ml, isNull);
    expect(list[1], (date: today.addDays(-5), ml: 3000, target: 3000));
    // Today is not over, so it is left out.
    expect(waterSummary(list), (averageMl: 3500, onTarget: 2, logged: 2));
  });

  test('nothing logged at all', () {
    final list = waterDays(const {}, player, today, 7);
    expect(waterSummary(list), (averageMl: null, onTarget: 0, logged: 0));
  });
}
