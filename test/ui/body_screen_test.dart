import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/body/trend_panels.dart';
import 'package:arise/ui/screens/food/target_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

class _Weights extends PageHealth {
  _Weights(this.kg) : super(const {});
  final Map<LocalDate, double>? kg;
  @override
  Future<Map<LocalDate, double>> weights(LocalDate from, LocalDate to) async =>
      kg ?? (throw StateError('health'));
}

BodyCheck check(int back, double waist, double kg) =>
    BodyCheck(date: pageToday.addDays(-back), waistCm: waist, weightKg: kg);

/// 28 days of weigh-ins ending at 70 kg, [weekly] kg a week.
List<WeighIn> steady(double weekly) => [
  for (var i = 27; i >= 0; i--)
    WeighIn(date: pageToday.addDays(-i), weightKg: 70 - i * weekly / 7),
];

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<MemoryRepository> page(
    WidgetTester t, {
    List<WeighIn> own = const [],
    List<BodyCheck> checks = const [],
    Map<LocalDate, double>? health = const {},
    Size size = const Size(400, 4500),
    double textScale = 1,
  }) => pumpPage(
    t,
    const BodyScreen(),
    lib: lib,
    player: pagePlayer().copyWith(weighIns: own, bodyChecks: checks),
    health: _Weights(health),
    size: size,
    textScale: textScale,
  );
  final chart = find.byType(TrendChart);

  testWidgets('the line: down, holding, up, or what is missing', (t) async {
    for (final (own, line) in [
      (steady(-0.4), 'Down 0.4 kg a week.'),
      (steady(0), 'Holding.'),
      (steady(0.3), 'Up 0.3 kg a week.'),
      (
        steady(0).take(1).toList(),
        '3 more weigh-ins over 14 more days for a trend.',
      ),
      (steady(0).skip(20).toList(), '7 more days for a trend.'),
      (<WeighIn>[], SystemCopy.bodyFirst),
    ]) {
      await page(t, own: own);
      expect(find.text(line), findsOneWidget, reason: line);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('weigh in: comma, limits, replacing today', (t) async {
    final repo = await page(t);
    expect(chart, findsNothing);
    final field = find.byKey(const Key('weightField'));
    await tapOn(t, find.text(SystemCopy.weighIn));
    for (final bad in ['705', 'abc', '']) {
      await t.enterText(field, bad);
      await tapOn(t, find.text(SystemCopy.save));
      expect(find.text(SystemCopy.weightLimits), findsOneWidget, reason: bad);
    }
    await t.enterText(field, '70,5');
    await tapOn(t, find.text(SystemCopy.save));
    expect(field, findsNothing);
    expect(repo.player!.weighIns, const [
      WeighIn(date: pageToday, weightKg: 70.5),
    ]);
    expect(find.text('70.5 kg'), findsWidgets);
    expect(chart, findsNothing);
    await tapOn(t, find.text(SystemCopy.weighIn));
    expect(find.widgetWithText(TextField, '70.5'), findsOneWidget);
  });

  testWidgets('on a check day the check is the weight', (t) async {
    await page(t, checks: [check(0, 90, 70)]);
    expect(find.text(SystemCopy.weighIn), findsNothing);
    expect(find.text(SystemCopy.weightFromCheck), findsOneWidget);
  });

  testWidgets('chart over 30, 90 days or all, spoken', (t) async {
    final handle = t.ensureSemantics();
    await page(
      t,
      own: [
        WeighIn(date: pageToday.addDays(-200), weightKg: 80),
        WeighIn(date: pageToday.addDays(-10), weightKg: 72),
        const WeighIn(date: pageToday, weightKg: 71),
      ],
      health: {pageToday.addDays(-60): 75},
    );
    Finder spoken(String s) => find.bySemanticsLabel(s);
    expect(spoken('Weight on 2 days, from 72.0 to 71.0 kg'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.last90));
    expect(spoken('Weight on 3 days, from 75.0 to 71.0 kg'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.allDays));
    expect(spoken('Weight on 4 days, from 80.0 to 71.0 kg'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('forecast only while going down', (t) async {
    await page(
      t,
      own: steady(-0.4),
      checks: [check(15, 93, 71), check(8, 92, 70.6), check(1, 91, 70.2)],
    );
    expect(find.text('35 days left'), findsOneWidget);
    expect(find.textContaining('kg, ~86 cm'), findsOneWidget);
    expect(find.text(SystemCopy.ifContinues), findsOneWidget);
    expect(find.text('93.0 → 91.0 cm'), findsOneWidget);
    expect(find.text(SystemCopy.tooFast), findsNothing);
    await t.pumpWidget(const SizedBox());
    await page(t, own: steady(0.3));
    expect(find.text(SystemCopy.noForecastUp), findsOneWidget);
    expect(find.text(SystemCopy.ifContinues), findsNothing);
    await t.pumpWidget(const SizedBox());
    await page(t, own: steady(-1.5));
    expect(find.text(SystemCopy.tooFast), findsOneWidget);
  });

  testWidgets('after the date: the result, no countdown', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: ForecastPanel(
            player: pagePlayer().copyWith(
              bodyChecks: const [
                BodyCheck(
                  date: LocalDate(2026, 12, 1),
                  waistCm: 95,
                  weightKg: 73,
                ),
                BodyCheck(
                  date: LocalDate(2027, 1, 30),
                  waistCm: 88,
                  weightKg: 69,
                ),
              ],
            ),
            health: const {},
            today: const LocalDate(2027, 2, 3),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('73.0 → 69.0 kg, 95.0 → 88.0 cm'), findsOneWidget);
    expect(find.textContaining('days left'), findsNothing);
  });

  testWidgets('the check starts at the average; no offers maintenance', (
    t,
  ) async {
    final repo = await page(
      t,
      own: [
        WeighIn(date: pageToday.addDays(-2), weightKg: 71),
        WeighIn(date: pageToday.addDays(-1), weightKg: 70),
      ],
      checks: [check(7, 92, 73)],
    );
    expect(find.text(SystemCopy.bodyCheckBody), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.bodyCheckButton));
    expect(find.widgetWithText(TextField, '70.5'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.save));
    expect(find.text(SystemCopy.bodyCheckInvalid), findsOneWidget);
    await t.enterText(find.byKey(const Key('waistField')), '85,5');
    await tapOn(t, find.text(SystemCopy.no));
    await tapOn(t, find.text(SystemCopy.save));
    expect(
      repo.player!.bodyChecks.last,
      const BodyCheck(
        date: pageToday,
        waistCm: 85.5,
        weightKg: 70.5,
        bellyVisible: false,
      ),
    );
    expect(find.byType(TargetCard), findsOneWidget);
    expect(find.text('Next check on 4 Jan 2027.'), findsOneWidget);
  });

  testWidgets('entries: source, removal asks first', (t) async {
    final repo = await page(
      t,
      own: [WeighIn(date: pageToday.addDays(-1), weightKg: 170)],
      checks: [check(3, 92, 73)],
      health: {pageToday.addDays(-2): 72},
    );
    expect(find.text('27 Dec: 170.0 kg'), findsOneWidget);
    expect(find.text('26 Dec: 72.0 kg'), findsOneWidget);
    expect(find.text(SystemCopy.fromHealth), findsOneWidget);
    expect(find.text('25 Dec: 73.0 kg, waist 92.0 cm'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNWidgets(2));
    final remove = find.byTooltip('Remove 27 Dec: 170.0 kg');
    await tapOn(t, remove);
    await tapOn(t, find.text(SystemCopy.cancel));
    expect(repo.player!.weighIns, hasLength(1));
    await tapOn(t, remove);
    await tapOn(t, find.text(SystemCopy.removeEntry));
    expect(repo.player!.weighIns, isEmpty);
    expect(find.text('27 Dec: 170.0 kg'), findsNothing);
  });

  testWidgets('Health failing: own entries, no error', (t) async {
    await page(t, own: steady(-0.4), health: null);
    expect(find.text('Down 0.4 kg a week.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('320 px wide at twice the text size fits', (t) async {
    await page(
      t,
      size: const Size(320, 9000),
      textScale: 2,
      own: steady(-0.4),
      checks: [check(15, 93, 71), check(8, 92, 70.6), check(1, 91, 70.2)],
      health: {pageToday.addDays(-40): 75},
    );
    expect(t.takeException(), isNull);
    await tapOn(t, find.text(SystemCopy.bodyCheckButton));
    expect(t.takeException(), isNull);
  });

  WeighIn at(int back, double kg) =>
      WeighIn(date: pageToday.addDays(-back), weightKg: kg);

  testWidgets('going down, but nothing this week: asks to weigh in', (t) async {
    await page(t, own: [at(24, 71.6), at(18, 71), at(13, 70.5), at(8, 70)]);
    expect(find.text('Down 0.7 kg a week.'), findsOneWidget);
    expect(find.text(SystemCopy.forecastWeighIn), findsOneWidget);
    expect(find.text(SystemCopy.noForecastUp), findsNothing);
  });

  testWidgets('a waist forecast is not denied by the weight line', (t) async {
    final waist = [check(14, 93, 70), check(7, 92, 70), check(0, 91, 70)];
    await page(t, checks: waist);
    expect(find.text('~86 cm'), findsOneWidget);
    expect(find.text(SystemCopy.forecastNeeds), findsOneWidget);
    expect(SystemCopy.forecastNeeds, contains('weight'));
    expect(SystemCopy.noForecastUp, contains('No weight forecast'));
    expect(SystemCopy.noForecastHolding, contains('No weight forecast'));
  });

  testWidgets('only old weights: never "no weight yet"', (t) async {
    await page(t, own: [at(35, 70), at(30, 70)]);
    expect(find.text(SystemCopy.bodyFirst), findsNothing);
    expect(
      find.text('4 more weigh-ins over 14 more days for a trend.'),
      findsOneWidget,
    );
  });

  testWidgets('removing the latest check says what uses it', (t) async {
    await page(t, checks: [check(9, 93, 71), check(2, 92, 70)]);
    await tapOn(t, find.byIcon(Icons.close).first);
    expect(find.textContaining(SystemCopy.latestCheckUsed), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.cancel));
    await tapOn(t, find.byIcon(Icons.close).last);
    expect(find.textContaining(SystemCopy.latestCheckUsed), findsNothing);
  });
}
