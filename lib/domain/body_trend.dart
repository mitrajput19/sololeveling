import 'dart:math' as math;

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';

const _averageDays = 7, _trendDays = 28, _waistDays = 56;
const _minWeights = 4, _minChecks = 3, _minSpanDays = 14;

/// Weekly change (kg or cm) that counts as holding.
const holdingPerWeek = 0.05;

enum WeightSource { check, own, health }

typedef DayWeight = ({double kg, WeightSource source});

/// One weight per day, oldest first: the weekly check, else the Player's own
/// weigh-in, else Apple Health.
Map<LocalDate, DayWeight> mergedWeights(
  PlayerState p,
  Map<LocalDate, double> health,
) {
  final all = <LocalDate, DayWeight>{
    for (final e in health.entries)
      e.key: (kg: e.value, source: WeightSource.health),
    for (final w in p.weighIns)
      w.date: (kg: w.weightKg, source: WeightSource.own),
    for (final c in p.bodyChecks)
      c.date: (kg: c.weightKg, source: WeightSource.check),
  };
  return {for (final d in all.keys.toList()..sort()) d: all[d]!};
}

/// Average of [day] and the six before it, over the days with a weight.
double? averageOn(Map<LocalDate, double> kg, LocalDate day) {
  final found = [for (var i = 0; i < _averageDays; i++) ?kg[day.addDays(-i)]];
  return found.isEmpty ? null : found.reduce((a, b) => a + b) / found.length;
}

/// Change per week along the least-squares line. Needs two different days.
double _perWeek(Map<LocalDate, double> values) {
  final first = values.keys.first;
  final x = [for (final d in values.keys) first.daysUntil(d).toDouble()];
  final y = values.values.toList();
  double mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;
  final mx = mean(x), my = mean(y);
  var top = 0.0, bottom = 0.0;
  for (var i = 0; i < x.length; i++) {
    top += (x[i] - mx) * (y[i] - my);
    bottom += (x[i] - mx) * (x[i] - mx);
  }
  return top / bottom * 7;
}

/// The last [count] days of [values], today included; needs them sorted.
Map<LocalDate, double> _recent(
  Map<LocalDate, double> values,
  LocalDate today,
  int count,
) => {
  for (final e in values.entries)
    if (e.key.daysUntil(today) case final ago when ago >= 0 && ago < count)
      e.key: e.value,
};

int _span(Map<LocalDate, double> v) =>
    v.isEmpty ? 0 : v.keys.first.daysUntil(v.keys.last);

/// Where weight and waist are heading. Null where there is too little to say.
class BodyTrend {
  const BodyTrend({
    required this.averageKg,
    required this.weeklyKg,
    required this.forecastKg,
    required this.weeklyWaistCm,
    required this.forecastWaistCm,
    required this.weightsMissing,
    required this.daysMissing,
    required this.checksMissing,
    required this.daysLeft,
    required this.hasWeights,
  });

  /// Whether any weight is known, however old.
  final bool hasWeights;

  /// Over the last 7 days.
  final double? averageKg;

  final double? weeklyKg, weeklyWaistCm;

  /// On [fatLossGoalDate] if this continues; only while going down.
  final double? forecastKg, forecastWaistCm;

  /// What a trend still needs.
  final int weightsMissing, daysMissing, checksMissing;

  /// Days to [fatLossGoalDate], never negative.
  final int daysLeft;

  /// More than 1% of body weight a week.
  bool get tooFast =>
      weeklyKg != null && averageKg != null && -weeklyKg! > averageKg! / 100;
}

BodyTrend bodyTrend(
  PlayerState p,
  Map<LocalDate, double> health,
  LocalDate today,
) {
  final daysLeft = math.max(0, today.daysUntil(fatLossGoalDate));
  double? forecast(double? from, double? weekly) =>
      from == null ||
          weekly == null ||
          weekly > -holdingPerWeek ||
          daysLeft == 0
      ? null
      : from + weekly / 7 * daysLeft;

  final all = mergedWeights(p, health);
  final kg = _recent(all.map((d, w) => MapEntry(d, w.kg)), today, _trendDays);
  final average = averageOn(kg, today);
  final weightsMissing = math.max(0, _minWeights - kg.length);
  final daysMissing = math.max(0, _minSpanDays - _span(kg));
  final weeklyKg = weightsMissing + daysMissing > 0 ? null : _perWeek(kg);

  final checks = [...p.bodyChecks]..sort((a, b) => a.date.compareTo(b.date));
  final waist = _recent(
    {for (final c in checks) c.date: c.waistCm},
    today,
    _waistDays,
  );
  // Checks on neighbouring days say nothing about weeks.
  final checksMissing = math.max(
    _span(waist) < _minSpanDays ? 1 : 0,
    _minChecks - waist.length,
  );
  final weeklyWaist = checksMissing > 0 ? null : _perWeek(waist);

  return BodyTrend(
    averageKg: average,
    weeklyKg: weeklyKg,
    forecastKg: forecast(average, weeklyKg),
    weeklyWaistCm: weeklyWaist,
    forecastWaistCm: forecast(waist.values.lastOrNull, weeklyWaist),
    weightsMissing: weightsMissing,
    daysMissing: daysMissing,
    checksMissing: checksMissing,
    daysLeft: daysLeft,
    hasWeights: all.isNotEmpty,
  );
}
