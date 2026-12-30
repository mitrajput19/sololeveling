import 'package:arise/core/local_date.dart';

/// The Player's fat-loss goal date.
const fatLossGoalDate = LocalDate(2027, 2, 1);

const minWaistCm = 40.0, maxWaistCm = 200.0;
const minWeightKg = 30.0, maxWeightKg = 300.0;

/// Weekly waist (at the navel) and weight measurement.
class BodyCheck {
  const BodyCheck({
    required this.date,
    required this.waistCm,
    required this.weightKg,
    this.bellyVisible,
  });

  factory BodyCheck.fromJson(Map<String, dynamic> j) => BodyCheck(
    date: LocalDate.parse(j['date'] as String),
    waistCm: (j['waistCm'] as num).toDouble(),
    weightKg: (j['weightKg'] as num).toDouble(),
    bellyVisible: j['bellyVisible'] as bool?,
  );

  final LocalDate date;
  final double waistCm;
  final double weightKg;

  /// The Player's answer to "Is belly fat still visible?", if given.
  final bool? bellyVisible;

  Map<String, dynamic> toJson() => {
    'date': date.toKey(),
    'waistCm': waistCm,
    'weightKg': weightKg,
    if (bellyVisible != null) 'bellyVisible': bellyVisible,
  };

  @override
  bool operator ==(Object other) =>
      other is BodyCheck &&
      other.date == date &&
      other.waistCm == waistCm &&
      other.weightKg == weightKg &&
      other.bellyVisible == bellyVisible;

  @override
  int get hashCode => Object.hash(date, waistCm, weightKg, bellyVisible);
}

/// A weight on its own, on any day. Never changes the calorie target; only
/// the weekly check does.
class WeighIn {
  const WeighIn({required this.date, required this.weightKg, this.at});

  factory WeighIn.fromJson(Map<String, dynamic> j) => WeighIn(
    date: LocalDate.parse(j['date'] as String),
    weightKg: (j['weightKg'] as num).toDouble(),
    at: DateTime.tryParse('${j['at']}'),
  );

  final LocalDate date;
  final double weightKg;

  /// When it was measured, if known. Not part of equality.
  final DateTime? at;

  Map<String, dynamic> toJson() => {
    'date': date.toKey(),
    'weightKg': weightKg,
    if (at != null) 'at': at!.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is WeighIn && other.date == date && other.weightKg == weightKg;

  @override
  int get hashCode => Object.hash(date, weightKg);
}

/// True when no check exists or the latest is a week old.
bool bodyCheckDue(List<BodyCheck> checks, LocalDate today) {
  if (checks.isEmpty) return true;
  var last = checks.first.date;
  for (final c in checks) {
    if (c.date.compareTo(last) > 0) last = c.date;
  }
  return last.daysUntil(today) >= 7;
}

/// Latest weight in kg, or null before the first body check.
double? latestWeightKg(List<BodyCheck> checks) {
  if (checks.isEmpty) return null;
  var last = checks.first;
  for (final c in checks) {
    if (c.date.compareTo(last.date) >= 0) last = c;
  }
  return last.weightKg;
}

/// Weight known on [date]: the latest check on or before it.
double? weightOn(List<BodyCheck> checks, LocalDate date) => latestWeightKg([
  for (final c in checks)
    if (c.date.compareTo(date) <= 0) c,
]);

/// The day's diet check-in: three yes/no items.
class DietCheck {
  const DietCheck({
    this.protein = false,
    this.noSugar = false,
    this.window = false,
  });

  factory DietCheck.fromJson(Map<String, dynamic> j) => DietCheck(
    protein: (j['protein'] as bool?) ?? false,
    noSugar: (j['noSugar'] as bool?) ?? false,
    window: (j['window'] as bool?) ?? false,
  );

  final bool protein;
  final bool noSugar;
  final bool window;

  int get yesCount => [protein, noSugar, window].where((b) => b).length;

  DietCheck copyWith({bool? protein, bool? noSugar, bool? window}) => DietCheck(
    protein: protein ?? this.protein,
    noSugar: noSugar ?? this.noSugar,
    window: window ?? this.window,
  );

  Map<String, dynamic> toJson() => {
    'protein': protein,
    'noSugar': noSugar,
    'window': window,
  };

  @override
  bool operator ==(Object other) =>
      other is DietCheck &&
      other.protein == protein &&
      other.noSugar == noSugar &&
      other.window == window;

  @override
  int get hashCode => Object.hash(protein, noSugar, window);
}

/// One drink of water: which container and how much.
class WaterEntry {
  const WaterEntry({
    required this.container,
    required this.ml,
    required this.at,
  });

  factory WaterEntry.fromJson(Map<String, dynamic> j) => WaterEntry(
    container: j['container'] as String,
    ml: (j['ml'] as num).toInt(),
    at: DateTime.parse(j['at'] as String),
  );

  final String container;
  final int ml;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'container': container,
    'ml': ml,
    'at': at.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is WaterEntry &&
      other.container == container &&
      other.ml == ml &&
      other.at == at;

  @override
  int get hashCode => Object.hash(container, ml, at);
}

/// A drinking vessel the Player taps to log water.
class WaterContainer {
  const WaterContainer(this.name, this.ml);

  factory WaterContainer.fromJson(Map<String, dynamic> j) =>
      WaterContainer(j['name'] as String, (j['ml'] as num).toInt());

  final String name;
  final int ml;

  Map<String, dynamic> toJson() => {'name': name, 'ml': ml};

  @override
  bool operator ==(Object other) =>
      other is WaterContainer && other.name == name && other.ml == ml;

  @override
  int get hashCode => Object.hash(name, ml);
}

const defaultWaterContainers = [
  WaterContainer('Office bottle', 750),
  WaterContainer('Home glass', 300),
];

int waterTotalMl(List<WaterEntry> water) => water.fold(0, (a, e) => a + e.ml);

/// 35 ml per kg, rounded to 250 ml and clamped to 2.5-4 L; +0.5 L on days
/// the Daily Quest is cleared. Unknown weight: 3 L.
int waterTargetMl({required double? weightKg, required bool questCleared}) {
  final base = weightKg == null
      ? 3000
      : ((weightKg * 35 / 250).round() * 250).clamp(2500, 4000);
  return base + (questCleared ? 500 : 0);
}

/// 1.6 g of protein per kg of bodyweight.
int proteinTargetG(double weightKg) => (weightKg * 1.6).round();

/// The container closest to [ml].
WaterContainer nearestContainer(List<WaterContainer> all, int ml) =>
    all.reduce((a, b) => (b.ml - ml).abs() < (a.ml - ml).abs() ? b : a);

/// Reminder times (hours) for the water nudges.
const waterReminderHours = [10, 13, 16, 19];

/// Fraction of the 07:00-22:00 drinking day elapsed at [at]. Before 01:00 it
/// is still the day before, so all of it.
double waterDayFraction(DateTime at) {
  if (at.hour < 1) return 1;
  final h = at.hour + at.minute / 60;
  return ((h - 7) / 15).clamp(0.0, 1.0);
}

/// Being this far behind still counts as on pace.
const waterPaceSlackMl = 150;

/// How far [loggedMl] is behind an even day of drinking; 0 when on pace, null
/// before the drinking day starts.
int? waterBehindMl({
  required int loggedMl,
  required int targetMl,
  required DateTime at,
}) {
  if (at.hour >= 1 && at.hour < 7) return null;
  final gap = (targetMl * waterDayFraction(at)).round() - loggedMl;
  return gap <= waterPaceSlackMl ? 0 : gap;
}

/// Reminder times on [today] still ahead of [now] where the Player would be
/// behind pace, judged on what is logged at scheduling time.
List<DateTime> waterReminderTimes({
  required LocalDate today,
  required DateTime now,
  required int loggedMl,
  required int targetMl,
}) {
  final out = <DateTime>[];
  for (final h in waterReminderHours) {
    final at = DateTime(today.year, today.month, today.day, h);
    if (!at.isAfter(now)) continue;
    final behind =
        waterBehindMl(loggedMl: loggedMl, targetMl: targetMl, at: at) ?? 0;
    if (behind == 0) continue;
    out.add(at);
  }
  return out;
}
