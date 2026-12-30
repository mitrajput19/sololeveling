import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/ui/screens/settings_screen.dart';
import 'package:arise/ui/screens/water/water_screen.dart';
import 'package:arise/ui/widgets/day_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

/// A day of drinks as (hour, name, ml). It is 13:00 on [pageToday]: 40% of
/// the 2,500 ml target, so 1,000 ml, is on pace.
DayRecord drinks(int back, List<(int, String, int)> list) {
  final d = pageToday.addDays(-back);
  return DayRecord(
    date: d,
    timeZone: 'IST',
    water: [
      for (final (h, name, ml) in list)
        WaterEntry(
          container: name,
          ml: ml,
          at: DateTime(d.year, d.month, d.day, h, 5),
        ),
    ],
  );
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<MemoryRepository> page(
    WidgetTester t, {
    List<DayRecord> days = const [],
    Size size = const Size(400, 2600),
    double textScale = 1,
  }) => pumpPage(
    t,
    const WaterScreen(),
    lib: lib,
    past: days,
    size: size,
    textScale: textScale,
  );

  testWidgets('the pace line', (t) async {
    for (final (ml, line) in [
      (1000, SystemCopy.waterOnPace),
      (700, '300 ml behind pace. One Home glass or so.'),
      (600, '400 ml behind pace. One Home glass or so.'),
      (50, '950 ml behind pace. One Office bottle or so.'),
      (2600, SystemCopy.waterDone),
    ]) {
      await page(
        t,
        days: [
          drinks(0, [(9, 'Jug', ml)]),
        ],
      );
      expect(find.text(line), findsOneWidget, reason: '$ml');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('add by container, remove any one drink', (t) async {
    await page(
      t,
      days: [
        drinks(0, [(8, 'Office bottle', 750), (11, 'Home glass', 300)]),
      ],
    );
    expect(find.text('1.1 / 2.5 L'), findsOneWidget);
    double y(String s) => t.getTopLeft(find.text(s)).dy;
    expect(y('11:05'), lessThan(y('08:05')));
    await tapOn(
      t,
      find.byTooltip(SystemCopy.waterRemove('Office bottle', '08:05')),
    );
    expect(find.text('08:05'), findsNothing);
    expect(find.text('0.3 / 2.5 L'), findsOneWidget);
    await tapOn(t, find.text('+ Office bottle'));
    expect(find.text('1.1 / 2.5 L'), findsOneWidget);
    expect(find.text('13:00'), findsOneWidget);
  });

  testWidgets('history: average and days on target, 7 or 30', (t) async {
    await page(
      t,
      days: [
        drinks(1, [(9, 'Jug', 3000)]),
        drinks(2, [(9, 'Jug', 1000)]),
        drinks(20, [(9, 'Jug', 2000)]),
      ],
    );
    expect(
      find.text('Average 2,000 ml. On target 1 of 2 days.'),
      findsOneWidget,
    );
    expect(find.text('28 Dec: not logged, target 2,500'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.last30));
    expect(
      find.text('Average 2,000 ml. On target 1 of 3 days.'),
      findsOneWidget,
    );
  });

  testWidgets('nothing logged: said, and no chart', (t) async {
    await page(t);
    expect(find.text(SystemCopy.waterNoDrinks), findsOneWidget);
    expect(find.text(SystemCopy.waterNoHistory), findsOneWidget);
    expect(find.byType(DayBars), findsNothing);
  });

  testWidgets('containers are edited in Settings', (t) async {
    await page(t);
    await tapOn(t, find.text(SystemCopy.editContainers));
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('spoken progress', (t) async {
    final handle = t.ensureSemantics();
    await page(
      t,
      days: [
        drinks(0, [(9, 'Jug', 700)]),
      ],
    );
    expect(
      find.bySemanticsLabel('0.7 / 2.5 L, 300 ml behind pace'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('320 px wide at twice the text size fits', (t) async {
    await page(
      t,
      size: const Size(320, 6000),
      textScale: 2,
      days: [
        drinks(0, [(8, 'A very long container name', 750)]),
        drinks(1, [(8, 'Jug', 2750)]),
      ],
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('only today logged: its bar, and no average yet', (t) async {
    await page(
      t,
      days: [
        drinks(0, [(9, 'Jug', 300)]),
      ],
    );
    expect(find.byType(DayBars), findsOneWidget);
    expect(find.text(SystemCopy.waterNoAverage), findsOneWidget);
    expect(find.text(SystemCopy.waterNoHistory), findsNothing);
  });
}
