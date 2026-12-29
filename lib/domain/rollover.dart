import 'package:arise/core/local_date.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';

class RolloverResult {
  const RolloverResult({required this.player, required this.closedDays});

  final PlayerState player;

  /// Every day walked by this rollover, in date order. Cleared days are
  /// returned unchanged; unresolved days are returned with outcome = missed.
  final List<DayRecord> closedDays;
}

const _clearedOutcomes = {
  DayOutcome.cleared,
  DayOutcome.clearedFatigued,
  DayOutcome.clearedEmergency,
};

/// Closes every day from the last closed day + 1 up to yesterday.
///
/// `player.todayStatus` is the status that applied on lastClosed + 1. XP is
/// lost at most once per call, and only when a miss starts a chain (a miss on
/// a day entered with normal status). Idempotent once lastClosedDate is
/// yesterday.
RolloverResult rollover({
  required PlayerState player,
  required Map<LocalDate, DayRecord> days,
  required LocalDate today,
}) {
  final lastClosed =
      player.lastClosedDate ??
      LocalDate.fromDateTime(player.createdAt).addDays(-1);
  final yesterday = today.addDays(-1);
  if (lastClosed.compareTo(yesterday) >= 0) {
    return RolloverResult(player: player, closedDays: const []);
  }

  final fallbackTz = days.values.isEmpty
      ? 'unknown'
      : days.values.first.timeZone;
  var status = player.todayStatus;
  var anyMiss = false;
  var chainStarted = false;
  final closed = <DayRecord>[];

  for (
    var d = lastClosed.addDays(1);
    d.compareTo(yesterday) <= 0;
    d = d.addDays(1)
  ) {
    final rec = days[d];
    if (rec != null && rec.outcome == DayOutcome.excused) {
      // A rest day ruled by the System: no penalty, streak held, and the
      // status carries over unchanged.
      closed.add(rec);
      continue;
    }
    final cleared =
        rec != null &&
        _clearedOutcomes.contains(rec.outcome) &&
        (status != TodayStatus.penaltyZone || rec.penaltyCleared);
    if (cleared) {
      closed.add(rec);
      status = TodayStatus.normal;
    } else {
      closed.add(
        (rec ?? DayRecord(date: d, timeZone: fallbackTz)).copyWith(
          outcome: DayOutcome.missed,
          // An accepted target also held on a day the app was not opened.
          targetKcal:
              rec?.targetKcal ??
              (player.acceptedKcal == null ? null : currentTarget(player, d)),
        ),
      );
      anyMiss = true;
      if (status == TodayStatus.normal) {
        chainStarted = true;
        status = TodayStatus.penaltyZone;
      } else {
        status = TodayStatus.returnOfHunter;
      }
    }
  }

  final next = player.copyWith(
    totalXp: chainStarted
        ? player.totalXp - xpLoss(player.totalXp)
        : player.totalXp,
    streak: anyMiss ? 0 : player.streak,
    todayStatus: status,
    lastClosedDate: yesterday,
  );
  return RolloverResult(player: next, closedDays: closed);
}
