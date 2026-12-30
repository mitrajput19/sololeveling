import 'dart:async';

import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/ui/quest_start.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  QuestPlan quest(QuestKind kind, {int? logged}) => QuestPlan(
    kind: kind,
    focus: Focus.push,
    sets: [
      ExerciseSet(exerciseId: 'push_up', targetReps: 10, loggedReps: logged),
      const ExerciseSet(exerciseId: 'push_up', targetReps: 10),
    ],
    estimatedMinutes: 10,
  );
  GameView view({
    QuestKind kind = QuestKind.normal,
    TodayStatus status = TodayStatus.normal,
    DayOutcome? outcome,
    WalkState? walk,
    bool active = false,
    int? logged,
    bool awaiting = false,
  }) => GameView(
    player: pagePlayer().copyWith(todayStatus: status),
    today: DayRecord(
      date: pageToday,
      timeZone: 'IST',
      quest: quest(kind, logged: logged),
      outcome: outcome,
      walk: walk,
    ),
    activeQuest: active ? quest(kind, logged: logged) : null,
    pendingEvents: const [],
    awaitingSystem: awaiting,
  );

  test('what can start now', () {
    void check(
      GameView v,
      QuestAction action, {
      QuestKind? kind,
      String? label,
      String? reason,
    }) {
      final s = questStart(v);
      expect((s.action, s.kind, s.reason), (action, kind, reason));
      if (label != null) expect(s.label, label);
    }

    check(
      view(),
      QuestAction.start,
      kind: QuestKind.normal,
      label: SystemCopy.begin,
    );
    check(
      view(kind: QuestKind.assessment),
      QuestAction.start,
      kind: QuestKind.assessment,
    );
    check(
      view(kind: QuestKind.returnOfHunter, status: TodayStatus.returnOfHunter),
      QuestAction.start,
      kind: QuestKind.returnOfHunter,
    );
    check(
      view(active: true),
      QuestAction.resume,
      label: SystemCopy.continueQuest,
    );
    check(
      view(active: true, logged: 9),
      QuestAction.resume,
      label: SystemCopy.resumeQuest,
    );
    check(
      view(status: TodayStatus.penaltyZone),
      QuestAction.none,
      reason: SystemCopy.startAfterPenalty,
    );
    check(
      view(awaiting: true),
      QuestAction.none,
      reason: SystemCopy.awaitingSystem,
    );
    check(
      view(walk: WalkState(chosenAt: pageNow)),
      QuestAction.none,
      reason: SystemCopy.startWalkChosen,
    );
    check(
      view(outcome: DayOutcome.cleared),
      QuestAction.none,
      reason: SystemCopy.questCleared.body,
    );
    check(
      view(outcome: DayOutcome.cleared, status: TodayStatus.penaltyZone),
      QuestAction.none,
      reason: SystemCopy.startAfterPenalty,
    );
    for (final active in [false, true]) {
      expect(
        questStart(view(active: active), asking: true).reason,
        SystemCopy.askingSystem,
      );
    }
    check(
      view(outcome: DayOutcome.excused),
      QuestAction.none,
      reason: SystemCopy.restDayBody,
    );
  });

  testWidgets('a double tap opens one runner', (t) async {
    await pumpPage(
      t,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => runQuest(
            context,
            ref,
            const QuestStart(
              QuestAction.start,
              SystemCopy.begin,
              kind: QuestKind.fatigued,
            ),
          ),
          child: const Text('go'),
        ),
      ),
      lib: lib,
    );
    await t.tap(find.text('go'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.byType(QuestRunnerScreen), findsOneWidget);
    Navigator.of(t.element(find.byType(QuestRunnerScreen))).pop();
    await t.pumpAndSettle();
    expect(find.byType(QuestRunnerScreen), findsNothing);
  });

  testWidgets('while the System is asked again, Training says so', (t) async {
    final answer = Completer<void>();
    late WidgetRef ref;
    await pumpPage(
      t,
      Consumer(
        builder: (_, r, _) {
          ref = r;
          return const TrainingScreen();
        },
      ),
      lib: lib,
    );
    final asked = ref
        .read(questGuardProvider.notifier)
        .run(() => answer.future, asking: true);
    await t.pump();
    expect(find.text(SystemCopy.askingSystem), findsOneWidget);
    expect(find.widgetWithText(FilledButton, SystemCopy.begin), findsNothing);
    answer.complete();
    await asked;
    await t.pump();
    expect(find.widgetWithText(FilledButton, SystemCopy.begin), findsOneWidget);
  });
}
