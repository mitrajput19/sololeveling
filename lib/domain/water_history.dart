import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';

/// One day of water; [ml] is null when nothing was logged.
typedef WaterDay = ({LocalDate date, int? ml, int target});

/// The target of a day, for the weight known then.
int waterTargetOn(DayRecord d, PlayerState p) => waterTargetMl(
  weightKg: weightOn(p.bodyChecks, d.date),
  questCleared: isClearedOutcome(d.outcome),
);

/// The last [count] days, oldest first.
List<WaterDay> waterDays(
  Map<LocalDate, DayRecord> days,
  PlayerState p,
  LocalDate today,
  int count,
) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final date = today.addDays(-i);
      final d = days[date] ?? DayRecord(date: date, timeZone: '');
      return (
        date: date,
        ml: d.water.isEmpty ? null : waterTotalMl(d.water),
        target: waterTargetOn(d, p),
      );
    }(),
];

/// Over the days with something logged. The last one is today, which is not
/// over, so it is left out.
({int? averageMl, int onTarget, int logged}) waterSummary(List<WaterDay> days) {
  final past = days.take(days.length - 1);
  final known = [for (final d in past) ?d.ml];
  return (
    averageMl: known.isEmpty
        ? null
        : (known.reduce((a, b) => a + b) / known.length).round(),
    onTarget: past.where((d) => d.ml != null && d.ml! >= d.target).length,
    logged: known.length,
  );
}
