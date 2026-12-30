import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/records.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/ui/screens/appeal_screen.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/chat/chat_screen.dart';
import 'package:arise/ui/screens/day_detail_screen.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:arise/ui/screens/quest_runner_screen.dart';
import 'package:arise/ui/screens/shell.dart';
import 'package:arise/ui/screens/steps_screen.dart';
import 'package:arise/ui/screens/training/exercise_screen.dart';
import 'package:arise/ui/screens/training/training_screen.dart';
import 'package:arise/ui/screens/water/water_screen.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

class _Brain extends NoopSystemBrain {
  @override
  bool get enabled => true;
  @override
  Future<ChatReply?> chat(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async => const ChatReply(text: 'ok');
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final ask = find.byTooltip(SystemCopy.askSystem);

  for (final (name, page, from) in <(String, Widget, ChatPage)>[
    ('steps', const StepsScreen(), ChatPage.steps),
    ('water', const WaterScreen(), ChatPage.water),
    ('body', const BodyScreen(), ChatPage.body),
    ('training', const TrainingScreen(), ChatPage.training),
    ('exercise', const ExerciseScreen(recordKey: 'row'), ChatPage.training),
    ('day', const DayDetailScreen(date: pageToday), ChatPage.progress),
  ]) {
    testWidgets('$name asks from its title bar', (t) async {
      await pumpPage(
        t,
        page,
        lib: lib,
        brain: _Brain(),
        player: pagePlayer().copyWith(
          records: const {
            'row': ExerciseRecord(
              key: 'row',
              name: 'Row',
              unit: RecordUnit.reps,
              firstDate: pageToday,
              lastDate: pageToday,
              bestDate: pageToday,
              firstValue: 8,
              lastValue: 8,
              bestValue: 8,
              sessions: 1,
            ),
          },
        ),
      );
      await tapOn(t, ask);
      final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
      expect(chat.from, from);
      expect(chat.about, switch (name) {
        'day' => pageToday.toKey(),
        'exercise' => 'Row',
        _ => null,
      });
      expect(ask, findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byWidget(page), findsOneWidget);
      expect(ask, findsOneWidget);
    });
  }

  testWidgets('food: on Details, not on its own Chat tab', (t) async {
    await pumpPage(t, const FoodScreen(), lib: lib, brain: _Brain());
    expect(ask, findsNothing);
    await tapOn(t, find.text(SystemCopy.foodDetailsTab));
    await tapOn(t, ask);
    expect(t.widget<ChatScreen>(find.byType(ChatScreen)).from, ChatPage.food);
  });

  testWidgets('none on the appeal, the runner, or without a key', (t) async {
    await pumpPage(t, const AppealScreen(), lib: lib, brain: _Brain());
    expect(ask, findsNothing);
    await pumpPage(t, const WaterScreen(), lib: lib);
    expect(ask, findsNothing);
    await pumpPage(
      t,
      const QuestRunnerScreen(),
      lib: lib,
      brain: _Brain(),
      settle: false,
    );
    await t.pump();
    expect(ask, findsNothing);
  });

  testWidgets('tabs: a button on Home, Stats, Progress only', (t) async {
    await pumpPage(t, const MainShell(), lib: lib, brain: _Brain());
    for (final (tab, from) in [
      (SystemCopy.navStats, ChatPage.stats),
      (SystemCopy.navProgress, ChatPage.progress),
      (SystemCopy.navHome, ChatPage.home),
    ]) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      await t.tap(ask);
      await t.pumpAndSettle();
      expect(t.widget<ChatScreen>(find.byType(ChatScreen)).from, from);
      await t.pageBack();
      await t.pumpAndSettle();
    }
    await t.tap(find.text(SystemCopy.navSettings).last);
    await t.pumpAndSettle();
    expect(ask, findsNothing);
  });

  testWidgets('tabs: no button without a key', (t) async {
    await pumpPage(t, const MainShell(), lib: lib);
    expect(ask, findsNothing);
  });

  testWidgets('the button never hides the end of a tab', (t) async {
    await pumpPage(
      t,
      const MainShell(),
      lib: lib,
      brain: _Brain(),
      size: const Size(320, 640),
      textScale: 2,
    );
    for (final tab in [
      SystemCopy.navHome,
      SystemCopy.navStats,
      SystemCopy.navProgress,
    ]) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      final list = find
          .byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.vertical,
          )
          .hitTestable()
          .first;
      final position = Scrollable.of(
        t.element(
          find.descendant(of: list, matching: find.byType(SliverList)).first,
        ),
      ).position;
      // A lazy list learns its full length on the way down.
      for (var i = 0; i < 20; i++) {
        position.jumpTo(position.maxScrollExtent);
        await t.pump();
      }
      final last = t.getRect(
        find
            .descendant(
              of: list,
              matching: find.byWidgetPredicate((w) => w is RepaintBoundary),
            )
            .last,
      );
      expect(
        last.bottom,
        lessThanOrEqualTo(t.getRect(find.byType(FloatingActionButton)).top),
        reason: tab,
      );
    }
  });

  testWidgets('a page opened by a card goes back to the same chat', (t) async {
    await pumpPage(
      t,
      const WaterScreen(),
      lib: lib,
      brain: _Brain(),
      day: DayRecord(
        date: pageToday,
        timeZone: 'IST',
        chat: [
          ChatMessage(
            id: 's',
            fromPlayer: false,
            text: 'Look there.',
            at: pageNow,
            offers: const [
              ChatOffer(kind: OfferKind.openPage, page: ChatPage.training),
            ],
          ),
        ],
      ),
    );
    await tapOn(t, ask);
    await tapOn(t, find.text('Open Training'));
    expect(find.byType(TrainingScreen), findsOneWidget);
    await tapOn(t, ask);
    expect(find.byType(ChatScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(TrainingScreen, skipOffstage: false), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(WaterScreen), findsOneWidget);
    expect(find.byType(ChatScreen, skipOffstage: false), findsNothing);
    // The next one opens afresh.
    await tapOn(t, ask);
    expect(find.byType(ChatScreen), findsOneWidget);
  });
}
