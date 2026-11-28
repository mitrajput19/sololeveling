import 'package:arise/core/clock.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/state/game_controller.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Overridden at app start once persistence exists (Task 10).
final repositoryProvider = Provider<GameRepository>(
  (ref) => throw UnimplementedError('repositoryProvider must be overridden'),
);

final libraryProvider = FutureProvider<ExerciseLibrary>((ref) async {
  final src = await rootBundle.loadString('assets/exercises.json');
  return ExerciseLibrary.fromJson(src);
});

/// Real notifications arrive in Task 11.
final notificationServiceProvider = Provider<SystemNotifier>(
  (ref) => const NoopSystemNotifier(),
);

final gameControllerProvider = AsyncNotifierProvider<GameController, GameView>(
  GameController.new,
);
