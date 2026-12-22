import 'package:arise/core/local_date.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/wellness.dart';

/// Notification slots the System may rewrite for today.
const directiveWarningKeys = [
  'questArrived',
  'warning2h',
  'emergency',
  'warningPenalty',
  'finalWarning',
];

// Hard bounds. Whatever the AI says, the code has the final word.
const double minRepScale = 0.8;
const double maxRepScale = 1.25;
const int maxExtraFinisherRounds = 2;
const int minPenaltyRounds = 4;
const int maxPenaltyRounds = 6;
const int maxSystemTextLength = 220;

/// The AI System's orders for one day, already clamped to safe bounds.
class SystemDirective {
  const SystemDirective({
    this.brief,
    this.repScale = 1.0,
    this.extraFinisherRounds = 0,
    this.penaltyRounds = minPenaltyRounds,
    this.warnings = const {},
    this.verdict,
  });

  /// Parses a raw (untrusted) AI response, clamping every field.
  factory SystemDirective.fromJson(Map<String, dynamic> j) {
    String? text(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      if (t.isEmpty) return null;
      return t.length > maxSystemTextLength
          ? t.substring(0, maxSystemTextLength)
          : t;
    }

    final rawWarnings = j['warnings'];
    final warnings = <String, String>{};
    if (rawWarnings is Map) {
      for (final k in directiveWarningKeys) {
        final t = text(rawWarnings[k]);
        if (t != null) warnings[k] = t;
      }
    }
    int? asInt(Object? v) => v is num && v.isFinite ? v.round() : null;
    final rawScale = j['repScale'];
    final scale = rawScale is num ? rawScale.toDouble() : 1.0;
    return SystemDirective(
      brief: text(j['brief']),
      repScale: scale.isFinite ? scale.clamp(minRepScale, maxRepScale) : 1.0,
      extraFinisherRounds: (asInt(j['extraFinisherRounds']) ?? 0).clamp(
        0,
        maxExtraFinisherRounds,
      ),
      penaltyRounds: (asInt(j['penaltyRounds']) ?? minPenaltyRounds).clamp(
        minPenaltyRounds,
        maxPenaltyRounds,
      ),
      warnings: warnings,
      verdict: text(j['verdict']),
    );
  }

  final String? brief;
  final double repScale;
  final int extraFinisherRounds;
  final int penaltyRounds;
  final Map<String, String> warnings;

  /// Cold judgement written after today's quest was finished.
  final String? verdict;

  SystemDirective withVerdict(String? v) => SystemDirective(
    brief: brief,
    repScale: repScale,
    extraFinisherRounds: extraFinisherRounds,
    penaltyRounds: penaltyRounds,
    warnings: warnings,
    verdict: v,
  );

  Map<String, dynamic> toJson() => {
    'brief': brief,
    'repScale': repScale,
    'extraFinisherRounds': extraFinisherRounds,
    'penaltyRounds': penaltyRounds,
    'warnings': warnings,
    'verdict': verdict,
  };

  @override
  bool operator ==(Object other) =>
      other is SystemDirective &&
      other.brief == brief &&
      other.repScale == repScale &&
      other.extraFinisherRounds == extraFinisherRounds &&
      other.penaltyRounds == penaltyRounds &&
      other.verdict == verdict &&
      other.warnings.length == warnings.length &&
      warnings.entries.every((e) => other.warnings[e.key] == e.value);

  @override
  int get hashCode => Object.hash(
    brief,
    repScale,
    extraFinisherRounds,
    penaltyRounds,
    verdict,
    Object.hashAllUnordered(warnings.entries.map((e) => '${e.key}=${e.value}')),
  );
}

QuestPlan _withEstimate(QuestPlan q) =>
    q.copyWith(estimatedMinutes: estimateMinutes(q));

/// Applies the directive to today's normal quest. Returns [base] unchanged
/// when the quest is not adjustable or the result would break the time cap.
QuestPlan applyDirectiveToQuest(
  QuestPlan base,
  SystemDirective d,
  ExerciseLibrary lib,
) {
  if (base.kind != QuestKind.normal || base.focus == Focus.recovery) {
    return base;
  }
  final conditioning = lib.ladder('conditioning').steps.toSet();
  bool isCond(ExerciseSet s) => conditioning.contains(s.exerciseId);

  int scale(int v, int floor) => (v * d.repScale).round().clamp(floor, 1 << 20);

  final scaled = [
    for (final s in base.sets)
      isCond(s)
          ? s
          : s.copyWith(
              targetReps: s.targetReps == null
                  ? null
                  : scale(s.targetReps!, repFloor ~/ 2),
              targetSeconds: s.targetSeconds == null
                  ? null
                  : scale(s.targetSeconds!, secondsFloor ~/ 2),
            ),
  ];
  final round = [
    for (final s in base.sets)
      if (isCond(s)) s,
  ];

  for (var extra = d.extraFinisherRounds; extra >= 0; extra--) {
    final plan = _withEstimate(
      base.copyWith(
        sets: [
          ...scaled,
          for (var i = 0; i < extra && round.isNotEmpty; i++) round.first,
        ],
      ),
    );
    if (plan.estimatedMinutes <= maxQuestMinutes) return plan;
  }
  return base;
}

/// Rebuilds the penalty circuit with the directive's round count.
QuestPlan applyDirectiveToPenalty(QuestPlan base, SystemDirective d) {
  if (base.kind != QuestKind.penalty || base.sets.length < 3) return base;
  final round = base.sets.take(3).toList();
  return _withEstimate(
    base.copyWith(sets: [for (var r = 0; r < d.penaltyRounds; r++) ...round]),
  );
}

/// Compact, factual summary of the Player for the AI. No personal data.
Map<String, dynamic> brainContext({
  required PlayerState player,
  required Map<LocalDate, DayRecord> days,
  required LocalDate today,
  required QuestPlan? todaysQuest,
  required bool penaltyOwed,
  ExerciseLibrary? lib,
}) {
  String setName(ExerciseSet s) =>
      lib != null ? exerciseName(s, lib) : (s.name ?? s.exerciseId);

  List<Map<String, dynamic>> setsOf(QuestPlan? q) => [
    if (q != null)
      for (final s in q.sets)
        {
          'name': setName(s),
          'target': s.targetReps ?? s.targetSeconds,
          'logged': s.loggedReps ?? s.loggedSeconds,
          if (s.durationSeconds != null) 'seconds': s.durationSeconds,
          if (s.restTakenSeconds != null) 'rest': s.restTakenSeconds,
        },
  ];

  double completion(QuestPlan? q) {
    if (q == null || q.sets.isEmpty) return 0;
    return q.sets.where((s) => s.done).length / q.sets.length;
  }

  final history = <Map<String, dynamic>>[];
  for (var i = 14; i >= 1; i--) {
    final date = today.addDays(-i);
    final d = days[date];
    history.add({
      'date': date.toKey(),
      'result': d?.outcome?.name ?? 'missed',
      if (d?.quest != null) 'questKind': d!.quest!.kind.name,
      if (d?.quest != null) 'setsDonePct': (completion(d!.quest) * 100).round(),
      if (d?.penaltyQuest != null) 'penaltyCleared': d!.penaltyCleared,
      if (i <= 7 && d?.quest != null) 'sets': setsOf(d!.quest),
      if (i <= 7 && d?.diet != null) 'diet': d!.diet!.toJson(),
      if (i <= 7 && d != null && d.water.isNotEmpty)
        'waterMl': waterTotalMl(d.water),
    });
  }
  final nextRankIdx = player.rank.index + 1;
  final nextRank = nextRankIdx < Rank.values.length
      ? Rank.values[nextRankIdx]
      : null;
  final nextStd = nextRank == null ? null : rankStandards[nextRank];
  final lastAssessment = player.assessments.isEmpty
      ? null
      : player.assessments.reduce(
          (a, b) => b.date.compareTo(a.date) >= 0 ? b : a,
        );
  final weakest = lastAssessment == null
      ? null
      : weakestLink(lastAssessment, player.rank);
  var missedLast7 = 0;
  for (final h in history.skip(7)) {
    if (h['result'] == 'missed') missedLast7++;
  }
  return {
    'today': today.toKey(),
    'level': levelForXp(player.totalXp),
    'rank': player.rank.name,
    'streak': player.streak,
    'totalClears': player.totalClears,
    'status': player.todayStatus.name,
    'penaltyOwed': penaltyOwed,
    'missedLast7Days': missedLast7,
    'goal': {
      'type': 'fatLoss',
      'by': fatLossGoalDate.toKey(),
      'daysLeft': today.daysUntil(fatLossGoalDate),
    },
    'bodyChecks': [
      for (final b in player.bodyChecks.reversed.take(8).toList().reversed)
        {'date': b.date.toKey(), 'waistCm': b.waistCm, 'weightKg': b.weightKg},
    ],
    'ladders': {
      for (final e in player.ladders.entries)
        e.key: {'step': e.value.step, 'reps': e.value.reps},
    },
    if (todaysQuest != null)
      'todaysQuest': {
        'focus': todaysQuest.focus.name,
        'minutes': todaysQuest.estimatedMinutes,
        'sets': [
          for (final s in todaysQuest.sets)
            {
              'exercise': s.exerciseId,
              if (s.targetReps != null) 'reps': s.targetReps,
              if (s.targetSeconds != null) 'seconds': s.targetSeconds,
              if (s.loggedReps != null) 'loggedReps': s.loggedReps,
              if (s.loggedSeconds != null) 'loggedSeconds': s.loggedSeconds,
            },
        ],
      },
    'exercises': [
      for (final r
          in (player.records.values.toList()
                ..sort((a, b) => b.lastDate.compareTo(a.lastDate)))
              .take(30))
        {
          'name': r.name,
          'unit': r.unit.name,
          'first': r.firstValue,
          'last': r.lastValue,
          'best': r.bestValue,
          'sessions': r.sessions,
          'recent': [for (final s in r.recent) s.toJson()],
        },
    ],
    'history': history,
    'assessments': [for (final a in player.assessments) a.toJson()],
    if (nextRank != null && nextStd != null)
      'nextRank': {
        'rank': nextRank.name,
        'pushUps': nextStd.pushUps,
        'gobletSquats': nextStd.gobletSquats,
        'burpees3min': nextStd.burpees3min,
        'sen': nextStd.sen,
      },
    if (weakest != null)
      'weakestLink': {
        'test': weakest.test,
        'current': weakest.current,
        'target': weakest.target,
      },
    'appeals': [
      for (var i = 30; i >= 0; i--)
        if (days[today.addDays(-i)]?.appeal case final a?)
          {
            'date': today.addDays(-i).toKey(),
            'text': a.text,
            'outcome': a.outcome.name,
          },
    ],
  };
}
