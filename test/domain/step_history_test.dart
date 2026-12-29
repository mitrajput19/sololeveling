import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/step_history.dart';
import 'package:arise/services/health_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const d = LocalDate(2026, 12, 1);
  DayRecord day([Movement? m]) => DayRecord(date: d, timeZone: '', movement: m);

  test('goal: the step quest, else 8,000', () {
    expect(stepGoal(day()), 8000);
    expect(stepGoal(day(const Movement(steps: 6500, label: 'Walk'))), 6500);
    expect(stepGoal(day(const Movement(minutes: 30, label: 'Cycle'))), 8000);
  });

  test('days without steps or calories are no data, not zero', () {
    final s = stepSummary({
      d: const HealthDay(steps: 4000, activeKcal: 200),
      d.addDays(1): const HealthDay(),
      d.addDays(2): const HealthDay(steps: 8000),
    });
    expect(s.avgSteps, 6000);
    expect(s.avgActiveKcal, 200);
    expect(s.best!.date, d.addDays(2));
    expect(s.best!.steps, 8000);
    final none = stepSummary({d: const HealthDay()});
    expect((none.avgSteps, none.avgActiveKcal, none.best), (null, null, null));
  });
}
