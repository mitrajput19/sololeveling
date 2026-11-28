import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';

/// Double progression: add a rep (or 5 s) when every target set is met and the
/// final AMRAP set beats target by 3; promote a step after two consecutive
/// sessions with the final set at the ceiling.
LadderPosition advance(
  LadderPosition pos,
  Ladder ladder, {
  required int finalSetAmrap,
  required List<int> loggedPerSet,
}) {
  final target = pos.reps;
  if (loggedPerSet.any((r) => r < target)) {
    return pos.copyWith(hitStreak: 0);
  }
  final timed = ladder.timedAt(pos.step);
  final ceil = timed ? secondsCeil : repCeilFor(ladder.equipmentAt(pos.step));
  final inc = timed ? 5 : 1;
  final floor = timed ? secondsFloor : repFloor;
  final nextTimed = ladder.timedAt(pos.step + 1);

  var reps = pos.reps;
  if (finalSetAmrap >= target + 3) {
    reps = (reps + inc).clamp(floor, ceil);
  }
  final streak = finalSetAmrap >= ceil ? pos.hitStreak + 1 : 0;
  final isLast = pos.step >= ladder.steps.length - 1;
  if (streak >= 2 && !isLast) {
    return LadderPosition(
      step: pos.step + 1,
      reps: nextTimed ? secondsFloor : repFloor,
      hitStreak: 0,
    );
  }
  return LadderPosition(
    step: pos.step,
    reps: reps,
    hitStreak: streak > 2 ? 2 : streak,
  );
}
