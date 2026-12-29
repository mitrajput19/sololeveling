import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/extra_quest_card.dart';
import 'package:arise/ui/screens/fuel_card.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Brain extends NoopSystemBrain {
  const _Brain(this.kcal);
  final int? kcal;
  @override
  bool get enabled => true;
  @override
  Future<FuelReply?> fuel(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async => kcal == null
      ? null
      : FuelReply(
          estimate: context.containsKey('meal')
              ? MealEstimate(
                  low: kcal! - 100,
                  high: kcal! + 100,
                  items: [
                    MealItem(
                      name: 'Food',
                      portion: '1',
                      kcal: kcal!,
                      proteinG: 40,
                    ),
                  ],
                )
              : null,
          advice: '3 rotis, bhaji and dal fit.',
          swaps: const [
            FoodSwap(
              product: 'Amul High Protein Paneer',
              why: 'Replaces regular paneer. Check the label.',
            ),
          ],
        );
}

void main() {
  final now = DateTime(2026, 12, 28, 13);
  const today = LocalDate(2026, 12, 28);
  const profile = BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male);
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<MemoryRepository> pump(
    WidgetTester tester, {
    int? kcal = 1000,
    BodyProfile? body = profile,
    double width = 400,
  }) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MemoryRepository()
      ..player = PlayerState.initial(now).copyWith(
        profile: body,
        bodyChecks: const [BodyCheck(date: today, waistCm: 94, weightKg: 70.5)],
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(FixedClock(now)),
          repositoryProvider.overrideWithValue(repo),
          libraryProvider.overrideWith((ref) async => lib),
          systemBrainProvider.overrideWithValue(_Brain(kcal)),
        ],
        child: MaterialApp(
          theme: ariseTheme(useGoogleFonts: false),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer(
                builder: (_, ref, _) {
                  final v = ref.watch(gameControllerProvider).value;
                  if (v == null) return const SizedBox();
                  return Column(
                    children: [
                      FuelCard(view: v),
                      if (v.today.extraQuest != null && !v.today.extraDeclined)
                        ExtraQuestCard(view: v),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  Future<void> log(WidgetTester t, String text) async {
    await tap(t, SystemCopy.fuelLog);
    await t.enterText(find.byKey(const Key('mealField')), text);
    await tap(t, SystemCopy.save);
  }

  testWidgets('no profile: set it up, with field errors, then a target', (
    tester,
  ) async {
    final repo = await pump(tester, body: null);
    expect(find.text(SystemCopy.fuelNeedsProfile), findsOneWidget);
    await tap(tester, SystemCopy.profileButton);
    await tester.enterText(find.byKey(const Key('heightField')), '5.8');
    await tap(tester, SystemCopy.save);
    expect(find.text(SystemCopy.heightError), findsOneWidget);
    expect(find.text(SystemCopy.ageError), findsOneWidget);
    await tester.enterText(find.byKey(const Key('heightField')), '172,7');
    await tester.enterText(find.byKey(const Key('ageField')), '25');
    await tap(tester, SystemCopy.save);
    expect(find.text('0 / 1,750 kcal'), findsOneWidget);
    expect(repo.player!.profile, profile);
  });

  testWidgets('logging shows the meal, what is left, advice and products', (
    tester,
  ) async {
    await pump(tester);
    await log(tester, '3 rotis and paneer');
    expect(find.text('1,000 / 1,750 kcal'), findsOneWidget);
    expect(find.text('750 kcal left today'), findsOneWidget);
    expect(find.textContaining('Full-day burn ~1,99'), findsOneWidget);
    expect(find.text('900-1,100 kcal, 40 g protein'), findsOneWidget);
    expect(find.text('Protein: 40 / 113 g'), findsOneWidget);
    expect(find.text('3 rotis, bhaji and dal fit.'), findsOneWidget);
    expect(find.text('Amul High Protein Paneer'), findsOneWidget);
    await tester.tap(find.byTooltip(SystemCopy.fuelDelete));
    await tester.pumpAndSettle();
    expect(find.text('0 / 1,750 kcal'), findsOneWidget);
    expect(find.text('Amul High Protein Paneer'), findsNothing);
  });

  testWidgets('over the target is said in words', (tester) async {
    await pump(tester, kcal: 2000);
    await log(tester, 'thali');
    expect(find.textContaining('Over by 250 kcal'), findsOneWidget);
  });

  testWidgets('extra quest: shown when over, ticked off, or skipped', (
    tester,
  ) async {
    await pump(tester, kcal: 2000, width: 320);
    expect(find.text(SystemCopy.extraTitle), findsNothing);
    await log(tester, 'thali');
    expect(find.text(SystemCopy.extraTitle), findsOneWidget);
    expect(find.text('Brisk Walk'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^20 min, ~\d+ kcal$')), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(find.text(SystemCopy.extraDone), findsOneWidget);
    expect(find.text(SystemCopy.extraSkip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('extra quest: Not today hides it', (tester) async {
    await pump(tester, kcal: 2000);
    await log(tester, 'thali');
    await tester.ensureVisible(find.text(SystemCopy.extraSkip));
    await tap(tester, SystemCopy.extraSkip);
    expect(find.text(SystemCopy.extraTitle), findsNothing);
  });

  testWidgets('no answer: labelled, not zero; blank text refused', (
    tester,
  ) async {
    await pump(tester, kcal: null);
    await log(tester, ' ');
    expect(find.text(SystemCopy.fuelFieldError), findsOneWidget);
    await tester.enterText(find.byKey(const Key('mealField')), 'poha');
    await tap(tester, SystemCopy.save);
    expect(find.text(SystemCopy.fuelUncounted), findsOneWidget);
    await tap(tester, SystemCopy.fuelSuggest);
    expect(find.text(SystemCopy.fuelNoAnswer), findsOneWidget);
  });

  testWidgets('320 dp wide: suggestion and long meal do not overflow', (
    tester,
  ) async {
    await pump(tester, width: 320);
    await tap(tester, SystemCopy.fuelSuggest);
    expect(find.text('3 rotis, bhaji and dal fit.'), findsOneWidget);
    await log(tester, 'Tiffin with 3 rotis, bhindi bhaji, rice and dal ' * 4);
    expect(tester.takeException(), isNull);
  });
}
