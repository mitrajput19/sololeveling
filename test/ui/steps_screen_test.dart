import 'package:arise/core/local_date.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/ui/screens/steps_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  PageHealth health(HealthDay today) => PageHealth({
    pageToday: today,
    pageToday.addDays(-1): const HealthDay(steps: 9100, activeKcal: 300),
    pageToday.addDays(-2): const HealthDay(steps: 4900, activeKcal: 100),
  });

  testWidgets('steps to go, Apple calories first, own estimate beside', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const StepsScreen(),
      lib: lib,
      health: health(
        const HealthDay(
          steps: 6200,
          distanceKm: 4.4,
          activeKcal: 310,
          workouts: [(type: 'traditional_strength', minutes: 32)],
        ),
      ),
    );
    expect(find.text('1,800 steps to go'), findsOneWidget);
    expect(find.text('6,200 / 8,000 steps'), findsOneWidget);
    expect(find.text('310 kcal'), findsOneWidget);
    expect(find.textContaining('From your steps, about 162'), findsOneWidget);
    expect(find.text('4.4 km'), findsOneWidget);
    expect(find.textContaining('traditional strength, 32 min'), findsOneWidget);
    expect(find.textContaining('7,000 steps a day'), findsOneWidget);
    expect(find.textContaining('200 kcal a day'), findsOneWidget);
    expect(find.textContaining('9,100'), findsOneWidget);
  });

  testWidgets('goal reached; no calories is not zero; no weight, no estimate', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const StepsScreen(),
      lib: lib,
      player: pagePlayer().copyWith(bodyChecks: const []),
      health: health(const HealthDay(steps: 9000, distanceKm: 6)),
    );
    expect(find.text(SystemCopy.stepsDone), findsOneWidget);
    expect(find.text(SystemCopy.notRecorded), findsOneWidget);
    expect(find.textContaining('From your steps'), findsNothing);
  });

  testWidgets('without Apple calories the estimate stands alone', (t) async {
    await pumpPage(
      t,
      const StepsScreen(),
      lib: lib,
      health: health(const HealthDay(steps: 6200)),
    );
    expect(find.text('From your steps, about 162 kcal.'), findsOneWidget);
  });

  testWidgets('a minutes quest has its own row', (tester) async {
    await pumpPage(
      tester,
      const StepsScreen(),
      lib: lib,
      day: const DayRecord(
        date: pageToday,
        timeZone: 'IST',
        movement: Movement(minutes: 40, label: 'Cycle'),
      ),
      health: health(
        const HealthDay(steps: 100, workouts: [(type: 'biking', minutes: 10)]),
      ),
    );
    expect(find.text('Cycle'), findsOneWidget);
    expect(find.text('10 / 40 min'), findsOneWidget);
    expect(find.text('100 / 8,000 steps'), findsOneWidget);
  });

  testWidgets('not connected: Connect, then the numbers', (tester) async {
    final h = PageHealth({
      pageToday: const HealthDay(steps: 6200),
    }, access: false);
    await pumpPage(tester, const StepsScreen(), lib: lib, health: h);
    await tapOn(tester, find.text(SystemCopy.healthConnect));
    expect(find.text('1,800 steps to go'), findsOneWidget);
    expect(find.text(SystemCopy.healthConnect), findsNothing);
  });

  testWidgets('connected without data says so', (tester) async {
    await pumpPage(
      tester,
      const StepsScreen(),
      lib: lib,
      health: PageHealth({}),
    );
    expect(find.text(SystemCopy.stepsNoData), findsOneWidget);
    expect(find.text(SystemCopy.healthConnect), findsNothing);
  });

  testWidgets('30 days are read only when chosen; small screen fits', (
    tester,
  ) async {
    final h = health(const HealthDay(steps: 6200, activeKcal: 310));
    await pumpPage(
      tester,
      const StepsScreen(),
      lib: lib,
      health: h,
      size: const Size(320, 700),
      textScale: 2,
    );
    await tester.scrollUntilVisible(
      find.text(SystemCopy.last30),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    LocalDate back(int n) => pageToday.addDays(-n);
    expect(h.reads, contains(back(6)));
    expect(h.reads, isNot(contains(back(20))));
    await tapOn(tester, find.text(SystemCopy.last30));
    expect(h.reads, contains(back(29)));
    expect(tester.takeException(), isNull);
  });
}
