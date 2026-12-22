import 'package:arise/core/clock.dart';
import 'package:arise/data/firestore_repository.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/game_controller.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Builds the repository for a signed-in uid. Tests override this.
final repositoryFactoryProvider = Provider<GameRepository Function(String)>(
  (ref) =>
      (uid) => FirestoreRepository(uid),
);

/// Repository bound to the signed-in user; rebuilds when the uid changes.
final repositoryProvider = Provider<GameRepository>((ref) {
  final uid = ref.watch(authUidProvider).value;
  if (uid == null) throw StateError('Not signed in');
  return ref.watch(repositoryFactoryProvider)(uid);
});

final libraryProvider = FutureProvider<ExerciseLibrary>((ref) async {
  final src = await rootBundle.loadString('assets/exercises.json');
  return ExerciseLibrary.fromJson(src);
});

/// Noop by default (tests); main.dart overrides with the real service.
final notificationServiceProvider = Provider<SystemNotifier>(
  (ref) => const NoopSystemNotifier(),
);

/// Noop by default (tests); main.dart overrides with Gemini.
final systemBrainProvider = Provider<SystemBrain>(
  (ref) => const NoopSystemBrain(),
);

final gameControllerProvider = AsyncNotifierProvider<GameController, GameView>(
  GameController.new,
);

/// Apple Health on iOS, nothing elsewhere. Tests override with a fake.
final healthSourceProvider = Provider<HealthSource>(
  (ref) => platformHealthSource(),
);
