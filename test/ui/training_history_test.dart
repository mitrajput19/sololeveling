import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/domain/training_history.dart';
import 'package:arise/ui/screens/day_detail_screen.dart';
import 'package:arise/ui/screens/training/exercise_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:arise/ui/widgets/goal_card.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

/// A cleared day of Rows with these reps.
DayRecord rows(int back, List<int> reps, {String name = 'Row'}) => DayRecord(
  date: pageToday.addDays(-back),
  timeZone: 'IST',
  outcome: DayOutcome.cleared,
  quest: QuestPlan(
    kind: QuestKind.normal,
    focus: Focus.pull,
    sets: [
      for (final r in reps)
        ExerciseSet(
          exerciseId: 'ai:$name',
          name: name,
          targetReps: 10,
          loggedReps: r,
        ),
    ],
    estimatedMinutes: 30,
  ),
);

/// The Player who trained [days], with their records, since [since].
PlayerState trained(List<DayRecord> days, {DateTime? since}) {
  var records = const <String, ExerciseRecord>{};
  for (final d in [...days]..sort((a, b) => a.date.compareTo(b.date))) {
    records = applyQuest(records, d.quest!, d.date, (s) => s.name!);
  }
  return pagePlayer().copyWith(
    records: records,
    createdAt: since ?? DateTime(2026, 11, 1, 12),
  );
}

/// Reads from before the loaded 60 days fail while [broken].
class _Flaky extends MemoryRepository {
  bool broken = true;

  /// Answers from the phone's incomplete copy instead of failing.
  bool partial = false;
  @override
  Future<SavedDays> loadHistory({required LocalDate from}) async => partial
      ? (
          days: await super.loadDays(from: pageToday.addDays(-80)),
          complete: false,
        )
      : (days: await loadDays(from: from), complete: true);
  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) {
    if (broken && from.compareTo(pageToday.addDays(-61)) < 0) {
      return Future.error(StateError('offline'));
    }
    return super.loadDays(from: from);
  }
}

const _tall = Size(400, 4000);
final _june = DateTime(2026, 6, 1, 12);

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> page(
    WidgetTester t,
    List<DayRecord> past, {
    Widget child = const TrainingScreen(),
    DateTime? since,
    MemoryRepository? repo,
    Size size = _tall,
    double textScale = 1,
  }) => pumpPage(
    t,
    child,
    lib: lib,
    past: past,
    player: trained(past, since: since),
    repository: repo,
    size: size,
    textScale: textScale,
  );

  testWidgets('five exercises, newest first, the rest on demand', (t) async {
    await page(t, [
      for (var i = 1; i <= 7; i++) rows(i, [10 + i], name: 'Move $i'),
      rows(9, [8], name: 'Move 1'),
    ]);
    expect(find.text('Move 1'), findsOneWidget);
    expect(find.text('8 → 11 reps, best 11'), findsOneWidget);
    expect(find.text('Move 5'), findsOneWidget);
    expect(find.text('Move 6'), findsNothing);
    await tapOn(t, find.text(SystemCopy.allExercises));
    expect(find.text('Move 7'), findsOneWidget);
  });

  testWidgets('an exercise opens with every session', (t) async {
    final handle = t.ensureSemantics();
    await page(t, [
      rows(9, [8, 7]),
      rows(5, [14, 12]),
      rows(1, [12, 10]),
    ]);
    await tapOn(t, find.text('Row'));
    expect(find.byType(ExerciseScreen), findsOneWidget);
    expect(find.text('Best ever: 14 reps'), findsOneWidget);
    expect(find.text('14, 12 reps'), findsOneWidget);
    expect(find.text('8, 7 reps'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Best set of 3 sessions, from 8 to 12 reps, highest 14',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('one session: numbers and no line', (t) async {
    await page(t, [
      rows(1, [12]),
    ], child: const ExerciseScreen(recordKey: 'row'));
    expect(find.text('12 reps'), findsOneWidget);
    expect(find.text(SystemCopy.oneSession), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is LinesPainter,
      ),
      findsNothing,
    );
  });

  testWidgets('the last 7 sessions, each opens its day', (t) async {
    await page(t, [
      for (var i = 1; i <= 9; i++) rows(i, [10, 10]),
    ]);
    expect(find.textContaining('2 sets, ~'), findsNWidgets(7));
    expect(find.text('27 Dec: Pull'), findsOneWidget);
    expect(find.text('20 Dec: Pull'), findsNothing);
    await tapOn(t, find.text(SystemCopy.showOlder));
    expect(find.text('19 Dec: Pull'), findsOneWidget);
    expect(find.text(SystemCopy.showOlder), findsNothing);
    await tapOn(t, find.text('27 Dec: Pull'));
    expect(find.byType(DayDetailScreen), findsOneWidget);
  });

  testWidgets('an assessment is called one', (t) async {
    await page(t, [
      rows(1, [10]).copyWith(
        quest: buildAssessment(lib).copyWith(sets: rows(1, [10]).quest!.sets),
      ),
    ]);
    expect(find.text('27 Dec: Hunter Assessment'), findsOneWidget);
  });

  testWidgets('older than 60 days: read on demand, opens in full', (t) async {
    await page(t, [
      rows(1, [12]),
      rows(100, [5]),
    ], since: _june);
    expect(find.text('19 Sep: Pull'), findsNothing);
    await tapOn(t, find.text(SystemCopy.showOlder));
    await tapOn(t, find.text('19 Sep: Pull'));
    expect(find.text(SystemCopy.dayNoRecord), findsNothing);
    expect(find.textContaining('5 reps'), findsOneWidget);
  });

  testWidgets('older days unreadable: says so, Retry works', (t) async {
    final repo = _Flaky();
    await page(
      t,
      [
        rows(1, [12]),
        rows(100, [5]),
      ],
      since: _june,
      repo: repo,
    );
    await tapOn(t, find.text(SystemCopy.showOlder));
    expect(find.text(SystemCopy.olderFailed), findsOneWidget);
    expect(find.text('27 Dec: Pull'), findsOneWidget);
    repo.broken = false;
    await tapOn(t, find.text(SystemCopy.chatRetry));
    expect(find.text(SystemCopy.olderFailed), findsNothing);
    expect(find.text('19 Sep: Pull'), findsOneWidget);
  });

  testWidgets('an exercise offline still shows its last sessions', (t) async {
    final repo = _Flaky();
    await page(
      t,
      [
        rows(90, [6]),
        rows(100, [5]),
      ],
      since: _june,
      repo: repo,
      child: const ExerciseScreen(recordKey: 'row'),
    );
    expect(find.text(SystemCopy.olderFailed), findsOneWidget);
    expect(find.text('5 reps'), findsOneWidget);
    repo.broken = false;
    await tapOn(t, find.text(SystemCopy.chatRetry));
    expect(find.text(SystemCopy.olderFailed), findsNothing);
    expect(find.text('6 reps'), findsOneWidget);
  });

  testWidgets('nothing yet: said, no dead buttons', (t) async {
    await page(t, const []);
    expect(find.text(SystemCopy.noRecords), findsOneWidget);
    expect(find.text(SystemCopy.noSessions), findsOneWidget);
    expect(find.text(SystemCopy.showOlder), findsNothing);
    expect(find.text(SystemCopy.allExercises), findsNothing);
  });

  testWidgets('320 px wide at twice the text size fits', (t) async {
    const small = Size(320, 9000);
    final past = [
      for (var i = 1; i <= 9; i++)
        rows(i, [10, 9, 8, 7, 6, 5], name: 'A very long exercise name'),
    ];
    await page(t, past, size: small, textScale: 2);
    expect(t.takeException(), isNull);
    await tapOn(t, find.text('A very long exercise name').first);
    expect(find.byType(ExerciseScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('an incomplete copy is shown, said, and read again', (t) async {
    final repo = _Flaky()..partial = true;
    await page(
      t,
      [
        rows(1, [12]),
        rows(70, [7]),
        rows(100, [5]),
      ],
      since: _june,
      repo: repo,
    );
    await tapOn(t, find.text(SystemCopy.showOlder));
    expect(find.text('19 Oct: Pull'), findsOneWidget);
    expect(find.text('19 Sep: Pull'), findsNothing);
    expect(find.text(SystemCopy.olderFailed), findsOneWidget);
    repo
      ..partial = false
      ..broken = false;
    await tapOn(t, find.text(SystemCopy.chatRetry));
    expect(find.text(SystemCopy.olderFailed), findsNothing);
    expect(find.text('19 Sep: Pull'), findsOneWidget);
  });

  testWidgets('opened lists stay open after scrolling away', (t) async {
    await page(t, [
      for (var i = 1; i <= 25; i++) rows(i, [10]),
    ], size: const Size(390, 844));
    await t.scrollUntilVisible(find.text(SystemCopy.showOlder), 400);
    await tapOn(t, find.text(SystemCopy.showOlder));
    final list = find.byType(Scrollable).first;
    await t.fling(list, const Offset(0, 6000), 8000);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('3 Dec: Pull'), 400);
    expect(find.text('3 Dec: Pull'), findsOneWidget);
  });

  testWidgets('a day shows the same calories in the list and opened', (
    t,
  ) async {
    final day = rows(10, [10, 10, 10, 10]);
    await pumpPage(
      t,
      const TrainingScreen(),
      lib: lib,
      past: [day],
      size: _tall,
      player: trained([day]).copyWith(
        bodyChecks: [
          BodyCheck(date: pageToday.addDays(-5), waistCm: 100, weightKg: 120),
          const BodyCheck(date: pageToday, waistCm: 90, weightKg: 60),
        ],
      ),
    );
    final row = t.widget<Text>(find.textContaining('4 sets, ~')).data!;
    final kcal = RegExp('~([0-9,]+) kcal').firstMatch(row)![0]!;
    await tapOn(t, find.text('18 Dec: Pull'));
    expect(find.byType(DayDetailScreen), findsOneWidget);
    expect(find.textContaining(kcal), findsOneWidget);
    expect(
      kcal,
      '~${dayTrainingKcal(day, trained([day]).copyWith(bodyChecks: [const BodyCheck(date: pageToday, waistCm: 100, weightKg: 120)]))} kcal',
    );
  });

  testWidgets('a day of only penalty work is called that', (t) async {
    final work = rows(1, [12]);
    await page(t, [
      work.copyWith(
        outcome: DayOutcome.missed,
        quest: rows(1, [0]).quest,
        penaltyQuest: work.quest!.copyWith(kind: QuestKind.penalty),
      ),
    ]);
    expect(find.text('27 Dec: Penalty'), findsOneWidget);
  });

  testWidgets('a day of only extra work is called that', (t) async {
    final work = rows(1, [12]);
    await page(t, [
      work.copyWith(quest: rows(1, [0]).quest, extraQuest: work.quest),
    ]);
    expect(find.text('27 Dec: Extra quest'), findsOneWidget);
  });
}
