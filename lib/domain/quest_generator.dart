import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart' show exerciseKey;

/// 7-day training rotation, advanced only via [PlayerState.rotationIndex].
const rotation = [
  Focus.push,
  Focus.legs,
  Focus.pull,
  Focus.push,
  Focus.legs,
  Focus.pull,
  Focus.recovery,
];

const int maxQuestMinutes = 35;
const int _warmUpSeconds = 120;
const int _restSeconds = 60;
const int _timedRestSeconds = 30;
const int _amrapRestSeconds = 90;
const int _secondsPerRep = 3;

/// Sessions per week each ladder appears in the rotation.
const Map<String, int> sessionsPerWeek = {
  'push': 2,
  'squat': 2,
  'hinge': 2,
  'pull': 2,
  'conditioning': 6,
  'shoulder': 4,
  'arms': 4,
};

const Map<Focus, List<String>> _composition = {
  // No direct core work by design: fat loss comes from conditioning and
  // diet, and compound moves train the trunk anyway.
  Focus.push: ['push', 'shoulder', 'arms', 'conditioning'],
  Focus.legs: ['squat', 'hinge', 'conditioning'],
  Focus.pull: ['pull', 'shoulder', 'arms', 'conditioning'],
};

const int _finisherRounds = 3;
const int _fatiguedMaxMinutes = 14;

Focus focusFor(
  PlayerState p,
  LocalDate today, {
  required bool recoveryThisWeek,
}) {
  if (today.weekday == DateTime.sunday && !recoveryThisWeek) {
    return Focus.recovery;
  }
  return rotation[p.rotationIndex % rotation.length];
}

/// Weekly sets per muscle family by rank (spec §9).
int weeklySetTarget(Rank r) => switch (r) {
  Rank.e => 6,
  Rank.d || Rank.c => 10,
  Rank.b => 14,
  _ => 17,
};

/// Rest after set [index]: its own `restSeconds`, else 90 s after an AMRAP,
/// 30 s after a timed set, 60 s otherwise; 0 after the last set.
int restAfter(QuestPlan q, int index) {
  if (index >= q.sets.length - 1) return 0;
  final s = q.sets[index];
  return s.restSeconds ??
      (s.amrap
          ? _amrapRestSeconds
          : s.targetSeconds != null
          ? _timedRestSeconds
          : _restSeconds);
}

/// Work time (reps × 3 s + seconds) + per-set rest between consecutive sets of
/// the same exercise + 2 min warm-up (recovery focus exempt). Rounded up.
int estimateMinutes(QuestPlan q) {
  var s = q.focus == Focus.recovery || q.kind == QuestKind.awakening
      ? 0
      : _warmUpSeconds;
  for (var i = 0; i < q.sets.length; i++) {
    final set = q.sets[i];
    s += (set.targetReps ?? 0) * _secondsPerRep + (set.targetSeconds ?? 0);
    if (i > 0 && q.sets[i - 1].exerciseId == set.exerciseId) {
      s += restAfter(q, i - 1);
    }
  }
  return (s / 60).ceil();
}

class _Block {
  _Block(
    this.ladderId,
    this.exerciseId,
    this.timed,
    this.target,
    this.sets, {
    this.strength = true,
  });
  final String ladderId, exerciseId;
  final bool timed;
  final int target;
  int sets;
  final bool strength;

  ExerciseSet make() => ExerciseSet(
    exerciseId: exerciseId,
    targetReps: timed ? null : target,
    targetSeconds: timed ? target : null,
  );
}

_Block _current(
  String ladderId,
  PlayerState p,
  ExerciseLibrary lib, {
  int sets = 1,
  bool atFloor = false,
}) {
  final ladder = lib.ladder(ladderId);
  final pos =
      p.ladders[ladderId] ??
      LadderPosition(
        step: ladderId == 'push' ? 2 : 0,
        reps: ladder.timedAt(ladderId == 'push' ? 2 : 0)
            ? secondsFloor
            : repFloor,
        hitStreak: 0,
      );
  final step = pos.step.clamp(0, ladder.steps.length - 1);
  final timed = ladder.timedAt(step);
  final target = atFloor ? (timed ? secondsFloor : repFloor) : pos.reps;
  return _Block(
    ladderId,
    ladder.steps[step],
    timed,
    target,
    sets,
    strength: ladderId != 'conditioning',
  );
}

/// Fewest distinct exercises a normal or Return of the Hunter day may have.
const int minDayExercises = 3;

const _padLadders = ['push', 'squat', 'pull', 'hinge', 'shoulder', 'arms'];

/// [plan] with floor-level sets from other ladders added, one set each,
/// until it holds [minDayExercises] distinct exercises.
QuestPlan padToFloor(
  QuestPlan plan,
  PlayerState p,
  ExerciseLibrary lib, {
  int min = minDayExercises,
}) {
  final have = {for (final s in plan.sets) exerciseKey(s.name ?? s.exerciseId)};
  if (have.length >= min) return plan;
  final sets = [...plan.sets];
  for (final l in _padLadders) {
    if (have.length >= min) break;
    final b = _current(l, p, lib, atFloor: true);
    if (!have.add(exerciseKey(b.exerciseId))) continue;
    sets.add(b.make());
  }
  final draft = plan.copyWith(sets: sets);
  return draft.copyWith(estimatedMinutes: estimateMinutes(draft));
}

QuestPlan _plan(QuestKind kind, Focus focus, List<ExerciseSet> sets) {
  final draft = QuestPlan(
    kind: kind,
    focus: focus,
    sets: sets,
    estimatedMinutes: 0,
  );
  return draft.copyWith(estimatedMinutes: estimateMinutes(draft));
}

/// Flattens blocks, applies "start tiny" ordering and amrap flags.
List<ExerciseSet> _flatten(List<_Block> blocks, Focus focus) {
  final sets = <ExerciseSet>[];
  for (final b in blocks) {
    for (var i = 0; i < b.sets; i++) {
      sets.add(b.make());
    }
  }
  for (final b in blocks.where((b) => b.strength)) {
    final last = sets.lastIndexWhere((s) => s.exerciseId == b.exerciseId);
    if (last > 0) sets[last] = sets[last].copyWith(amrap: true);
  }
  return sets;
}

int _rw(int n, bool recoveryWeek) =>
    recoveryWeek ? (n * 0.6).ceil().clamp(1, n) : n;

QuestPlan buildQuest(
  QuestKind kind,
  PlayerState p,
  Focus focus,
  ExerciseLibrary lib, {
  bool recoveryWeek = false,
}) {
  // Validate fixed-circuit ids at build time (throws on a bad id).
  final highKnees = lib.byId('high_knees').id;
  final burpees = lib.byId('burpees').id;
  final bwSquat = lib.byId('bodyweight_squat').id;
  switch (kind) {
    case QuestKind.awakening:
      // Morning burner: short sweaty circuit, no core work.
      final jacks = lib.byId('jumping_jacks').id;
      return _plan(kind, focus, [
        for (var r = 0; r < 2; r++) ...[
          ExerciseSet(exerciseId: jacks, targetSeconds: 30),
          ExerciseSet(exerciseId: highKnees, targetSeconds: 30),
          ExerciseSet(exerciseId: bwSquat, targetReps: 15),
        ],
      ]);
    case QuestKind.rankTrial:
    case QuestKind.jobChange:
      throw UnimplementedError('$kind is legacy and can no longer be built');
    case QuestKind.assessment:
      throw UnsupportedError('Use buildAssessment');
    case QuestKind.emergency:
      final push = _current('push', p, lib);
      final squat = _current('squat', p, lib);
      return _plan(kind, focus, [
        for (var r = 0; r < 3; r++) ...[
          ExerciseSet(exerciseId: push.exerciseId, targetReps: 8),
          ExerciseSet(exerciseId: squat.exerciseId, targetReps: 10),
          ExerciseSet(exerciseId: highKnees, targetSeconds: 20),
        ],
      ]);
    case QuestKind.penalty:
      return _plan(kind, focus, [
        for (var r = 0; r < 4; r++) ...[
          ExerciseSet(exerciseId: burpees, targetReps: 8),
          ExerciseSet(exerciseId: bwSquat, targetReps: 15),
          ExerciseSet(exerciseId: highKnees, targetSeconds: 30),
        ],
      ]);
    case QuestKind.normal:
    case QuestKind.fatigued:
    case QuestKind.returnOfHunter:
      break;
  }

  if (focus == Focus.recovery) {
    if (kind == QuestKind.fatigued) {
      return _plan(kind, focus, const [
        ExerciseSet(exerciseId: 'brisk_walk', targetSeconds: 600),
        ExerciseSet(exerciseId: 'mobility_flow', targetSeconds: 120),
      ]);
    }
    final main = p.rank.index < Rank.s.index
        ? 'brisk_walk'
        : p.rank == Rank.s
        ? 'interval_walk_run'
        : 'run';
    final plan = _plan(kind, focus, [
      ExerciseSet(exerciseId: main, targetSeconds: 1680),
      const ExerciseSet(exerciseId: 'mobility_flow', targetSeconds: 300),
    ]);
    return kind == QuestKind.returnOfHunter ? padToFloor(plan, p, lib) : plan;
  }

  final ladders = _composition[focus]!;

  if (kind == QuestKind.fatigued) {
    final cond = _current('conditioning', p, lib, sets: 3);
    final blocks = [
      _current(ladders[0], p, lib),
      _current(ladders[1], p, lib),
      cond,
    ];
    var mobility = 300;
    QuestPlan build() => _plan(kind, focus, [
      ..._flatten(blocks, Focus.legs), // keep order, no core move
      ExerciseSet(exerciseId: 'mobility_flow', targetSeconds: mobility),
    ]);
    var plan = build();
    // Cap at 14 min: fewer conditioning rounds, then shorter mobility.
    while (plan.estimatedMinutes > _fatiguedMaxMinutes) {
      if (cond.sets > 1) {
        cond.sets--;
      } else if (mobility > 60) {
        mobility -= 60;
      } else {
        break;
      }
      plan = build();
    }
    return plan;
  }

  if (kind == QuestKind.returnOfHunter) {
    final blocks = [
      for (final l in ladders) _current(l, p, lib, atFloor: true),
    ];
    return padToFloor(_plan(kind, focus, _flatten(blocks, focus)), p, lib);
  }

  // normal
  final target = weeklySetTarget(p.rank);
  final blocks = [
    for (final l in ladders)
      l == 'conditioning'
          ? _current(l, p, lib, sets: _rw(_finisherRounds, recoveryWeek))
          : _current(
              l,
              p,
              lib,
              sets: _rw(
                (target / sessionsPerWeek[l]!).ceil().clamp(1, 5),
                recoveryWeek,
              ),
            ),
  ];

  var plan = _plan(kind, focus, _flatten(blocks, focus));
  while (plan.estimatedMinutes > maxQuestMinutes) {
    // Trim from the last strength block (the legs finisher stays).
    final trimmable = blocks.where((b) => b.strength).toList();
    if (trimmable.isEmpty) break;
    final last = trimmable.last;
    if (last.sets > 1) {
      last.sets--;
    } else if (trimmable.length > 1) {
      blocks.remove(last);
    } else {
      final fin = blocks.where((b) => !b.strength).firstOrNull;
      if (fin == null || fin.sets <= 1) break;
      fin.sets--;
    }
    plan = _plan(kind, focus, _flatten(blocks, focus));
  }
  return plan;
}
