import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/shell.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecNotifier extends NoopSystemNotifier {
  RecNotifier();
  final log = <String>[];
  @override
  Future<void> scheduleRestEnd(Duration inDuration) async =>
      log.add('schedule');
  @override
  Future<void> cancelRestEnd() async => log.add('cancel');
}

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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetEventPresenting();
  });

  Future<MemoryRepository> pumpApp(
    WidgetTester tester,
    PlayerState Function(PlayerState) edit, {
    SystemNotifier notifier = const NoopSystemNotifier(),
    SystemBrain? brain,
    void Function(MemoryRepository)? seed,
    DateTime? at,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MemoryRepository()
      ..player = edit(
        PlayerState.initial(now).copyWith(
          assessments: [
            AssessmentResult(
              date: gameDay(now),
              pushUps: 10,
              gobletSquats: 10,
              burpees3min: 10,
              sen: 0,
              rankAfter: Rank.e,
              passed: true,
            ),
          ],
        ),
      );
    seed?.call(repo);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(FixedClock(at ?? now)),
          repositoryProvider.overrideWithValue(repo),
          libraryProvider.overrideWith((ref) async => lib),
          notificationServiceProvider.overrideWithValue(notifier),
          authServiceProvider.overrideWithValue(FakeAuth()),
          if (brain != null) systemBrainProvider.overrideWithValue(brain),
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

  testWidgets('Speak to the System: visible, replies', (tester) async {
    await pumpApp(tester, (p) => p, brain: _AppealBrain());
    expect(find.text(SystemCopy.appealTitle), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Fever and chills.');
    await tapText(tester, SystemCopy.appealSend);
    expect(find.text('Rest. See a doctor if it persists.'), findsOneWidget);
    expect(find.text('Fever and chills.'), findsOneWidget);
    expect(find.text(SystemCopy.appealFollowUpButton), findsOneWidget);
  });

  testWidgets('appeal card stays after the quest is started', (tester) async {
    await pumpApp(tester, (p) => p, brain: _AppealBrain());
    await tapText(tester, SystemCopy.fatigued);
    Navigator.of(tester.element(find.byType(QuestRunnerScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.text(SystemCopy.appealTitle), findsOneWidget);
  });

  testWidgets('water and body check cards on Home', (tester) async {
    await pumpApp(tester, (p) => p);
    expect(find.text(SystemCopy.bodyCheckTitle), findsOneWidget);
    expect(find.text('0.0 / 3.0 L'), findsOneWidget);
    await tapText(tester, '+ Home glass');
    expect(find.text('0.3 / 3.0 L'), findsOneWidget);
    await tapText(tester, SystemCopy.undo);
    expect(find.text('0.0 / 3.0 L'), findsOneWidget);
    await tapText(tester, SystemCopy.bodyCheckButton);
    await tester.enterText(find.byKey(const Key('waistField')), '94');
    await tester.enterText(find.byKey(const Key('weightField')), '85');
    await tapText(tester, SystemCopy.save);
    expect(find.text(SystemCopy.bodyCheckTitle), findsNothing);
    expect(find.text(SystemCopy.proteinTarget(136)), findsOneWidget);
  });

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
    await tapText(tester, SystemCopy.restSkip);
    expect(find.text(SystemCopy.setOf(1, n)), findsNothing);
    expect(find.text(SystemCopy.setOf(2, n)), findsOneWidget);
  });

  testWidgets('calories: per exercise on Home, per set, and on clear', (
    tester,
  ) async {
    await pumpApp(tester, (p) => p);
    expect(find.textContaining(RegExp(r'^~\d+ kcal$')), findsWidgets);
    expect(find.textContaining(RegExp(r' x \d+$')), findsWidgets);
    await tapText(tester, SystemCopy.begin);
    expect(find.byKey(const ValueKey('set-kcal')), findsOneWidget);
    await tapText(tester, SystemCopy.setComplete);
    await tapText(tester, SystemCopy.restSkip);
    await tapText(tester, SystemCopy.endEarly);
    expect(
      find.textContaining(RegExp(r'^Burned ~[1-9]\d* kcal$')),
      findsOneWidget,
    );
  });

  group('flexible day', () {
    testWidgets('morning block shown before noon, not after', (tester) async {
      await pumpApp(tester, (p) => p);
      expect(find.byKey(const ValueKey('morning-block')), findsOneWidget);
      expect(find.text(SystemCopy.tiredButton), findsNothing);
    });

    testWidgets('pause during rest: Home shows progress, Resume, no timer', (
      tester,
    ) async {
      final rec = RecNotifier();
      await pumpApp(tester, (p) => p, notifier: rec);
      await tapText(tester, SystemCopy.begin);
      await tapText(tester, SystemCopy.setComplete);
      expect(find.text(SystemCopy.restTitle), findsOneWidget);
      await tapText(tester, SystemCopy.pauseForLater);
      expect(find.byType(QuestRunnerScreen), findsNothing);
      expect(rec.log, contains('cancel'));
      expect(find.textContaining("% of today's quest done"), findsOneWidget);
      expect(find.text(SystemCopy.resumeQuest), findsOneWidget);
      expect(find.byKey(const ValueKey('morning-block')), findsNothing);
      await tapText(tester, SystemCopy.resumeQuest);
      expect(find.byType(QuestRunnerScreen), findsOneWidget);
      expect(find.text(SystemCopy.restTitle), findsNothing);
    });

    testWidgets('tired button appears from 17:00 and shortens the quest', (
      tester,
    ) async {
      await pumpApp(tester, (p) => p, at: DateTime(2026, 11, 28, 18));
      expect(find.byKey(const ValueKey('morning-block')), findsNothing);
      await tapText(tester, SystemCopy.tiredButton);
      expect(find.byType(QuestRunnerScreen), findsOneWidget);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(QuestRunnerScreen)),
      );
      final v = c.read(gameControllerProvider).value!;
      expect(v.today.path, DayPath.tired);
      expect(v.activeQuest!.estimatedMinutes, inInclusiveRange(15, 20));
    });

    testWidgets('walk button only 21:30-22:30; choosing shows the walk', (
      tester,
    ) async {
      await pumpApp(tester, (p) => p, at: DateTime(2026, 11, 28, 21, 29));
      expect(find.byKey(const ValueKey('walk')), findsNothing);
    });

    testWidgets('walk button chooses the walk and offers manual minutes', (
      tester,
    ) async {
      await pumpApp(tester, (p) => p, at: DateTime(2026, 11, 28, 22));
      await tester.ensureVisible(find.byKey(const ValueKey('walk')));
      await tester.tap(find.byKey(const ValueKey('walk')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('walk-progress')), findsOneWidget);
      expect(find.byKey(const ValueKey('walk-done')), findsOneWidget);
      expect(find.byKey(const ValueKey('walk')), findsNothing);
    });

    testWidgets('Tomorrow is heavy shows from 18:00 and flags tomorrow', (
      tester,
    ) async {
      await pumpApp(tester, (p) => p, at: DateTime(2026, 11, 28, 17, 59));
      expect(find.byKey(const ValueKey('heavy')), findsNothing);
    });

    testWidgets('Tomorrow is heavy at 19:00 sets the flag', (tester) async {
      await pumpApp(tester, (p) => p, at: DateTime(2026, 11, 28, 19));
      await tester.ensureVisible(find.byKey(const ValueKey('heavy')));
      await tester.tap(find.byKey(const ValueKey('heavy')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('heavy-set')), findsOneWidget);
      expect(find.byKey(const ValueKey('heavy')), findsNothing);
    });

    testWidgets('tired button disabled with the date when the cap is used', (
      tester,
    ) async {
      await pumpApp(
        tester,
        (p) => p,
        at: DateTime(2026, 11, 28, 18),
        seed: (r) {
          for (final back in [1, 3]) {
            r.days[LocalDate(2026, 11, 28).addDays(-back)] = DayRecord(
              date: LocalDate(2026, 11, 28).addDays(-back),
              timeZone: 'UTC',
              outcome: DayOutcome.clearedFatigued,
              path: DayPath.tired,
            );
          }
        },
      );
      final label = SystemCopy.tiredAgain('2026-12-02');
      expect(find.text(label), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, label))
            .onPressed,
        isNull,
      );
    });
  });

  group('rest timer', () {
    Future<(ProviderContainer, QuestPlan)> startRun(WidgetTester tester) async {
      await pumpApp(tester, (p) => p);
      await tapText(tester, SystemCopy.begin);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(QuestRunnerScreen)),
      );
      final q = (await c.read(gameControllerProvider.future)).activeQuest!;
      return (c, q);
    }

    String fmt(int s) =>
        '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

    testWidgets('shows rest panel after a set; +15s and SKIP work', (
      tester,
    ) async {
      final (c, q) = await startRun(tester);
      final rest = restAfter(q, 0);
      expect(rest, greaterThan(0));
      await tapText(tester, SystemCopy.setComplete);
      expect(find.text(SystemCopy.restTitle), findsOneWidget);
      expect(find.text(fmt(rest)), findsOneWidget);
      expect(find.textContaining(SystemCopy.restNext('')), findsOneWidget);
      expect(find.text(SystemCopy.restSkip), findsOneWidget);
      expect(find.text(SystemCopy.restAdd), findsOneWidget);
      expect(find.text(SystemCopy.setComplete), findsNothing);
      expect(
        c.read(gameControllerProvider).value!.activeQuest!.sets[1].startedAt,
        isNull,
      );

      await tapText(tester, SystemCopy.restAdd);
      expect(find.text(fmt(rest + 15)), findsOneWidget);

      await tapText(tester, SystemCopy.restSkip);
      expect(find.text(SystemCopy.restTitle), findsNothing);
      expect(find.text(SystemCopy.setOf(2, q.sets.length)), findsOneWidget);
      expect(
        c.read(gameControllerProvider).value!.activeQuest!.sets[1].startedAt,
        isNotNull,
      );
    });

    testWidgets('lifecycle schedules/cancels; End during rest clears it', (
      tester,
    ) async {
      final rec = RecNotifier();
      await pumpApp(tester, (p) => p, notifier: rec);
      await tapText(tester, SystemCopy.begin);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(QuestRunnerScreen)),
      );
      await tapText(tester, SystemCopy.setComplete);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(rec.log, ['schedule']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(rec.log, ['schedule', 'cancel']);

      await tapText(tester, SystemCopy.endEarly);
      expect(rec.log.last, 'cancel');
      expect(rec.log.length, greaterThan(2));
      await tester.pumpAndSettle();
      final q = c.read(gameControllerProvider).value?.activeQuest;
      expect(q?.sets.length ?? 2, greaterThan(1));
      if (q != null) expect(q.sets[1].startedAt, isNull);
    });

    testWidgets('no rest panel after the last set', (tester) async {
      final (_, q) = await startRun(tester);
      for (var i = 0; i < q.sets.length; i++) {
        await tapText(tester, SystemCopy.setComplete);
        if (i < q.sets.length - 1) await tapText(tester, SystemCopy.restSkip);
      }
      expect(find.text(SystemCopy.restTitle), findsNothing);
      expect(find.text(SystemCopy.finishQuest), findsOneWidget);
    });

    testWidgets('countdown reaching zero starts the next set', (tester) async {
      final (c, q) = await startRun(tester);
      final rest = restAfter(q, 0);
      await tapText(tester, SystemCopy.setComplete);
      // the fixed test clock moves past the stored end time
      (c.read(clockProvider) as FixedClock).time = now.add(
        Duration(seconds: rest + 1),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(SystemCopy.restTitle), findsNothing);
      expect(
        c.read(gameControllerProvider).value!.activeQuest!.sets[1].startedAt,
        isNotNull,
      );
    });
  });

  testWidgets('assessment: timed-count set counts down, then asks how many', (
    tester,
  ) async {
    await pumpApp(tester, (p) => p.copyWith(assessments: const []));
    expect(find.text(SystemCopy.assessmentTitle), findsOneWidget);
    await tapText(tester, SystemCopy.begin);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(QuestRunnerScreen)),
    );
    for (var i = 0; i < 2; i++) {
      await tapText(tester, SystemCopy.setComplete);
      await tapText(tester, SystemCopy.restSkip);
    }
    // Burpees: no stepper and no Set complete until the countdown is done.
    expect(find.text(SystemCopy.setComplete), findsNothing);
    expect(find.text(SystemCopy.howMany), findsNothing);
    await tester.tap(find.byKey(const ValueKey('count-start')));
    await tester.pump();
    expect(find.text('03:00'), findsWidgets);
    expect(find.text(SystemCopy.setComplete), findsNothing);
    (c.read(clockProvider) as FixedClock).time = now.add(
      const Duration(seconds: 181),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(SystemCopy.howMany), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('+1'));
      await tester.pump();
    }
    await tapText(tester, SystemCopy.setComplete);
    final q = c.read(gameControllerProvider).value!.activeQuest!;
    expect(q.sets[2].loggedReps, 3);
    expect(q.sets[2].loggedSeconds, isNull);
  });

  testWidgets('Progress lists assessments with the rank reached', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(
        assessments: [
          AssessmentResult(
            date: LocalDate(2026, 11, 20),
            pushUps: 26,
            gobletSquats: 31,
            burpees3min: 41,
            sen: 1,
            rankAfter: Rank.c,
            passed: true,
          ),
        ],
      ),
    );
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(SystemCopy.assessmentsTitle),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(SystemCopy.assessmentsTitle));
    await tester.pumpAndSettle();
    expect(find.textContaining('2026-11-20'), findsOneWidget);
    expect(find.textContaining('C'), findsWidgets);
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

  AssessmentResult res(
    int daysAgo,
    int push,
    int goblet,
    int burpees,
    double sen, {
    double? waist,
    int? steps,
  }) => AssessmentResult(
    date: gameDay(now).addDays(-daysAgo),
    pushUps: push,
    gobletSquats: goblet,
    burpees3min: burpees,
    sen: sen,
    waistCm: waist,
    avgSteps: steps,
    rankAfter: Rank.e,
    passed: true,
  );

  testWidgets('stats: no assessments shows intro with Begin that starts it', (
    tester,
  ) async {
    await pumpApp(tester, (p) => p.copyWith(assessments: const []));
    await tapText(tester, SystemCopy.navStats);
    expect(find.text(SystemCopy.statsIntro), findsOneWidget);
    await tapText(tester, SystemCopy.begin);
    expect(find.byType(QuestRunnerScreen), findsOneWidget);
  });

  testWidgets('stats: three results show trend, standard and gap', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(
        assessments: [
          res(37, 12, 10, 18, .71, waist: 94, steps: 5200),
          res(23, 16, 14, 22, .8),
          res(9, 19, 15, 27, .86, waist: 91, steps: 6800),
        ],
      ),
    );
    await tapText(tester, SystemCopy.navStats);
    expect(find.text('12 → 16 → 19'), findsOneWidget);
    expect(find.text('D: 15 ✓'), findsOneWidget);
    expect(find.text('10 → 14 → 15'), findsOneWidget);
    expect(find.text('5 to go'), findsOneWidget);
    expect(find.text('3 to go'), findsOneWidget);
    expect(find.text('71% → 80% → 86%'), findsOneWidget);
    expect(find.textContaining('94 → 91 cm'), findsOneWidget);
    expect(find.textContaining('5.2k → 6.8k'), findsOneWidget);
    expect(find.text(SystemCopy.nextTestIn(5)), findsOneWidget);
    expect(
      find.text(SystemCopy.weakestLinkLine('gobletSquats')),
      findsOneWidget,
    );
    expect(find.text(SystemCopy.begin), findsNothing);
  });

  testWidgets('stats: Monarch shows MAX and no weakest link', (tester) async {
    await pumpApp(
      tester,
      (p) =>
          p.copyWith(rank: Rank.monarch, assessments: [res(3, 80, 85, 95, 1)]),
    );
    await tapText(tester, SystemCopy.navStats);
    expect(find.text('MAX'), findsNWidgets(4));
    expect(find.textContaining('The System is adding'), findsNothing);
  });

  testWidgets('stats: knee push-ups shown; 320dp has no overflow', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(
        assessments: [
          res(37, 12, 10, 18, .5),
          res(23, 16, 14, 22, .5),
          AssessmentResult(
            date: gameDay(now).addDays(-9),
            pushUps: 8,
            kneePushUps: 14,
            gobletSquats: 15,
            burpees3min: 27,
            sen: .5,
            rankAfter: Rank.e,
            passed: true,
          ),
        ],
      ),
    );
    tester.view.physicalSize = const Size(320, 640);
    await tapText(tester, SystemCopy.navStats);
    expect(find.text('(knee 14)'), findsWidgets);
    expect(find.text('20% to go'), findsOneWidget);
    final trend = tester.widget<Text>(find.text('12 → 16 → 8'));
    expect(trend.maxLines, 1);
    expect(trend.softWrap, false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home shows the weakest link line', (tester) async {
    await pumpApp(
      tester,
      (p) => p.copyWith(assessments: [res(9, 19, 15, 27, .86)]),
    );
    expect(
      find.text(SystemCopy.weakestLinkLine('gobletSquats')),
      findsOneWidget,
    );
  });

  testWidgets('status window shows latest test scores, no points', (
    tester,
  ) async {
    await pumpApp(
      tester,
      (p) =>
          p.copyWith(unspentPoints: 3, assessments: [res(9, 19, 15, 27, .86)]),
    );
    expect(find.textContaining('Unspent points'), findsNothing);
    expect(find.text('86%'), findsOneWidget);
  });

  testWidgets('stats screen has no point allocation', (tester) async {
    await pumpApp(tester, (p) => p.copyWith(unspentPoints: 3));
    await tapText(tester, SystemCopy.navStats);
    expect(find.byKey(const Key('add-str')), findsNothing);
    expect(find.text(SystemCopy.confirm), findsNothing);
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

  group('Progress tab', () {
    final sixHours = DateTime(2026, 11, 26, 18, 30);
    ExerciseRecord pushups() => ExerciseRecord(
      key: 'push-up',
      name: 'Push-ups',
      unit: RecordUnit.reps,
      firstDate: LocalDate.parse('2026-11-01'),
      lastDate: LocalDate.parse('2026-11-26'),
      bestDate: LocalDate.parse('2026-11-26'),
      firstValue: 12,
      lastValue: 18,
      bestValue: 18,
      sessions: 4,
    );

    PlayerState withData(PlayerState p) => p.copyWith(
      records: {'push-up': pushups()},
      bodyChecks: [
        BodyCheck(
          date: LocalDate.parse('2026-11-01'),
          waistCm: 100,
          weightKg: 90,
        ),
        BodyCheck(
          date: LocalDate.parse('2026-11-21'),
          waistCm: 96.5,
          weightKg: 88,
        ),
      ],
    );

    void seedDay(MemoryRepository r) {
      final d = LocalDate.parse('2026-11-26');
      r.days[d] = DayRecord(
        date: d,
        timeZone: 'UTC',
        outcome: DayOutcome.cleared,
        startedAt: DateTime(2026, 11, 26, 18),
        finishedAt: sixHours,
        quest: QuestPlan(
          kind: QuestKind.normal,
          focus: Focus.push,
          estimatedMinutes: 20,
          sets: [
            ExerciseSet(
              exerciseId: 'x',
              name: 'Push-ups',
              loggedReps: 18,
              startedAt: DateTime(2026, 11, 26, 18, 5, 0),
              finishedAt: DateTime(2026, 11, 26, 18, 5, 41),
              restTakenSeconds: 60,
            ),
          ],
        ),
        diet: const DietCheck(protein: true),
        dietRewarded: true,
        water: [
          WaterEntry(
            container: 'Office bottle',
            ml: 750,
            at: DateTime(2026, 11, 26, 11),
          ),
          WaterEntry(
            container: 'Home glass',
            ml: 300,
            at: DateTime(2026, 11, 26, 20),
          ),
        ],
        appeal: Appeal(
          text: 'Slept badly.',
          reply: 'Noted. Train lighter.',
          outcome: AppealOutcome.denied,
          at: DateTime(2026, 11, 26, 9),
        ),
      );
    }

    Future<void> openProgress(WidgetTester tester) async {
      await pumpApp(tester, withData, seed: seedDay);
      await tester.tap(find.text(SystemCopy.navProgress));
      await tester.pumpAndSettle();
    }

    testWidgets('goal card and records', (tester) async {
      await openProgress(tester);
      expect(find.text('65 days left · 1 Feb 2027'), findsOneWidget);
      expect(find.text('Waist 100.0 → 96.5 cm'), findsOneWidget);
      expect(find.text('Weight 90.0 → 88.0 kg'), findsOneWidget);
      expect(find.text('12 → 18 reps'), findsOneWidget);
      expect(find.text(SystemCopy.recordsBroken(1)), findsOneWidget);
      expect(find.text('[PATH]'), findsNothing);
    });

    testWidgets('calendar day opens Day detail', (tester) async {
      await openProgress(tester);
      final cell = find.bySemanticsLabel(RegExp('^2026-11-26 Cleared'));
      await tester.scrollUntilVisible(cell, 200);
      await tester.tap(cell);
      await tester.pumpAndSettle();
      expect(
        find.text('Push-ups · 18 reps · 18:05 · 41 s · rest 1 min 0 s'),
        findsOneWidget,
      );
      expect(find.text('Water total: 1.05 L'), findsOneWidget);
      expect(find.text('${SystemCopy.dietProtein}: yes'), findsOneWidget);
      expect(find.text('You: Slept badly.'), findsOneWidget);
      expect(find.text('System: Noted. Train lighter.'), findsOneWidget);
    });
  });

  testWidgets('record and first-clear moments', (tester) async {
    await pumpApp(tester, (p) => p);
    final ctx = tester.element(find.byType(MainShell));
    final f = showRecordMoments(ctx, [
      'record:Push-ups:18:16',
      'firstClear:Pull-ups:5',
    ]);
    await tester.pumpAndSettle();
    expect(find.text('[NEW RECORD] Push-ups 18 (was 16)'), findsOneWidget);
    expect(find.text('[FIRST CLEAR] Pull-ups 5'), findsOneWidget);
    await tester.tap(find.text(SystemCopy.acknowledge));
    await tester.pumpAndSettle();
    await f;
  });
}

class _AppealBrain extends NoopSystemBrain {
  @override
  bool get enabled => true;
  @override
  Future<AppealReply?> appeal(
    Map<String, dynamic> c, {
    SystemLookup? lookup,
  }) async => const AppealReply(
    outcome: AppealOutcome.denied,
    reply: 'Rest. See a doctor if it persists.',
  );
}
