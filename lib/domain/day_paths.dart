import 'package:arise/core/local_date.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';

/// Tired, walk and appeal-reduced days share this cap per rolling 7 days.
const int maxReducedPerWeek = 2;

/// Tired button opens at this hour (17:00).
const int tiredFromHour = 17;

/// Fallback morning block: first sets up to this many estimated minutes.
const int morningBlockMinutes = 15;

bool _isReduced(DayRecord d) =>
    d.path == DayPath.tired ||
    // A walk uses a slot only if it cleared the day.
    (d.path == DayPath.walk && d.outcome == DayOutcome.clearedFatigued) ||
    d.path == DayPath.reduced ||
    d.appeal?.outcome == AppealOutcome.reduced;

/// Reduced days (tired, walk, appeal reduced) in the 6 days before [today];
/// with today itself that is a rolling 7. Excludes today: callers check
/// today's own `path` separately. The single source for the shared cap.
int reducedPathsInLast7(Map<LocalDate, DayRecord> days, LocalDate today) {
  var n = 0;
  for (var i = 1; i <= 6; i++) {
    final d = days[today.addDays(-i)];
    if (d != null && _isReduced(d)) n++;
  }
  return n;
}

/// True while the Tired button may be used on [today] (cap only).
bool reducedAvailable(Map<LocalDate, DayRecord> days, LocalDate today) =>
    reducedPathsInLast7(days, today) < maxReducedPerWeek;

/// The next date the cap frees up, or null when it is not full.
LocalDate? reducedAvailableAgain(
  Map<LocalDate, DayRecord> days,
  LocalDate today,
) {
  if (reducedAvailable(days, today)) return null;
  final used = <LocalDate>[
    for (var i = 1; i <= 6; i++)
      if (days[today.addDays(-i)] case final d? when _isReduced(d))
        today.addDays(-i),
  ]..sort((a, b) => a.compareTo(b));
  // The oldest use leaves the window 7 days after it happened.
  final drop = used.length - maxReducedPerWeek;
  return used[drop].addDays(7);
}

/// True from 17:00 until the day closes at 01:00.
bool tiredWindowOpen(DateTime now) => now.hour >= tiredFromHour || now.hour < 1;

/// The late walk can be chosen from 21:30 until 22:30.
bool walkWindowOpen(DateTime now) =>
    (now.hour == 21 && now.minute >= 30) || (now.hour == 22 && now.minute < 30);

/// Plan-ahead ("Tomorrow is heavy") opens at 18:00 and closes with the day.
bool planAheadWindowOpen(DateTime now) => now.hour >= 18 || now.hour < 1;

/// Plan-aheads allowed per rolling 7 days.
const int maxHeavyPerWeek = 2;

/// The chat may offer a calorie target again a week after one was accepted,
/// so it cannot creep one step at a time.
bool chatTargetOpen(LocalDate? acceptedOn, LocalDate today) =>
    acceptedOn == null || acceptedOn.daysUntil(today) >= 7;

/// Default late-walk target when the System sets none.
const int defaultWalkSteps = 4000;
const int defaultWalkMinutes = 40;

/// Least minutes a manual walk log may claim.
const int minWalkMinutes = 30;

/// Plans already made for the 6 days before [target] (a rolling 7 with it).
int heavyPlansInLast7(List<LocalDate> plans, LocalDate target) => plans
    .where((d) => d.compareTo(target.addDays(-6)) >= 0 && d != target)
    .where((d) => d.compareTo(target) < 0)
    .length;

/// Indexes of the suggested morning block: sets marked `morning`, or else
/// the first sets up to [morningBlockMinutes] estimated minutes.
List<int> morningBlockIndexes(QuestPlan q) {
  final marked = [
    for (var i = 0; i < q.sets.length; i++)
      if (q.sets[i].morning) i,
  ];
  if (marked.isNotEmpty) return marked;
  final out = <int>[];
  for (var i = 0; i < q.sets.length; i++) {
    final trial = q.copyWith(sets: q.sets.sublist(0, i + 1));
    if (out.isNotEmpty && estimateMinutes(trial) > morningBlockMinutes) break;
    out.add(i);
  }
  return out;
}

/// Estimated minutes of the morning block.
int morningBlockMinutesOf(QuestPlan q) {
  final idx = morningBlockIndexes(q);
  if (idx.isEmpty) return 0;
  return estimateMinutes(q.copyWith(sets: [for (final i in idx) q.sets[i]]));
}

/// Share of sets done, 0..100.
int percentDone(QuestPlan q) => q.sets.isEmpty
    ? 0
    : (q.sets.where((s) => s.done).length * 100 ~/ q.sets.length);

/// Estimated minutes left: the undone sets, no warm-up when work has begun.
int minutesLeft(QuestPlan q) {
  final undone = [
    for (final s in q.sets)
      if (!s.done) s,
  ];
  if (undone.isEmpty) return 0;
  final m = estimateMinutes(q.copyWith(sets: undone));
  return q.sets.any((s) => s.done) ? (m - 2).clamp(1, m) : m;
}
