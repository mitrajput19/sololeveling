import 'package:arise/core/local_date.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/extra_quest.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/ui/screens/appeal_screen.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:arise/ui/screens/home_screen.dart';
import 'package:arise/ui/screens/steps_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:arise/ui/screens/water/water_screen.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'food_screen_test.dart' show foodMeal;
import 'page_harness.dart';
import 'training_screen_test.dart' show trainedDay;

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  PageHealth health({bool access = true, bool supported = true}) => PageHealth(
    {pageToday: const HealthDay(steps: 6200)},
    access: access,
    supported: supported,
  );
  DayRecord day({List<Meal> meals = const [], DayOutcome? outcome}) =>
      DayRecord(
        date: pageToday,
        timeZone: 'IST',
        meals: meals,
        outcome: outcome,
      );
  const food = Key('tile-food'), steps = Key('tile-steps');
  const water = Key('tile-water'), body = Key('tile-body');
  const training = Key('tile-training');
  Finder inTile(Key k, String text) =>
      find.descendant(of: find.byKey(k), matching: find.text(text));

  testWidgets('four tiles with today in numbers; no old cards', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      health: health(),
      day: day(meals: [foodMeal('thali', 1240)]),
    );
    expect(inTile(food, '1,240 / 1,750'), findsOneWidget);
    expect(inTile(steps, '6,200'), findsOneWidget);
    expect(inTile(water, '0.0 / 2.5 L'), findsOneWidget);
    expect(inTile(body, '70.5 kg'), findsOneWidget);
    for (final old in [
      SystemCopy.mealsToday,
      SystemCopy.waterTitle,
      SystemCopy.dietTitle,
      SystemCopy.bodyCheckTitle,
      SystemCopy.appealTitle,
    ]) {
      expect(find.text(old), findsNothing);
    }
  });

  for (final (key, page) in [
    (food, FoodScreen),
    (steps, StepsScreen),
    (water, WaterScreen),
    (body, BodyScreen),
    (training, TrainingScreen),
  ]) {
    testWidgets('$key opens $page', (t) async {
      await pumpPage(t, const HomeScreen(), lib: lib, health: health());
      await tapOn(t, find.byKey(key));
      expect(find.byType(page), findsOneWidget);
    });
  }

  testWidgets('training: full width above the others, spoken', (t) async {
    final handle = t.ensureSemantics();
    await pumpPage(t, const HomeScreen(), lib: lib, health: health());
    expect(inTile(training, SystemCopy.tileNothing), findsOneWidget);
    final top = t.getRect(find.byKey(training));
    final left = t.getRect(find.byKey(food));
    final right = t.getRect(find.byKey(steps));
    expect(top.bottom, lessThan(left.top));
    expect(top.width, right.right - left.left);
    expect(left.top, right.top);
    expect(
      find.bySemanticsLabel(RegExp('^Training: Nothing trained in 7 days')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('training: what is furthest behind, or all on goal', (t) async {
    List<(String, ExerciseTag?, int)> sets(int back) => [
      for (final m in Muscle.values)
        (m.name, ExerciseTag.muscles(m), m == Muscle.back ? back : 6),
    ];
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      past: [trainedDay(1, sets(4))],
    );
    expect(inTile(training, 'Back 4 / 6'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      past: [trainedDay(1, sets(6))],
    );
    expect(inTile(training, SystemCopy.tileAllGoal), findsOneWidget);
  });

  testWidgets('steps: Connect without access; absent where unsupported', (
    t,
  ) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      health: health(access: false),
    );
    expect(inTile(steps, SystemCopy.tileConnect), findsOneWidget);
  });

  testWidgets('steps tile is absent where unsupported', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      health: health(supported: false),
    );
    expect(find.byKey(steps), findsNothing);
    expect(find.byKey(body), findsOneWidget);
  });

  testWidgets('water + adds the first container and stays on Home', (t) async {
    final repo = await pumpPage(t, const HomeScreen(), lib: lib);
    await tapOn(t, find.byTooltip(SystemCopy.waterAdd('Office bottle')));
    expect(find.byType(WaterScreen), findsNothing);
    expect(
      repo.days[pageToday]!.water.single.ml,
      defaultWaterContainers.first.ml,
    );
    expect(inTile(water, '0.8 / 2.5 L'), findsOneWidget);
  });

  testWidgets('food tile says a target is waiting', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      player: pagePlayer().copyWith(
        targetSuggestion: const TargetSuggestion(
          from: 1750,
          kcal: 1900,
          reason: 'Losing too fast.',
          date: LocalDate(2026, 12, 28),
        ),
      ),
    );
    expect(inTile(food, SystemCopy.tileTarget), findsOneWidget);
  });

  testWidgets('food tile says an extra quest is waiting', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      day: day(
        meals: [foodMeal('feast', 2100)],
      ).copyWith(extraQuest: extraWalk()),
    );
    expect(inTile(food, SystemCopy.tileExtra), findsOneWidget);
  });

  testWidgets('body tile: Check due when a week has passed', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      player: pagePlayer().copyWith(
        bodyChecks: [
          BodyCheck(date: pageToday.addDays(-7), waistCm: 94, weightKg: 70.5),
        ],
      ),
    );
    expect(inTile(body, SystemCopy.tileCheckDue), findsOneWidget);
  });

  testWidgets("Can't train today? opens the appeal", (t) async {
    await pumpPage(t, const HomeScreen(), lib: lib);
    await tapOn(t, find.text(SystemCopy.appealPage));
    expect(find.byType(AppealScreen), findsOneWidget);
  });

  for (final (outcome, shown) in [
    (DayOutcome.excused, true),
    (DayOutcome.cleared, false),
  ]) {
    testWidgets("Can't train today? on a ${outcome.name} day: $shown", (
      t,
    ) async {
      await pumpPage(
        t,
        const HomeScreen(),
        lib: lib,
        day: day(outcome: outcome),
      );
      expect(
        find.text(SystemCopy.appealPage),
        shown ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('large text: one column, nothing overflows', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      health: health(),
      size: const Size(320, 4000),
      textScale: 1.6,
    );
    expect(t.takeException(), isNull);
    expect(
      t.getTopLeft(find.byKey(steps)).dy,
      greaterThan(t.getBottomLeft(find.byKey(food)).dy),
    );
  });

  testWidgets('normal text: two per row', (t) async {
    await pumpPage(t, const HomeScreen(), lib: lib, health: health());
    expect(
      t.getTopLeft(find.byKey(steps)).dy,
      t.getTopLeft(find.byKey(food)).dy,
    );
  });

  testWidgets('each tile has a spoken label', (t) async {
    final handle = t.ensureSemantics();
    await pumpPage(t, const HomeScreen(), lib: lib, health: health());
    for (final label in ['Food', 'Steps', 'Water', 'Body']) {
      expect(find.bySemanticsLabel(RegExp('^$label: ')), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('water says how far behind; body shows the average', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      health: health(),
      player: pagePlayer().copyWith(
        weighIns: [WeighIn(date: pageToday.addDays(-1), weightKg: 71.5)],
      ),
    );
    expect(inTile(water, '1,000 ml behind'), findsOneWidget);
    expect(inTile(body, '71.0 kg'), findsOneWidget);
    expect(inTile(body, SystemCopy.tileAverage), findsOneWidget);
    await tapOn(t, find.byIcon(Icons.add_circle_outline));
    await tapOn(t, find.byIcon(Icons.add_circle_outline));
    expect(inTile(water, '1.0 L to go'), findsOneWidget);
  });

  testWidgets('body: the last weight when the week has none', (t) async {
    await pumpPage(
      t,
      const HomeScreen(),
      lib: lib,
      player: pagePlayer().copyWith(
        bodyChecks: const [],
        weighIns: [WeighIn(date: pageToday.addDays(-10), weightKg: 72)],
      ),
    );
    expect(inTile(body, SystemCopy.tileCheckDue), findsOneWidget);
    expect(inTile(body, '72.0 kg'), findsOneWidget);
  });
}
