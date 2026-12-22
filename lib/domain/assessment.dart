import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';

/// What a Hunter must reach, in one assessment, to hold a rank.
class RankStandard {
  const RankStandard({
    required this.pushUps,
    required this.gobletSquats,
    required this.burpees3min,
    required this.sen,
  });

  final int pushUps, gobletSquats, burpees3min;

  /// Share of the last 14 days that were cleared or excused (0..1).
  final double sen;
}

/// Standards keyed by the rank being earned. One table: edit values here.
const Map<Rank, RankStandard> rankStandards = {
  Rank.d: RankStandard(
    pushUps: 15,
    gobletSquats: 20,
    burpees3min: 30,
    sen: .70,
  ),
  Rank.c: RankStandard(
    pushUps: 25,
    gobletSquats: 30,
    burpees3min: 40,
    sen: .80,
  ),
  Rank.b: RankStandard(
    pushUps: 35,
    gobletSquats: 40,
    burpees3min: 50,
    sen: .85,
  ),
  Rank.a: RankStandard(
    pushUps: 45,
    gobletSquats: 50,
    burpees3min: 60,
    sen: .90,
  ),
  Rank.s: RankStandard(
    pushUps: 55,
    gobletSquats: 60,
    burpees3min: 70,
    sen: .90,
  ),
  Rank.national: RankStandard(
    pushUps: 65,
    gobletSquats: 70,
    burpees3min: 80,
    sen: .95,
  ),
  Rank.monarch: RankStandard(
    pushUps: 75,
    gobletSquats: 80,
    burpees3min: 90,
    sen: .95,
  ),
};

/// Days between assessments; shortened after a failed one.
const int assessmentIntervalDays = 14;
const int assessmentRetryDays = 7;
const int senWindowDays = 14;

class AssessmentResult {
  const AssessmentResult({
    required this.date,
    required this.pushUps,
    this.kneePushUps,
    required this.gobletSquats,
    required this.burpees3min,
    required this.sen,
    this.waistCm,
    this.avgSteps,
    required this.rankAfter,
    required this.passed,
  });

  factory AssessmentResult.fromJson(Map<String, dynamic> j) => AssessmentResult(
    date: LocalDate.parse(j['date'] as String),
    pushUps: (j['pushUps'] as num).toInt(),
    kneePushUps: (j['kneePushUps'] as num?)?.toInt(),
    gobletSquats: (j['gobletSquats'] as num).toInt(),
    burpees3min: (j['burpees3min'] as num).toInt(),
    sen: (j['sen'] as num).toDouble(),
    waistCm: (j['waistCm'] as num?)?.toDouble(),
    avgSteps: (j['avgSteps'] as num?)?.toInt(),
    rankAfter: _rankAfter(j['rankAfter']),
    passed: (j['passed'] as bool?) ?? _rankAfter(j['rankAfter']) != Rank.e,
  );

  static Rank _rankAfter(Object? v) => Rank.values.firstWhere(
    (r) => r.name == v,
    orElse: () => throw FormatException('Unknown rank', v),
  );

  final LocalDate date;
  final int pushUps;
  final int? kneePushUps;
  final int gobletSquats;
  final int burpees3min;
  final double sen;
  final double? waistCm;
  final int? avgSteps;

  /// Rank went up in this assessment (or already at the top rank).
  final bool passed;
  final Rank rankAfter;

  Map<String, dynamic> toJson() => {
    'date': date.toKey(),
    'pushUps': pushUps,
    'kneePushUps': kneePushUps,
    'gobletSquats': gobletSquats,
    'burpees3min': burpees3min,
    'sen': sen,
    'waistCm': waistCm,
    'avgSteps': avgSteps,
    'rankAfter': rankAfter.name,
    'passed': passed,
  };

  @override
  bool operator ==(Object other) =>
      other is AssessmentResult &&
      other.date == date &&
      other.pushUps == pushUps &&
      other.kneePushUps == kneePushUps &&
      other.gobletSquats == gobletSquats &&
      other.burpees3min == burpees3min &&
      other.sen == sen &&
      other.waistCm == waistCm &&
      other.avgSteps == avgSteps &&
      other.rankAfter == rankAfter &&
      other.passed == passed;

  @override
  int get hashCode => Object.hash(
    date,
    pushUps,
    kneePushUps,
    gobletSquats,
    burpees3min,
    sen,
    waistCm,
    avgSteps,
    rankAfter,
    passed,
  );
}

/// A set timed by a countdown whose result is a rep count (e.g. burpees in
/// 3 minutes): count down [ExerciseSet.targetSeconds], then ask for reps.
bool isTimedCount(ExerciseSet s) =>
    s.targetSeconds != null && s.amrap && s.targetReps == null;

const int assessmentBurpeeSeconds = 180;

/// The fixed test set: max push-ups, max goblet squat (25 lb), burpees in
/// 3 minutes (logged as a rep count). No core work.
QuestPlan buildAssessment(ExerciseLibrary lib) {
  final draft = QuestPlan(
    kind: QuestKind.assessment,
    focus: Focus.push,
    sets: [
      ExerciseSet(exerciseId: lib.byId('push_up').id, amrap: true),
      ExerciseSet(exerciseId: lib.byId('goblet_squat_25lb').id, amrap: true),
      ExerciseSet(
        exerciseId: lib.byId('burpees').id,
        targetSeconds: assessmentBurpeeSeconds,
        amrap: true,
      ),
    ],
    estimatedMinutes: 0,
  );
  return draft.copyWith(estimatedMinutes: estimateMinutes(draft));
}

int _best(QuestPlan q, String id) {
  var v = 0;
  for (final s in q.sets) {
    if (s.exerciseId != id) continue;
    final x = s.loggedReps ?? 0;
    if (x > v) v = x;
  }
  return v;
}

AssessmentResult scoreAssessment(
  QuestPlan done, {
  required LocalDate date,
  required double sen,
  double? waistCm,
  int? avgSteps,
  required Rank current,
}) {
  final push = _best(done, 'push_up');
  final goblet = _best(done, 'goblet_squat_25lb');
  final burpees = _best(done, 'burpees');
  final hasKnee = done.sets.any(
    (s) => s.exerciseId == 'knee_push_up' && s.loggedReps != null,
  );
  final after = promotedRank(
    current,
    pushUps: push,
    gobletSquats: goblet,
    burpees3min: burpees,
    sen: sen,
  );
  return AssessmentResult(
    date: date,
    pushUps: push,
    kneePushUps: hasKnee ? _best(done, 'knee_push_up') : null,
    gobletSquats: goblet,
    burpees3min: burpees,
    sen: sen,
    waistCm: waistCm,
    avgSteps: avgSteps,
    rankAfter: after,
    passed: after.index > current.index || current == Rank.monarch,
  );
}

/// Highest rank whose standard is fully met; never below [current].
Rank promotedRank(
  Rank current, {
  required int pushUps,
  required int gobletSquats,
  required int burpees3min,
  required double sen,
}) {
  var best = current;
  for (final r in Rank.values) {
    final s = rankStandards[r];
    if (s == null || r.index <= best.index) continue;
    if (pushUps >= s.pushUps &&
        gobletSquats >= s.gobletSquats &&
        burpees3min >= s.burpees3min &&
        sen >= s.sen) {
      best = r;
    }
  }
  return best;
}

/// Next assessment date: none yet → today; after a promotion (or at the top
/// rank) +14 days; after a failed one +7.
LocalDate nextAssessmentDue(List<AssessmentResult> history, LocalDate today) {
  if (history.isEmpty) return today;
  final last = history.reduce((a, b) => b.date.compareTo(a.date) >= 0 ? b : a);
  return last.date.addDays(
    last.passed ? assessmentIntervalDays : assessmentRetryDays,
  );
}

/// Share of the last closed days (up to 14, none before [createdAt], today
/// excluded) that were cleared or excused. 0 when there are none.
double senScore(
  Map<LocalDate, DayRecord> days, {
  required LocalDate today,
  required LocalDate createdAt,
}) {
  final floor = today.addDays(-senWindowDays);
  final start = createdAt.compareTo(floor) > 0 ? createdAt : floor;
  final n = start.daysUntil(today);
  if (n <= 0) return 0;
  var good = 0;
  for (var i = 0; i < n; i++) {
    final o = days[start.addDays(i)]?.outcome;
    if (isClearedOutcome(o) || o == DayOutcome.excused) good++;
  }
  return good / n;
}

/// The strength/agility test furthest (in %) from the next rank's standard.
/// [test] is 'pushUps' | 'gobletSquats' | 'burpees3min'. Ties go to push-ups,
/// then goblet squat, then burpees. Null at the top rank.
({String test, int current, int target})? weakestLink(
  AssessmentResult last,
  Rank current,
) {
  final idx = current.index + 1;
  if (idx >= Rank.values.length) return null;
  final std = rankStandards[Rank.values[idx]];
  if (std == null) return null;
  final tests = <({String test, int current, int target})>[
    (test: 'pushUps', current: last.pushUps, target: std.pushUps),
    (
      test: 'gobletSquats',
      current: last.gobletSquats,
      target: std.gobletSquats,
    ),
    (test: 'burpees3min', current: last.burpees3min, target: std.burpees3min),
  ];
  double gap(({String test, int current, int target}) t) =>
      (t.target - t.current) / t.target;
  var worst = tests.first;
  for (final t in tests.skip(1)) {
    if (gap(t) > gap(worst)) worst = t;
  }
  return worst;
}
