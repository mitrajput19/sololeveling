import 'package:arise/core/local_date.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/services/health_service.dart';

/// One Monday-to-Sunday week of training, for the Progress tab.
class WeekSummary {
  const WeekSummary({
    required this.trainingDays,
    required this.totalSets,
    required this.totalReps,
    required this.avgSteps,
    required this.dietDays,
    required this.waterDays,
    required this.recordsBroken,
  });

  final int trainingDays, totalSets, totalReps, dietDays, waterDays;

  /// Average steps over days that have Health data; null without any.
  final int? avgSteps;
  final int recordsBroken;
}

/// A "reduced" day: cleared on the lighter quest the System offered.
bool isReducedDay(DayRecord d) =>
    isClearedOutcome(d.outcome) && d.appeal?.outcome == AppealOutcome.reduced;

/// Diet counts as hit with at least one yes (what the System rewards).
bool dietHit(DayRecord d) => d.dietRewarded || (d.diet?.yesCount ?? 0) >= 1;

/// Water counts as hit once the target was reached (what the System rewards).
bool waterHit(DayRecord d) => d.waterRewarded;

/// Totals for the seven days from [weekStart]. Cleared and reduced days are
/// training days; excused days are not. [records] adds "records broken".
WeekSummary weekSummary(
  Map<LocalDate, DayRecord> days,
  LocalDate weekStart, {
  Map<LocalDate, HealthDay>? health,
  Map<String, ExerciseRecord>? records,
}) {
  var training = 0, sets = 0, reps = 0, diet = 0, water = 0;
  var stepSum = 0, stepDays = 0;
  for (var i = 0; i < 7; i++) {
    final date = weekStart.addDays(i);
    final d = days[date];
    if (d != null) {
      if (isClearedOutcome(d.outcome)) training++;
      for (final q in [d.quest, d.penaltyQuest, d.awakeningQuest]) {
        if (q == null) continue;
        for (final s in q.sets) {
          if (!s.done) continue;
          sets++;
          reps += s.loggedReps ?? 0;
        }
      }
      if (dietHit(d)) diet++;
      if (waterHit(d)) water++;
    }
    final steps = health?[date]?.steps ?? 0;
    if (steps > 0) {
      stepSum += steps;
      stepDays++;
    }
  }
  final end = weekStart.addDays(6);
  final broken = records == null
      ? 0
      : records.values
            .where(
              (r) =>
                  r.sessions > 1 &&
                  r.bestDate.compareTo(weekStart) >= 0 &&
                  r.bestDate.compareTo(end) <= 0,
            )
            .length;
  return WeekSummary(
    trainingDays: training,
    totalSets: sets,
    totalReps: reps,
    avgSteps: stepDays == 0 ? null : (stepSum / stepDays).round(),
    dietDays: diet,
    waterDays: water,
    recordsBroken: broken,
  );
}
