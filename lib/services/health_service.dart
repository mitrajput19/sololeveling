import 'dart:io' show Platform;

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/wellness.dart' show maxWeightKg, minWeightKg;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:health/health.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Daily summary numbers read from Apple Health. Nothing finer than this is
/// ever stored or sent to the AI.
class HealthDay {
  const HealthDay({
    this.steps = 0,
    this.distanceKm = 0,
    this.activeKcal = 0,
    this.workouts = const [],
    this.weightKg,
  });

  final int steps;
  final double distanceKm;
  final int activeKcal;
  final List<({String type, int minutes})> workouts;

  /// Latest body mass of the day, if one was recorded.
  final double? weightKg;

  int get workoutMinutes => workouts.fold(0, (a, w) => a + w.minutes);

  /// Whether anything about movement was recorded.
  bool get moved => steps > 0 || activeKcal > 0 || workouts.isNotEmpty;

  /// Summary numbers only, for the AI context. Health does not tell "none"
  /// from "not recorded", so a zero is left out.
  Map<String, dynamic> toJson() => {
    if (steps > 0) 'steps': steps,
    if (distanceKm > 0)
      'distanceKm': double.parse(distanceKm.toStringAsFixed(1)),
    if (activeKcal > 0) 'activeKcal': activeKcal,
    if (workouts.isNotEmpty)
      'workouts': [
        for (final w in workouts) {'type': w.type, 'minutes': w.minutes},
      ],
    if (weightKg != null) 'weightKg': weightKg,
  };
}

/// Read-only source of Health data. Null means "no data": not connected,
/// denied, or not on iOS.
abstract class HealthSource {
  /// False where Apple Health does not exist.
  bool get supported;

  /// True once the Player has connected it. Never prompts.
  Future<bool> hasAccess();

  /// Asks the Player for read access. Only ever called from Settings.
  Future<bool> requestAccess();

  /// Summary for [d], or null without access.
  Future<HealthDay?> day(LocalDate d);

  /// The latest weight (kg) of each day from [from] to [to]; empty without
  /// access or on a failed or slow read.
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to);

  /// Total steps from [from] to [to] (merged across sources), or null
  /// without access or on a failed or slow read.
  Future<int?> stepsBetween(DateTime from, DateTime to);
}

/// Android, tests and everyone who has not connected.
class NoHealthSource implements HealthSource {
  const NoHealthSource();
  @override
  bool get supported => false;
  @override
  Future<bool> hasAccess() async => false;
  @override
  Future<bool> requestAccess() async => false;
  @override
  Future<HealthDay?> day(LocalDate d) async => null;
  @override
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to) async =>
      const {};
  @override
  Future<int?> stepsBetween(DateTime from, DateTime to) async => null;
}

const healthAccessPrefKey = 'healthAccess';

/// A hung HealthKit query must never stall the app.
const healthReadTimeout = Duration(seconds: 5);

/// HealthKit through the `health` package (iOS only). The Player's answer is
/// remembered so reading never prompts.
class AppleHealthSource implements HealthSource {
  AppleHealthSource({Health? health}) : _health = health ?? Health();

  final Health _health;
  bool _configured = false;

  @override
  bool get supported => Platform.isIOS;

  @override
  Future<bool> hasAccess() async {
    if (!Platform.isIOS) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(healthAccessPrefKey) == true;
    } catch (e) {
      debugPrint('prefs read failed: $e');
      return false;
    }
  }

  static const _types = [
    HealthDataType.STEPS,
    HealthDataType.DISTANCE_WALKING_RUNNING,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.WORKOUT,
    HealthDataType.WEIGHT,
  ];

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  @override
  Future<bool> requestAccess() async {
    if (!Platform.isIOS) return false;
    var ok = false;
    try {
      await _configure();
      ok = await _health.requestAuthorization(
        _types,
        permissions: [for (final _ in _types) HealthDataAccess.READ],
      );
    } catch (e) {
      debugPrint('Health access failed: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(healthAccessPrefKey, ok);
    } catch (e) {
      debugPrint('prefs write failed: $e');
    }
    return ok;
  }

  @override
  Future<HealthDay?> day(LocalDate d) async {
    if (!Platform.isIOS) return null;
    try {
      if (!await hasAccess()) return null;
      return await _read(d).timeout(healthReadTimeout, onTimeout: () => null);
    } catch (e) {
      debugPrint('Health read failed: $e');
      return null;
    }
  }

  @override
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to) async {
    if (!Platform.isIOS) return const {};
    try {
      if (!await hasAccess()) return const {};
      await _configure();
      final points = await _health
          .getHealthDataFromTypes(
            types: [HealthDataType.WEIGHT],
            startTime: from.toDateTime(),
            endTime: to.addDays(2).toDateTime(),
          )
          .timeout(healthReadTimeout);
      final all = dailyWeights(points);
      return {
        for (final e in all.entries)
          if (e.key.compareTo(from) >= 0 && e.key.compareTo(to) <= 0)
            e.key: e.value,
      };
    } catch (e) {
      debugPrint('Health weights failed: $e');
      return const {};
    }
  }

  @override
  Future<int?> stepsBetween(DateTime from, DateTime to) async {
    if (!Platform.isIOS) return null;
    try {
      if (!await hasAccess()) return null;
      return await _steps(
        from,
        to,
      ).timeout(healthReadTimeout, onTimeout: () => null);
    } catch (e) {
      debugPrint('Health steps failed: $e');
      return null;
    }
  }

  Future<int?> _steps(DateTime from, DateTime to) async {
    try {
      await _configure();
      return await _health.getTotalStepsInInterval(from, to);
    } catch (e) {
      debugPrint('Health steps failed: $e');
      return null;
    }
  }

  Future<HealthDay?> _read(LocalDate d) async {
    try {
      await _configure();
      final start = d.toDateTime();
      final end = d.addDays(1).toDateTime();
      final steps = await _health.getTotalStepsInInterval(start, end) ?? 0;
      // Statistics queries merge overlapping sources (watch + phone), so
      // distance and energy are not double counted.
      final totals = await _health.getHealthIntervalDataFromTypes(
        types: [
          HealthDataType.DISTANCE_WALKING_RUNNING,
          HealthDataType.ACTIVE_ENERGY_BURNED,
        ],
        startDate: start,
        endDate: end,
        interval: end.difference(start).inSeconds,
      );
      final points = await _health.getHealthDataFromTypes(
        types: [HealthDataType.WORKOUT, HealthDataType.WEIGHT],
        startTime: start,
        endTime: end,
      );
      return summarise(steps, [...totals, ...points]);
    } catch (e) {
      debugPrint('Health read failed: $e');
      return null;
    }
  }
}

/// The latest possible weight of each game day. Public for tests.
Map<LocalDate, double> dailyWeights(List<HealthDataPoint> points) {
  final sorted = [...points]..sort((a, b) => a.dateTo.compareTo(b.dateTo));
  return {
    for (final p in sorted)
      if (p.value case final NumericHealthValue v)
        if (v.numericValue >= minWeightKg && v.numericValue <= maxWeightKg)
          gameDay(p.dateTo): v.numericValue.toDouble(),
  };
}

/// Folds raw HealthKit samples into one [HealthDay]. Public for tests.
HealthDay summarise(int steps, List<HealthDataPoint> points) {
  var meters = 0.0;
  var kcal = 0.0;
  final workouts = <({String type, int minutes})>[];
  HealthDataPoint? weight;
  for (final p in points) {
    final v = p.value;
    switch (p.type) {
      case HealthDataType.DISTANCE_WALKING_RUNNING:
        if (v is NumericHealthValue) meters += v.numericValue.toDouble();
      case HealthDataType.ACTIVE_ENERGY_BURNED:
        if (v is NumericHealthValue) kcal += v.numericValue.toDouble();
      case HealthDataType.WORKOUT:
        if (v is WorkoutHealthValue) {
          workouts.add((
            type: v.workoutActivityType.name.toLowerCase(),
            minutes: p.dateTo.difference(p.dateFrom).inMinutes,
          ));
        }
      case HealthDataType.WEIGHT:
        if (v is NumericHealthValue &&
            (weight == null || p.dateTo.isAfter(weight.dateTo))) {
          weight = p;
        }
      default:
    }
  }
  final w = weight?.value;
  return HealthDay(
    steps: steps,
    distanceKm: meters / 1000,
    activeKcal: kcal.round(),
    workouts: workouts,
    weightKg: w is NumericHealthValue ? w.numericValue.toDouble() : null,
  );
}

/// The right source for this platform.
HealthSource platformHealthSource() =>
    Platform.isIOS ? AppleHealthSource() : const NoHealthSource();
