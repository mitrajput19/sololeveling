import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every saved day since the Player began. Read only when a page asks, as it
/// can be slow or fail offline. Once read it is kept: later changes happen to
/// days in memory.
final savedDaysProvider = FutureProvider.autoDispose<Map<LocalDate, DayRecord>>(
  (ref) async {
    final repo = ref.watch(repositoryProvider);
    final v = await ref.read(gameControllerProvider.future);
    final days = await repo.loadDays(from: gameDay(v.player.createdAt));
    ref.keepAlive();
    return days;
  },
  // The page offers Retry instead.
  retry: (_, _) => null,
);

/// Whether the Player began before the days kept in memory.
bool hasOlderDays(GameView v) =>
    gameDay(v.player.createdAt).compareTo(v.today.date.addDays(-60)) < 0;

/// [saved] under the days in memory, which are newer.
Map<LocalDate, DayRecord> allDays(
  GameView v, [
  Map<LocalDate, DayRecord>? saved,
]) => {...?saved, ...v.days, v.today.date: v.today};
