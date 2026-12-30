import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';

/// Saved days; [complete] is false when only this phone's copy could be read,
/// which may miss some.
typedef SavedDays = ({Map<LocalDate, DayRecord> days, bool complete});

abstract class GameRepository {
  Future<PlayerState?> loadPlayer();
  Future<void> savePlayer(PlayerState p);

  /// Day records with date >= [from].
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from});

  /// Like [loadDays], and says whether anything may be missing.
  Future<SavedDays> loadHistory({required LocalDate from});
  Future<void> saveDay(DayRecord d);

  /// Saves both in one atomic write (a batch in Firestore).
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p);
}
