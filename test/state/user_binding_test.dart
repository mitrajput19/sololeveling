import 'dart:async';
import 'dart:io';

import 'package:arise/app.dart';
import 'package:arise/core/clock.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StreamAuth implements AuthService {
  final ctrl = StreamController<String?>.broadcast();
  String? current;
  void emit(String? uid) {
    current = uid;
    ctrl.add(uid);
  }

  @override
  Stream<String?> uidChanges() async* {
    yield current;
    yield* ctrl.stream;
  }

  @override
  Future<void> signInWithApple() async {}
  @override
  Future<void> signInWithEmail(
    String email,
    String password, {
    bool create = false,
  }) async {}
  @override
  Future<void> signOut() async => emit(null);
}

class OnlineProbe implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

void main() {
  final day1 = DateTime(2026, 11, 26, 9);
  late ExerciseLibrary lib;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });

  testWidgets('signed-in uid routes to home placeholder', (tester) async {
    final auth = StreamAuth()..current = 'u1';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(auth),
          connectivityProvider.overrideWithValue(OnlineProbe()),
          repositoryFactoryProvider.overrideWithValue(
            (_) => MemoryRepository(),
          ),
        ],
        child: const AriseApp(useGoogleFonts: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('STATUS'), findsOneWidget);
  });

  test('switching uid A -> B gives a fresh GameView from B', () async {
    final a = MemoryRepository()
      ..player = PlayerState.initial(day1).copyWith(totalXp: 10);
    final b = MemoryRepository()
      ..player = PlayerState.initial(day1).copyWith(totalXp: 500);
    final auth = StreamAuth()..current = 'A';
    final c = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        repositoryFactoryProvider.overrideWithValue(
          (uid) => uid == 'A' ? a : b,
        ),
        clockProvider.overrideWithValue(FixedClock(day1)),
        libraryProvider.overrideWith((ref) async => lib),
        notificationServiceProvider.overrideWithValue(
          const NoopSystemNotifier(),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(gameControllerProvider, (_, _) {});
    await c.read(authUidProvider.future);
    expect((await c.read(gameControllerProvider.future)).player.totalXp, 10);

    auth.emit('B');
    await Future<void>.delayed(Duration.zero);
    expect(c.read(repositoryProvider), same(b));
    expect((await c.read(gameControllerProvider.future)).player.totalXp, 500);
  });
}
