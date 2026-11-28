import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/quest_generator.dart';

class TrialThreshold {
  const TrialThreshold(
    this.pushReps,
    this.squats2min,
    this.plankSeconds, {
    this.archerPerSide = 0,
    this.elevatedPikeReps = 0,
    this.pistolPerLeg = 0,
    this.walkRunKm = 0,
  });

  final int pushReps;
  final int squats2min;
  final int plankSeconds;
  final int archerPerSide;
  final int elevatedPikeReps;
  final int pistolPerLeg;
  final double walkRunKm;
}

/// Thresholds keyed by the rank being earned. Push-ups must be full or harder
/// (knee push-ups count only for D).
const Map<Rank, TrialThreshold> trialThresholds = {
  Rank.d: TrialThreshold(10, 40, 45),
  Rank.c: TrialThreshold(15, 55, 75),
  Rank.b: TrialThreshold(25, 70, 120),
  Rank.a: TrialThreshold(35, 85, 150),
  Rank.s: TrialThreshold(45, 100, 180),
  Rank.national: TrialThreshold(
    50,
    110,
    210,
    archerPerSide: 5,
    elevatedPikeReps: 8,
  ),
  Rank.monarch: TrialThreshold(50, 120, 240, archerPerSide: 8),
};

/// Day-365 Monarch Trial (the 5 km may be done on a separate day within 7).
const monarchTrialThreshold = TrialThreshold(
  50,
  0,
  0,
  archerPerSide: 10,
  pistolPerLeg: 1,
  walkRunKm: 5,
);

const int _jobChangeBurpeeSeconds = 180;

QuestPlan _finish(QuestKind kind, Focus focus, List<ExerciseSet> sets) {
  final draft = QuestPlan(
    kind: kind,
    focus: focus,
    sets: sets,
    estimatedMinutes: 0,
  );
  return draft.copyWith(estimatedMinutes: estimateMinutes(draft));
}

QuestPlan buildTrial(Rank target, ExerciseLibrary lib) {
  final t = trialThresholds[target];
  if (t == null) throw ArgumentError('No trial for $target');
  final push = lib.byId(target == Rank.d ? 'knee_push_up' : 'push_up').id;
  return _finish(QuestKind.rankTrial, Focus.push, [
    ExerciseSet(exerciseId: push, targetReps: t.pushReps, amrap: true),
    ExerciseSet(
      exerciseId: lib.byId('bodyweight_squat').id,
      targetSeconds: 120,
      amrap: true,
    ),
    ExerciseSet(
      exerciseId: lib.byId('plank').id,
      targetSeconds: t.plankSeconds,
      amrap: true,
    ),
    if (t.archerPerSide > 0)
      ExerciseSet(
        exerciseId: lib.byId('archer_push_up').id,
        targetReps: t.archerPerSide * 2,
        amrap: true,
      ),
    if (t.elevatedPikeReps > 0)
      ExerciseSet(
        exerciseId: lib.byId('elevated_pike_push_up').id,
        targetReps: t.elevatedPikeReps,
        amrap: true,
      ),
  ]);
}

bool trialPassed(
  Rank target, {
  required int pushReps,
  required int squats,
  required int plankSeconds,
  int archerPerSide = 0,
  int elevatedPikeReps = 0,
}) {
  final t = trialThresholds[target];
  if (t == null) return false;
  return pushReps >= t.pushReps &&
      squats >= t.squats2min &&
      plankSeconds >= t.plankSeconds &&
      archerPerSide >= t.archerPerSide &&
      elevatedPikeReps >= t.elevatedPikeReps;
}

PlayerState applyTrialResult(
  PlayerState p,
  Rank target,
  bool passed,
  LocalDate today,
) {
  if (!passed) return p.copyWith(trialRetryAfter: today.addDays(3));
  return p.copyWith(
    rank: target,
    totalXp: p.totalXp + rewardXp(QuestKind.rankTrial, streak: p.streak),
    titles: {...p.titles, 'Rank ${target.name.toUpperCase()} Hunter'},
    trialRetryAfter: null,
  );
}

bool jobChangeUnlocked(PlayerState p) => p.totalClears >= 14 && !p.jobChangeDone;

QuestPlan buildJobChange(PlayerState p, Focus focus, ExerciseLibrary lib) {
  final f = focus == Focus.recovery ? Focus.push : focus;
  final base = buildQuest(QuestKind.normal, p, f, lib);
  final conditioning = lib.ladder('conditioning').steps.toSet();
  final burpees = lib.byId('burpees').id;

  // +1 set per distinct exercise, inserted after its last set.
  final sets = [...base.sets];
  final ids = <String>[];
  for (final s in base.sets) {
    if (!ids.contains(s.exerciseId)) ids.add(s.exerciseId);
  }
  for (final id in ids) {
    final last = sets.lastIndexWhere((s) => s.exerciseId == id);
    final first = sets.firstWhere((s) => s.exerciseId == id);
    sets.insert(last + 1, first.copyWith(amrap: false));
  }
  // The amrap flag belongs on the final set of each strength exercise.
  for (final id in ids.where((i) => !conditioning.contains(i))) {
    final last = sets.lastIndexWhere((s) => s.exerciseId == id);
    for (var i = 0; i < sets.length; i++) {
      if (sets[i].exerciseId == id) {
        sets[i] = sets[i].copyWith(amrap: i == last);
      }
    }
  }

  final finisher = ExerciseSet(
    exerciseId: burpees,
    targetSeconds: _jobChangeBurpeeSeconds,
    amrap: true,
  );
  final strength = [
    for (final id in ids)
      if (!conditioning.contains(id)) id,
  ];

  QuestPlan build() =>
      _finish(QuestKind.jobChange, f, [...sets, finisher]);

  var plan = build();
  while (plan.estimatedMinutes > maxQuestMinutes) {
    // Fewest sets from the last strength exercise that still has > 1.
    String? target;
    for (final id in strength.reversed) {
      if (sets.where((s) => s.exerciseId == id).length > 1) {
        target = id;
        break;
      }
    }
    if (target == null) break;
    sets.removeAt(sets.indexWhere((s) => s.exerciseId == target));
    plan = build();
  }
  return plan;
}

PlayerState applyJobChangeClear(PlayerState p) => p.copyWith(
  titles: {...p.titles, 'Job Change: Shadow Initiate'},
  jobChangeDone: true,
  totalXp: p.totalXp + rewardXp(QuestKind.jobChange, streak: p.streak),
);

bool monarchTrialUnlocked(PlayerState p, LocalDate today) {
  final programDay =
      LocalDate.fromDateTime(p.createdAt).daysUntil(today) + 1;
  return p.rank == Rank.monarch && programDay >= 365;
}

QuestPlan buildMonarchTrial(ExerciseLibrary lib) {
  const t = monarchTrialThreshold;
  return _finish(QuestKind.rankTrial, Focus.push, [
    ExerciseSet(
      exerciseId: lib.byId('push_up').id,
      targetReps: t.pushReps,
      amrap: true,
    ),
    ExerciseSet(
      exerciseId: lib.byId('archer_push_up').id,
      targetReps: t.archerPerSide * 2,
      amrap: true,
    ),
    ExerciseSet(
      exerciseId: lib.byId('pistol_squat').id,
      targetReps: t.pistolPerLeg * 2,
      amrap: true,
    ),
  ]);
}

bool monarchTrialPassed({
  required int pushReps,
  required int archerPerSide,
  required int pistolPerLeg,
  required double walkRunKm,
}) {
  const t = monarchTrialThreshold;
  return pushReps >= t.pushReps &&
      archerPerSide >= t.archerPerSide &&
      pistolPerLeg >= t.pistolPerLeg &&
      walkRunKm >= t.walkRunKm;
}

PlayerState applyMonarchTrialResult(
  PlayerState p,
  bool passed,
  LocalDate today,
) {
  if (!passed) return p.copyWith(trialRetryAfter: today.addDays(3));
  return p.copyWith(
    titles: {...p.titles, 'Monarch'},
    totalXp: p.totalXp + rewardXp(QuestKind.jobChange, streak: p.streak),
  );
}
