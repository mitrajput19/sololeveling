import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

/// A finished day of [sets], as (name, tag, how many).
DayRecord trainedDay(
  int back,
  List<(String, ExerciseTag?, int)> sets, {
  DayOutcome? outcome = DayOutcome.cleared,
  int reps = 10,
}) => DayRecord(
  date: pageToday.addDays(-back),
  timeZone: 'IST',
  outcome: outcome,
  quest: QuestPlan(
    kind: QuestKind.normal,
    focus: Focus.pull,
    sets: [
      for (final (name, tag, n) in sets)
        for (var i = 0; i < n; i++)
          ExerciseSet(
            exerciseId: 'ai:$name',
            name: name,
            targetReps: 10,
            loggedReps: reps,
            tag: tag,
          ),
    ],
    estimatedMinutes: 30,
  ),
);

const _row = ExerciseTag.muscles(Muscle.back, [Muscle.biceps]);

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('nothing trained: said once, Start opens the runner', (t) async {
    await pumpPage(t, const TrainingScreen(), lib: lib);
    expect(find.text(SystemCopy.muscleNothing), findsOneWidget);
    expect(find.text('0 / 6'), findsNWidgets(8));
    expect(find.textContaining('min'), findsWidgets);
    await tapOn(t, find.widgetWithText(FilledButton, SystemCopy.begin));
    expect(find.byType(QuestRunnerScreen), findsOneWidget);
  });

  testWidgets('muscles: the gap, the order, what filled them', (t) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      past: [
        trainedDay(1, [
          ('Row', _row, 3),
          ('Push-Up', null, 9),
          ('Burpee', null, 2),
          ('Bear Complex', null, 1),
        ]),
      ],
    );
    expect(
      find.text('Shoulders is furthest behind: 0 of 6 sets.'),
      findsNothing,
    );
    expect(
      find.text('Shoulders are furthest behind: 0 of 6 sets.'),
      findsOneWidget,
    );
    expect(find.text('3 / 6'), findsOneWidget);
    expect(find.text('1.5 / 6'), findsOneWidget);
    expect(find.text('9 / 6'), findsOneWidget);
    double y(String s) => t.getTopLeft(find.text(s)).dy;
    expect(y('Shoulders'), lessThan(y('Biceps')));
    expect(y('Biceps'), lessThan(y('Back')));
    expect(y('Back'), lessThan(y('Chest')));
    expect(find.text('Cardio: 2 sets'), findsOneWidget);
    expect(find.text('Not counted: Bear Complex, 1 set'), findsOneWidget);

    expect(find.text('Row: 3 sets'), findsNothing);
    await tapOn(t, find.text('Back'));
    expect(find.text('Row: 3 sets'), findsOneWidget);
    await tapOn(t, find.text('Shoulders'));
    expect(find.text(SystemCopy.muscleNone), findsOneWidget);
  });

  testWidgets('all on goal', (t) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      past: [
        trainedDay(1, [
          for (final m in Muscle.values) (m.name, ExerciseTag.muscles(m), 6),
        ]),
      ],
    );
    expect(find.text(SystemCopy.musclesDone), findsOneWidget);
    expect(find.textContaining('Cardio'), findsNothing);
    expect(find.textContaining('Not counted'), findsNothing);
  });

  testWidgets('a cleared day shows the verdict and no button', (t) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      day: trainedDay(0, [
        ('Row', _row, 3),
      ]).copyWith(directive: const SystemDirective().withVerdict('Noted.')),
    );
    expect(find.text('Noted.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a penalty owed is said instead of a button', (t) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      player: pagePlayer().copyWith(todayStatus: TodayStatus.penaltyZone),
    );
    expect(find.text(SystemCopy.startAfterPenalty), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('calories: estimate, average per training day, 7 or 30', (
    t,
  ) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      past: [
        trainedDay(1, [('Row', _row, 10)]),
        trainedDay(20, [('Row', _row, 10)]),
      ],
    );
    expect(find.text(SystemCopy.trainingKcalNote), findsOneWidget);
    expect(find.textContaining('over 1 training day'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.last30));
    expect(find.textContaining('over 2 training days'), findsOneWidget);
  });

  testWidgets('spoken labels for the bars', (t) async {
    final handle = t.ensureSemantics();
    await pumpPage(t, const TrainingScreen(), lib: lib);
    expect(find.bySemanticsLabel(RegExp('^Back: 0 of 6 sets')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('320 px wide at twice the text size fits', (t) async {
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      size: const Size(320, 6000),
      textScale: 2,
      past: [
        trainedDay(1, [('Row', _row, 3), ('A very long odd complex', null, 1)]),
      ],
    );
    expect(t.takeException(), isNull);
  });
}
