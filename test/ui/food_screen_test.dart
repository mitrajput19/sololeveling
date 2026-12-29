import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/extra_quest.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

Meal foodMeal(String text, int? kcal, {int protein = 40, String? id}) => Meal(
  id: id ?? text,
  text: text,
  at: pageNow,
  estimate: kcal == null
      ? null
      : MealEstimate(
          low: kcal - 100,
          high: kcal + 100,
          items: [
            MealItem(
              name: 'Roti',
              portion: '3 pieces',
              kcal: kcal,
              proteinG: protein,
            ),
          ],
        ),
);

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  DayRecord day(List<Meal> meals, {QuestPlan? extra}) => DayRecord(
    date: pageToday,
    timeZone: 'IST',
    meals: meals,
    extraQuest: extra,
  );

  testWidgets('one plain line, then should eat, eaten and left', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      day: day([foodMeal('3 rotis', 1090, protein: 68)]),
    );
    expect(find.text('660 kcal left, 45 g protein to go'), findsOneWidget);
    for (final (label, value) in [
      (SystemCopy.foodShouldEat, '1,750'),
      (SystemCopy.foodEaten, '1,090'),
      (SystemCopy.foodLeft, '660'),
    ]) {
      expect(find.text(label), findsOneWidget);
      expect(find.text(value), findsOneWidget);
    }
    expect(find.text('Protein: 68 / 113 g'), findsOneWidget);
    expect(find.textContaining('Full-day burn ~'), findsOneWidget);
  });

  testWidgets('over the target is said in words', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      day: day([foodMeal('thali', 2000, protein: 120)]),
    );
    expect(find.textContaining('250 kcal over'), findsOneWidget);
    expect(find.text(SystemCopy.foodOver), findsOneWidget);
  });

  testWidgets('no profile, then no weight: asked for, eaten still shown', (
    tester,
  ) async {
    final p = pagePlayer();
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      player: PlayerState.fromJson(p.toJson()..remove('profile')),
      day: day([foodMeal('poha', 300)]),
    );
    expect(find.text('300 kcal eaten'), findsOneWidget);
    await tapOn(tester, find.text(SystemCopy.profileButton));
    await tester.enterText(find.byKey(const Key('heightField')), '5.8');
    await tapOn(tester, find.text(SystemCopy.save));
    expect(find.text(SystemCopy.heightError), findsOneWidget);
    expect(find.text(SystemCopy.ageError), findsOneWidget);
    await tester.enterText(find.byKey(const Key('heightField')), '172,7');
    await tester.enterText(find.byKey(const Key('ageField')), '25');
    await tapOn(tester, find.text(SystemCopy.save));
    expect(find.text('1,750'), findsOneWidget);
  });

  testWidgets('no weight asks for a body check', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      player: pagePlayer().copyWith(bodyChecks: const []),
    );
    expect(find.text(SystemCopy.fuelNeedsWeight), findsOneWidget);
  });

  testWidgets('a meal opens to its foods, can be edited and deleted', (
    tester,
  ) async {
    final repo = await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      day: day([foodMeal('3 rotis', 1000), foodMeal('chai', null)]),
    );
    expect(find.text('900-1,100 kcal, 40 g protein'), findsOneWidget);
    expect(find.text(SystemCopy.fuelUncounted), findsOneWidget);
    expect(find.textContaining('3 pieces'), findsNothing);
    await tapOn(tester, find.text('3 rotis'));
    expect(find.textContaining('Roti, 3 pieces'), findsOneWidget);

    await tapOn(tester, find.byTooltip(SystemCopy.fuelDelete).first);
    expect(repo.days[pageToday]!.meals.single.text, 'chai');
    await tapOn(tester, find.byTooltip(SystemCopy.fuelEdit));
    await tester.enterText(find.byKey(const Key('mealField')), ' ');
    await tapOn(tester, find.text(SystemCopy.save));
    expect(find.text(SystemCopy.fuelFieldError), findsOneWidget);
    await tester.enterText(find.byKey(const Key('mealField')), '2 chai');
    await tapOn(tester, find.text(SystemCopy.save));
    expect(repo.days[pageToday]!.meals.single.text, '2 chai');
  });

  testWidgets('without AI: Log a meal, extra quest, diet switches', (
    tester,
  ) async {
    final repo = await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      day: day([foodMeal('feast', 2000)], extra: extraWalk()),
    );
    expect(find.text('Brisk Walk'), findsOneWidget);
    await tapOn(tester, find.byType(CheckboxListTile));
    expect(find.text(SystemCopy.extraDone), findsOneWidget);
    await tapOn(tester, find.text(SystemCopy.dietNoSugar));
    expect(repo.days[pageToday]!.diet!.noSugar, isTrue);
    await tapOn(tester, find.text(SystemCopy.fuelLog));
    await tester.enterText(find.byKey(const Key('mealField')), 'poha');
    await tapOn(tester, find.text(SystemCopy.save));
    expect(repo.days[pageToday]!.meals, hasLength(2));
  });

  testWidgets('extra quest: Not today hides it', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      day: day([foodMeal('feast', 2000)], extra: extraWalk()),
    );
    await tapOn(tester, find.text(SystemCopy.extraSkip));
    expect(find.text(SystemCopy.extraTitle), findsNothing);
  });

  testWidgets('history names the days it used; 7 or 30', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      past: [
        for (final (back, kcal) in [(1, 1600), (2, 1800), (20, 2600)])
          DayRecord(
            date: pageToday.addDays(-back),
            timeZone: 'IST',
            outcome: DayOutcome.cleared,
            targetKcal: 1750,
            meals: [foodMeal('m$back', kcal)],
          ),
      ],
    );
    expect(find.textContaining('Average 1,700 of 1,750 kcal'), findsOneWidget);
    expect(find.textContaining('2 days'), findsOneWidget);
    await tapOn(tester, find.text(SystemCopy.last30));
    expect(find.textContaining('Average 2,000 of 1,750 kcal'), findsOneWidget);
    expect(tester.widget<DayBars>(find.byType(DayBars)).days, hasLength(30));
  });

  group('target suggestion', () {
    PlayerState player() => pagePlayer().copyWith(
      targetSuggestion: const TargetSuggestion(
        from: 1750,
        kcal: 1900,
        reason: 'Losing too fast.',
        date: pageToday,
      ),
    );

    testWidgets('accept changes the target', (tester) async {
      await pumpPage(tester, const FoodScreen(), lib: lib, player: player());
      expect(find.text('1,750 → 1,900 kcal'), findsOneWidget);
      expect(find.text('Losing too fast.'), findsOneWidget);
      await tapOn(tester, find.text(SystemCopy.targetAccept));
      // Should eat and, with nothing eaten, left.
      expect(find.text('1,900'), findsNWidgets(2));
      expect(find.text('Losing too fast.'), findsNothing);
    });

    testWidgets('keep hides it', (tester) async {
      final repo = await pumpPage(
        tester,
        const FoodScreen(),
        lib: lib,
        player: player(),
      );
      await tapOn(tester, find.text('Keep 1,750'));
      expect(find.text('Losing too fast.'), findsNothing);
      expect(repo.player!.acceptedKcal, isNull);
    });
  });

  testWidgets('320 px wide at twice the text size fits', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      size: const Size(320, 640),
      textScale: 2,
      player: pagePlayer().copyWith(
        targetSuggestion: const TargetSuggestion(
          from: 1750,
          kcal: 1900,
          reason: 'Losing too fast.',
          date: pageToday,
        ),
      ),
      day: day([
        foodMeal('Tiffin with 3 rotis, bhindi bhaji, rice and dal ' * 3, 2000),
      ], extra: extraWalk()),
    );
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
