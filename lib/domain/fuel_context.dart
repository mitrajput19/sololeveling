import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/wellness.dart';

/// How far back past meals go, so repeated meals keep the same number.
const fuelHistoryDays = 14;

/// What the AI sees when it estimates [meal] (or, without one, only advises)
/// for [day].
Map<String, dynamic> fuelContext({
  required PlayerState player,
  required Map<LocalDate, DayRecord> days,
  required DayRecord day,
  required DateTime now,
  Meal? meal,
  bool extraAllowed = false,
}) {
  final weight = latestWeightKg(player.bodyChecks);
  final target = kcalTarget(
    profile: player.profile,
    weightKg: weight,
    today: day.date,
  );
  final eaten = eatenKcal(day.meals);
  String two(int n) => n.toString().padLeft(2, '0');
  return {
    'date': day.date.toKey(),
    'time': '${two(now.hour)}:${two(now.minute)}',
    'eatenKcal': eaten,
    'eatenProteinG': eatenProteinG(day.meals),
    if (target != null) 'targetKcal': target,
    if (target != null) 'remainingKcal': target - eaten,
    if (weight != null) 'proteinTargetG': proteinTargetG(weight),
    if (weight != null) 'weightKg': weight,
    'extraAllowed': extraAllowed,
    if (day.quest != null) 'todaysFocus': day.quest!.focus.name,
    'todaysMeals': [
      for (final m in day.meals)
        if (m.counted) {'text': m.text, 'kcal': m.estimate!.kcal},
    ],
    'recentMeals': [
      for (var i = fuelHistoryDays; i >= 1; i--)
        for (final m in days[day.date.addDays(-i)]?.meals ?? const <Meal>[])
          if (m.counted)
            {
              'date': day.date.addDays(-i).toKey(),
              'text': m.text,
              'kcal': m.estimate!.kcal,
            },
    ],
    if (meal != null) 'meal': meal.text,
  };
}
