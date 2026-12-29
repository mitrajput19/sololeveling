import 'package:arise/domain/exercise_library.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/domain/progression.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/level_up_overlay.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetEventPresenting();
  });

  testWidgets('a level-up earned on the page shows there, once', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FeaturePage(
        title: 'Water',
        child: Consumer(
          builder: (_, ref, _) {
            ref.watch(gameControllerProvider);
            return TextButton(
              onPressed: () => ref
                  .read(gameControllerProvider.notifier)
                  .addWater(const WaterContainer('Tank', 4000)),
              child: const Text('drink'),
            );
          },
        ),
      ),
      lib: lib,
      player: pagePlayer().copyWith(totalXp: cumulativeXpForLevel(2) - 1),
    );
    expect(find.text('Water'), findsOneWidget);
    await tester.tap(find.text('drink'));
    await tester.pumpAndSettle();
    expect(find.byType(LevelUpOverlay), findsOneWidget);
    await tester.tap(find.text(SystemCopy.acknowledge));
    await tester.pumpAndSettle();
    expect(find.byType(LevelUpOverlay), findsNothing);
    expect(find.text('drink'), findsOneWidget);
  });
}
