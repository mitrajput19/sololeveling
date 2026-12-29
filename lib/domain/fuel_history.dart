import 'package:arise/core/local_date.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';

/// What was eaten on one day against its target.
class FuelDay {
  const FuelDay({
    required this.date,
    this.eaten,
    this.target,
    required this.complete,
  });
  final LocalDate date;

  /// Null when nothing was logged, or a past day has a meal not counted: the
  /// real total is unknown.
  final int? eaten, target;

  /// A finished day whose every logged meal is counted.
  final bool complete;
}

/// The last [count] days, oldest first, today last.
List<FuelDay> fuelDays(
  PlayerState p,
  Map<LocalDate, DayRecord> days,
  LocalDate today,
  int count,
) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final date = today.addDays(-i);
      final day = days[date] ?? DayRecord(date: date, timeZone: '');
      final known =
          day.meals.isNotEmpty &&
          (i == 0
              ? day.meals.any((m) => m.counted)
              : day.meals.every((m) => m.counted));
      return FuelDay(
        date: date,
        eaten: known ? eatenKcal(day.meals) : null,
        target: targetOn(p, day),
        complete: known && i > 0,
      );
    }(),
];

/// Averages of the complete days only, and how many there were.
({int eaten, int? target, int used})? fuelAverage(List<FuelDay> days) {
  final done = days.where((d) => d.complete).toList();
  if (done.isEmpty) return null;
  int avg(Iterable<int> v) => (v.reduce((a, b) => a + b) / v.length).round();
  final targets = done.map((d) => d.target).nonNulls;
  return (
    eaten: avg(done.map((d) => d.eaten!)),
    target: targets.isEmpty ? null : avg(targets),
    used: done.length,
  );
}
