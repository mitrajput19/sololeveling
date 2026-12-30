import 'package:arise/core/local_date.dart';
import 'package:arise/services/health_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';

HealthDataPoint _p(
  HealthDataType type,
  HealthValue value,
  DateTime from,
  DateTime to,
  HealthDataUnit unit,
) => HealthDataPoint(
  uuid: '${type.name}$from',
  value: value,
  type: type,
  unit: unit,
  dateFrom: from,
  dateTo: to,
  sourcePlatform: HealthPlatformType.appleHealth,
  sourceDeviceId: 'd',
  sourceId: 's',
  sourceName: 'n',
);

void main() {
  test('NoHealthSource has no data and no access', () async {
    const s = NoHealthSource();
    expect(await s.requestAccess(), isFalse);
    expect(await s.day(const LocalDate(2026, 12, 22)), isNull);
    expect(
      await s.stepsBetween(DateTime(2026, 12, 22, 22), DateTime(2026, 12, 23)),
      isNull,
    );
  });

  test('summarise folds samples into daily numbers', () {
    final t = DateTime(2026, 12, 22, 7);
    final h = summarise(8200, [
      _p(
        HealthDataType.DISTANCE_WALKING_RUNNING,
        NumericHealthValue(numericValue: 2500),
        t,
        t.add(const Duration(hours: 1)),
        HealthDataUnit.METER,
      ),
      _p(
        HealthDataType.DISTANCE_WALKING_RUNNING,
        NumericHealthValue(numericValue: 1700),
        t,
        t.add(const Duration(hours: 1)),
        HealthDataUnit.METER,
      ),
      _p(
        HealthDataType.ACTIVE_ENERGY_BURNED,
        NumericHealthValue(numericValue: 310.4),
        t,
        t.add(const Duration(hours: 1)),
        HealthDataUnit.KILOCALORIE,
      ),
      _p(
        HealthDataType.WORKOUT,
        WorkoutHealthValue(
          workoutActivityType: HealthWorkoutActivityType.WALKING,
        ),
        t,
        t.add(const Duration(minutes: 45)),
        HealthDataUnit.NO_UNIT,
      ),
      _p(
        HealthDataType.WEIGHT,
        NumericHealthValue(numericValue: 88.4),
        t,
        t,
        HealthDataUnit.KILOGRAM,
      ),
      _p(
        HealthDataType.WEIGHT,
        NumericHealthValue(numericValue: 88.0),
        t.add(const Duration(hours: 5)),
        t.add(const Duration(hours: 5)),
        HealthDataUnit.KILOGRAM,
      ),
    ]);
    expect(h.steps, 8200);
    expect(h.distanceKm, closeTo(4.2, 1e-9));
    expect(h.activeKcal, 310);
    expect(h.workouts, [(type: 'walking', minutes: 45)]);
    expect(h.workoutMinutes, 45);
    expect(h.weightKg, 88.0);
    expect(h.toJson().keys, containsAll(['steps', 'distanceKm', 'weightKg']));
  });

  test('the latest weight of each game day', () {
    HealthDataPoint w(DateTime at, num kg) => _p(
      HealthDataType.WEIGHT,
      NumericHealthValue(numericValue: kg),
      at,
      at,
      HealthDataUnit.KILOGRAM,
    );
    expect(
      dailyWeights([
        w(DateTime(2026, 12, 28, 20), 70.5),
        w(DateTime(2026, 12, 28, 8), 70),
        w(DateTime(2026, 12, 30, 0, 30), 71),
        w(DateTime(2026, 12, 30, 8), 3),
      ]),
      {const LocalDate(2026, 12, 28): 70.5, const LocalDate(2026, 12, 29): 71},
    );
  });
}
