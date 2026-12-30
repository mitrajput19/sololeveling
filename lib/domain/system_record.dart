import 'package:arise/core/local_date.dart';
import 'package:arise/domain/body_trend.dart';
import 'package:arise/domain/burn.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/muscles.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart' show HealthDay;

/// Days in the summary every AI request carries, today included.
const recordDays = 14;

const maxLookups = 3;

/// Longer ranges get one line per day instead of full detail.
const _detailDays = 31;

/// One day in short. What is unknown is left out, never 0.
Map<String, dynamic> dayLine(
  LocalDate date,
  DayRecord? day, {
  required PlayerState player,
  HealthDay? health,
  bool isToday = false,
}) {
  final d = day ?? DayRecord(date: date, timeZone: '');
  final counted = d.meals.where((m) => m.counted).length;
  final weight = weightOn(player.bodyChecks, date);
  final worked = [
    d.quest,
    d.penaltyQuest,
    d.awakeningQuest,
    d.extraQuest,
  ].any((q) => loggedKcal(q, weightKg: weight) > 0);
  final burn = !(health?.moved ?? false) && !worked
      ? null
      : dayBurn(d, profile: player.profile, weightKg: weight, health: health);
  final target = targetOn(player, d);
  return {
    'date': date.toKey(),
    'training': d.outcome?.name ?? (isToday ? 'open' : 'missed'),
    if (counted > 0) 'eatenKcal': eatenKcal(d.meals),
    if (counted > 0) 'proteinG': eatenProteinG(d.meals),
    if (counted < d.meals.length) 'uncountedMeals': d.meals.length - counted,
    'targetKcal': ?target,
    if (burn != null) 'burnedKcal': burn.total,
    if (health != null && health.steps > 0) 'steps': health.steps,
    if (d.water.isNotEmpty) 'waterMl': waterTotalMl(d.water),
    if (d.diet != null) 'diet': d.diet!.toJson(),
    if (d.appeal != null) 'appeal': d.appeal!.outcome.name,
  };
}

List<Map<String, dynamic>> _dayLines(
  LocalDate from,
  LocalDate to,
  Map<LocalDate, DayRecord> days,
  PlayerState player,
  Map<LocalDate, HealthDay> health, {
  LocalDate? today,
}) {
  final start = gameDay(player.createdAt);
  return [
    for (var d = from; d.compareTo(to) <= 0; d = d.addDays(1))
      if (d.compareTo(start) >= 0 || days.containsKey(d))
        dayLine(
          d,
          days[d],
          player: player,
          health: health[d],
          isToday: d == today,
        ),
  ];
}

Map<String, dynamic> _muscles(MuscleWeek w) => {
  'window': 'last $muscleWindowDays days',
  'goalPerMuscle': w.goal,
  'perMuscle': {
    for (final m in Muscle.values)
      m.name: {
        'sets': w.sets[m],
        'missing': w.missing(m),
        'lastTrained': ?w.lastTrained[m]?.toKey(),
      },
  },
  'conditioningSets': w.conditioningSets,
};

double _round1(double v) => (v * 10).round() / 10;
double _round2(double v) => (v * 100).round() / 100;

/// Weights of the last 30 days, the trend the Body page draws, and the latest
/// answer about belly fat.
Map<String, dynamic> _body(
  PlayerState p,
  Map<LocalDate, double> health,
  LocalDate today,
) {
  final t = bodyTrend(p, health, today);
  final weights = [
    for (final e in mergedWeights(p, health).entries)
      if (e.key.daysUntil(today) case final ago when ago >= 0 && ago < 30)
        {'date': e.key.toKey(), 'kg': _round1(e.value.kg)},
  ];
  final belly = p.bodyChecks
      .where((c) => c.bellyVisible != null)
      .lastOrNull
      ?.bellyVisible;
  final average = t.averageKg, weekly = t.weeklyKg, ahead = t.forecastKg;
  final waist = t.weeklyWaistCm, waistAhead = t.forecastWaistCm;
  return {
    if (weights.isNotEmpty) 'weights': weights,
    if (average != null || weekly != null || waist != null)
      'bodyTrend': {
        if (average != null) 'averageKg': _round1(average),
        if (weekly != null) 'weeklyKg': _round2(weekly),
        if (ahead != null) 'forecastKg': _round1(ahead),
        if (waist != null) 'weeklyWaistCm': _round2(waist),
        if (waistAhead != null) 'forecastWaistCm': _round1(waistAhead),
        'daysLeft': t.daysLeft,
      },
    'bellyVisible': ?belly,
  };
}

/// What every AI request sees: [base] plus food, body and a line per day.
Map<String, dynamic> systemRecord({
  required Map<String, dynamic> base,
  required PlayerState player,
  required Map<LocalDate, DayRecord> days,
  required LocalDate today,
  required Map<LocalDate, HealthDay> health,
  MuscleWeek? muscles,
  Map<LocalDate, double> healthWeights = const {},
  int? waterBehind,
}) {
  final target = currentTarget(player, today);
  final weight = latestWeightKg(player.bodyChecks);
  final profile = player.profile;
  final suggestion = player.targetSuggestion;
  return {
    ...base,
    if (profile != null) 'profile': profile.toJson(),
    if (target != null && profile != null && weight != null)
      'calorieTarget': {
        'kcal': target,
        'lowestKcal': kcalFloor(profile, weight),
        'maintenanceKcal': maintenanceKcal(profile, weight),
        if (suggestion != null && !suggestion.answered)
          'waitingSuggestion': {
            'kcal': suggestion.kcal,
            'reason': suggestion.reason,
          },
      },
    'bodyChecks': [for (final b in player.bodyChecks) b.toJson()],
    ..._body(player, healthWeights, today),
    'waterBehindMl': ?waterBehind,
    if (muscles != null) 'muscles': _muscles(muscles),
    'daily': _dayLines(
      today.addDays(1 - recordDays),
      today,
      days,
      player,
      health,
      today: today,
    ),
  };
}

/// What the System can ask for from any past date.
enum RecordKind { training, meals, water, bodyChecks, health, appeals, chat }

class RecordLookup {
  const RecordLookup(this.kind, this.from, this.to);
  final RecordKind kind;
  final LocalDate from, to;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'from': from.toKey(),
    'to': to.toKey(),
  };
}

/// Answers look-ups; an entry may hold `error` instead of `data`.
typedef SystemLookup =
    Future<List<Map<String, dynamic>>> Function(List<RecordLookup> wanted);

LocalDate? _date(Object? v) {
  if (v is! String) return null;
  try {
    return LocalDate.parse(v);
  } catch (_) {
    return null;
  }
}

/// Reads the AI's (untrusted) look-up requests.
List<RecordLookup> parseLookups(Object? raw) {
  if (raw is! List) return const [];
  final out = <RecordLookup>[];
  for (final r in raw) {
    if (out.length == maxLookups) break;
    if (r is! Map) continue;
    final kind = RecordKind.values
        .where((k) => k.name == r['kind'])
        .firstOrNull;
    final a = _date(r['from']), b = _date(r['to']);
    if (kind == null || a == null || b == null) continue;
    out.add(
      a.compareTo(b) <= 0 ? RecordLookup(kind, a, b) : RecordLookup(kind, b, a),
    );
  }
  return out;
}

List<Map<String, dynamic>> _sets(QuestPlan? q) => [
  for (final s in q?.sets ?? const <ExerciseSet>[])
    {
      'name': s.name ?? s.exerciseId,
      'target': s.targetReps ?? s.targetSeconds,
      if (s.done) 'logged': s.loggedReps ?? s.loggedSeconds,
      'unit': s.targetSeconds != null && s.targetReps == null
          ? 'seconds'
          : 'reps',
    },
];

Map<String, dynamic> lookupResult(
  RecordLookup l,
  Map<LocalDate, DayRecord> days,
  PlayerState player, {
  Map<LocalDate, HealthDay> health = const {},
  LocalDate? today,
}) {
  bool inside(LocalDate d) =>
      d.compareTo(l.from) >= 0 && d.compareTo(l.to) <= 0;
  final range = [
    for (final d in days.values)
      if (inside(d.date)) d,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final List<Map<String, dynamic>> data;
  if (l.kind == RecordKind.bodyChecks) {
    data = [
      for (final b in player.bodyChecks)
        if (inside(b.date)) b.toJson(),
    ];
  } else if (l.kind == RecordKind.appeals) {
    data = [
      for (final d in range)
        if (d.appeal != null) {'date': d.date.toKey(), ...d.appeal!.toJson()},
    ];
  } else if (l.kind == RecordKind.chat) {
    data = [
      for (final d in range)
        if (d.chat.isNotEmpty)
          {
            'date': d.date.toKey(),
            'messages': [
              for (final m in d.chat)
                {'from': m.fromPlayer ? 'player' : 'system', 'text': m.text},
            ],
          },
    ];
  } else if (l.from.daysUntil(l.to) > _detailDays) {
    data = _dayLines(l.from, l.to, days, player, health, today: today);
  } else {
    data = switch (l.kind) {
      RecordKind.training => [
        for (final d in range)
          {
            'date': d.date.toKey(),
            'result': d.outcome?.name ?? (d.date == today ? 'open' : 'missed'),
            'sets': _sets(d.quest),
            if (d.penaltyQuest != null) 'penaltySets': _sets(d.penaltyQuest),
            if (d.extraQuest != null) 'extraSets': _sets(d.extraQuest),
          },
      ],
      RecordKind.meals => [
        for (final d in range)
          if (d.meals.isNotEmpty)
            {
              'date': d.date.toKey(),
              'targetKcal': ?targetOn(player, d),
              'meals': [
                for (final m in d.meals)
                  {
                    'text': m.text,
                    'at': m.at.toIso8601String(),
                    if (m.estimate != null) 'kcal': m.estimate!.kcal,
                    if (m.estimate != null) 'proteinG': m.estimate!.proteinG,
                  },
              ],
            },
      ],
      RecordKind.water => [
        for (final d in range)
          if (d.water.isNotEmpty)
            {
              'date': d.date.toKey(),
              'totalMl': waterTotalMl(d.water),
              'drinks': [for (final w in d.water) w.toJson()],
            },
      ],
      _ => [
        for (final e
            in health.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
          if (inside(e.key))
            if (e.value.toJson() case final h when h.isNotEmpty)
              {'date': e.key.toKey(), ...h},
      ],
    };
  }
  return {
    ...l.toJson(),
    'data': data,
    if (l.kind == RecordKind.bodyChecks)
      'weighIns': [
        for (final w in player.weighIns)
          if (inside(w.date)) w.toJson(),
      ],
  };
}
