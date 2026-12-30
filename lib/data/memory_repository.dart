import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/models.dart';

/// In-memory repository (tests, previews). Fields are public for seeding.
class MemoryRepository implements GameRepository {
  PlayerState? player;
  final Map<LocalDate, DayRecord> days = {};

  @override
  Future<PlayerState?> loadPlayer() async => player;

  @override
  Future<void> savePlayer(PlayerState p) async => player = p;

  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) async =>
      {
        for (final e in days.entries)
          if (e.key.compareTo(from) >= 0) e.key: e.value,
      };

  @override
  Future<SavedDays> loadHistory({required LocalDate from}) async =>
      (days: await loadDays(from: from), complete: true);

  @override
  Future<void> saveDay(DayRecord d) async => days[d.date] = d;

  @override
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p) async {
    days[d.date] = d;
    player = p;
  }
}
