import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';

abstract class GameRepository {
  Future<PlayerState?> loadPlayer();
  Future<void> savePlayer(PlayerState p);

  /// Day records with date >= [from].
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from});
  Future<void> saveDay(DayRecord d);
}
