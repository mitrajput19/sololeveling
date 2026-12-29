import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/services/health_service.dart' show HealthDay;

/// The step goal on days without a step quest.
const defaultStepGoal = 8000;

int stepGoal(DayRecord day) => day.movement?.steps ?? defaultStepGoal;

class StepSummary {
  const StepSummary({this.avgSteps, this.avgActiveKcal, this.best});
  final int? avgSteps, avgActiveKcal;
  final ({LocalDate date, int steps})? best;
}

/// Averages over days with data: 0 steps or 0 calories means not recorded.
StepSummary stepSummary(Map<LocalDate, HealthDay> days) {
  int? avg(Iterable<int> values) {
    final v = values.where((x) => x > 0).toList();
    return v.isEmpty ? null : (v.reduce((a, b) => a + b) / v.length).round();
  }

  ({LocalDate date, int steps})? best;
  for (final e in days.entries) {
    if (e.value.steps > (best?.steps ?? 0)) {
      best = (date: e.key, steps: e.value.steps);
    }
  }
  return StepSummary(
    avgSteps: avg(days.values.map((h) => h.steps)),
    avgActiveKcal: avg(days.values.map((h) => h.activeKcal)),
    best: best,
  );
}
