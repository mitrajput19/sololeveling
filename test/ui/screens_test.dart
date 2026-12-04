import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/shell.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth implements AuthService {
  @override
  Stream<String?> uidChanges() => Stream.value('u1');
  @override
  Future<void> signInWithApple() async {}
  @override
  Future<void> signInWithEmail(
    String e,
    String p, {
    bool create = false,
  }) async {}
  @override
  Future<void> signOut() async {}
}

void main() {
  final now = DateTime(2026, 11, 28, 10);
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<MemoryRepository> pumpApp(
    WidgetTester tester,
    PlayerState Function(PlayerState) edit,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MemoryRepository()..player = edit(PlayerState.initial(now));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(FixedClock(now)),
          repositoryProvider.overrideWithValue(repo),
          libraryProvider.overrideWith((ref) async => lib),
          notificationServiceProvider.overrideWithValue(
            const NoopSystemNotifier(),
          ),
          authServiceProvider.overrideWithValue(FakeAuth()),
        ],
        child: MaterialApp(
          theme: ariseTheme(useGoogleFonts: false),
          home: const MainShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  FilledButton filled(WidgetTester t, String label) =>
      t.widget<FilledButton>(find.widgetWithText(FilledButton, label));

  Future<void> tapText(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  testWidgets('penalty zone shown; Begin disabled until penalty cleared', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(todayStatus: TodayStatus.penaltyZone),
    );
    expect(find.text(SystemCopy.penaltyZoneLabel), findsOneWidget);
    expect(filled(tester, SystemCopy.begin).onPressed, isNull);

    await tapText(tester, SystemCopy.beginPenalty);
    await tapText(tester, SystemCopy.setComplete);
    await tapText(tester, SystemCopy.endEarly);
    await tapText(tester, SystemCopy.acknowledge); // reward panel

    expect(find.text(SystemCopy.penaltyZoneLabel), findsNothing);
    expect(filled(tester, SystemCopy.begin).onPressed, isNotNull);
  });

  testWidgets('runner shows only the first set, advances on Set complete', (
    tester,
  ) async {
    await pumpApp(tester, (p) => p);
    await tapText(tester, SystemCopy.begin);
    final n = (await ProviderScope.containerOf(
      tester.element(find.byType(MainShell, skipOffstage: false)),
    ).read(gameControllerProvider.future)).activeQuest!.sets.length;
    expect(find.text(SystemCopy.setOf(1, n)), findsOneWidget);
    expect(find.text(SystemCopy.setOf(2, n)), findsNothing);
    await tapText(tester, SystemCopy.setComplete);
    expect(find.text(SystemCopy.setOf(1, n)), findsNothing);
    expect(find.text(SystemCopy.setOf(2, n)), findsOneWidget);
  });

  testWidgets('double-tapping Begin pushes exactly one runner route', (
    tester,
  ) async {
    await pumpApp(tester, (p) => p);
    await tester.ensureVisible(find.text(SystemCopy.begin));
    await tester.tap(find.text(SystemCopy.begin));
    await tester.tap(find.text(SystemCopy.begin), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(QuestRunnerScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(QuestRunnerScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(QuestRunnerScreen), findsNothing);
  });

  test('StateError maps to System voice without "Bad state"', () {
    final m = SystemCopy.errorMessage(
      StateError('Log at least one set before finishing'),
    );
    expect(m, startsWith('[SYSTEM]'));
    expect(m, isNot(contains('Bad state')));
  });

  testWidgets('stats + decrements unspent points', (tester) async {
    await pumpApp(tester, (p) => p.copyWith(unspentPoints: 3));
    await tapText(tester, SystemCopy.navStats);
    expect(find.text('${SystemCopy.unspentPoints}: 3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-str')));
    await tester.pumpAndSettle();
    expect(find.text('${SystemCopy.unspentPoints}: 2'), findsOneWidget);
    await tapText(tester, SystemCopy.confirm);
    expect(find.text('${SystemCopy.unspentPoints}: 2'), findsOneWidget);
    expect(find.text('6'), findsOneWidget); // STR 5 -> 6
  });

  testWidgets('awakening chip hidden after completion', (tester) async {
    await pumpApp(tester, (p) => p);
    expect(find.text(SystemCopy.awakeningChip), findsOneWidget);
    await tapText(tester, SystemCopy.awakeningChip);
    expect(find.text(SystemCopy.awakeningChip), findsNothing);
  });

  testWidgets('level-up overlay appears after a finish that levels up', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(totalXp: cumulativeXpForLevel(2) - 1),
    );
    await tapText(tester, SystemCopy.begin);
    await tapText(tester, SystemCopy.setComplete);
    await tapText(tester, SystemCopy.endEarly);
    await tapText(tester, SystemCopy.acknowledge); // reward panel
    expect(find.text(SystemCopy.levelUpTitle), findsOneWidget);
    await tapText(tester, SystemCopy.acknowledge);
    expect(find.text(SystemCopy.levelUpTitle), findsNothing);
  });
}
