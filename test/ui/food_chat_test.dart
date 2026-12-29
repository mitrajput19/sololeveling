import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

MealEstimate _est(int kcal) => MealEstimate(
  low: kcal - 50,
  high: kcal + 50,
  items: [MealItem(name: 'x', portion: '', kcal: kcal, proteinG: 16)],
);

class _Brain extends NoopSystemBrain {
  _Brain(this.reply);
  ChatReply? reply;
  final asked = <String>[];
  @override
  bool get enabled => true;
  @override
  Future<ChatReply?> chat(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    asked.add((context['chat'] as Map)['message'] as String);
    return reply;
  }
}

class _FailingRepository extends MemoryRepository {
  bool fail = false;
  @override
  Future<void> saveDay(DayRecord d) async {
    if (fail) throw Exception('no write');
    await super.saveDay(d);
  }
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final logged = ChatReply(
    text: 'Paneer or dal at dinner.',
    actions: [
      ChatAction(
        kind: ChangeKind.log,
        text: '2 rotis, bhaji',
        estimate: _est(470),
      ),
    ],
    swaps: const [
      FoodSwap(product: 'Amul High Protein Paneer', why: 'Check the label.'),
    ],
  );

  Future<void> send(WidgetTester t, String text) async {
    await t.enterText(find.byKey(const Key('chatField')), text);
    await t.tap(find.byTooltip(SystemCopy.chatSend));
    await t.pumpAndSettle();
  }

  testWidgets('opens on Chat; send, see the change, undo it', (tester) async {
    await pumpPage(tester, const FoodScreen(), lib: lib, brain: _Brain(logged));
    expect(find.text(SystemCopy.chatIntro), findsOneWidget);
    await send(tester, '2 rotis, bhaji');
    expect(find.text('Paneer or dal at dinner.'), findsOneWidget);
    expect(find.textContaining('420-520 kcal, 16 g protein'), findsOneWidget);
    expect(find.text('Amul High Protein Paneer'), findsOneWidget);
    expect(find.textContaining('1,280 kcal left'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chatField')))
          .controller!
          .text,
      isEmpty,
    );
    await tapOn(tester, find.text(SystemCopy.undo));
    expect(find.textContaining('1,750 kcal left'), findsOneWidget);
    expect(find.text(SystemCopy.undo), findsNothing);
    expect(find.text(SystemCopy.chatUndone), findsOneWidget);

    await tapOn(tester, find.text(SystemCopy.foodDetailsTab));
    expect(find.text(SystemCopy.mealsToday), findsOneWidget);
    expect(find.byKey(const Key('chatField')), findsNothing);
  });

  testWidgets('no Undo once the meal has changed', (tester) async {
    await pumpPage(tester, const FoodScreen(), lib: lib, brain: _Brain(logged));
    await send(tester, '2 rotis, bhaji');
    await tapOn(tester, find.text(SystemCopy.foodDetailsTab));
    await tapOn(tester, find.byTooltip(SystemCopy.fuelDelete));
    await tapOn(tester, find.text(SystemCopy.foodChatTab));
    expect(find.textContaining('420-520 kcal'), findsOneWidget);
    expect(find.text(SystemCopy.undo), findsNothing);
  });

  testWidgets('no answer: Not sent yet, retry, delete', (tester) async {
    final brain = _Brain(null);
    await pumpPage(tester, const FoodScreen(), lib: lib, brain: brain);
    await send(tester, 'thali');
    expect(find.text(SystemCopy.chatNotSent), findsOneWidget);
    brain.reply = const ChatReply(text: 'Seen.');
    await tapOn(tester, find.text(SystemCopy.chatRetry));
    expect(find.text('Seen.'), findsOneWidget);
    expect(find.text(SystemCopy.chatNotSent), findsNothing);

    brain.reply = null;
    await send(tester, 'junk');
    await tapOn(tester, find.text(SystemCopy.chatDelete));
    expect(find.text('junk'), findsNothing);
  });

  testWidgets('quick question; suggested meals; I ate this', (tester) async {
    final brain = _Brain(
      const ChatReply(
        text: 'Protein first.',
        options: [
          MealOption(
            text: '2 rotis, 1 katori dal, 100 g paneer',
            kcal: 620,
            proteinG: 34,
            why: 'Closes the protein gap.',
          ),
        ],
      ),
    );
    final repo = await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: brain,
    );
    await tapOn(tester, find.text(SystemCopy.chatSuggest));
    expect(brain.asked.single, SystemCopy.chatSuggest);
    expect(find.text('Closes the protein gap.'), findsOneWidget);
    expect(find.text('620 kcal, 34 g protein'), findsOneWidget);
    await tapOn(tester, find.text(SystemCopy.chatAte));
    expect(eatenKcal(repo.days[pageToday]!.meals), 620);
  });

  testWidgets('one tap logs a recent meal', (tester) async {
    final repo = await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(null),
      past: [
        DayRecord(
          date: pageToday.addDays(-1),
          timeZone: 'IST',
          outcome: DayOutcome.cleared,
          meals: [
            Meal(id: 'p', text: 'Poha', at: pageNow, estimate: _est(300)),
          ],
        ),
      ],
    );
    await tapOn(tester, find.text('Poha, 300 kcal'));
    expect(eatenKcal(repo.days[pageToday]!.meals), 300);
    expect(find.text(SystemCopy.undo), findsOneWidget);
  });

  testWidgets('a message left waiting yesterday can be deleted', (t) async {
    final repo = await pumpPage(
      t,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(null),
      past: [
        DayRecord(
          date: pageToday.addDays(-1),
          timeZone: 'IST',
          outcome: DayOutcome.cleared,
          chat: [
            ChatMessage(
              id: 'old',
              fromPlayer: true,
              text: 'late dosa',
              at: pageNow.subtract(const Duration(days: 1)),
              pending: true,
            ),
          ],
        ),
      ],
    );
    expect(find.text('late dosa'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.chatDelete));
    expect(find.text('late dosa'), findsNothing);
    expect(repo.days[pageToday.addDays(-1)]!.chat, isEmpty);
  });

  testWidgets('a late answer to yesterday is shown, with its day', (t) async {
    final repo = await pumpPage(
      t,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(logged),
      past: [
        DayRecord(
          date: pageToday.addDays(-1),
          timeZone: 'IST',
          outcome: DayOutcome.cleared,
          chat: [
            ChatMessage(
              id: 'answered',
              fromPlayer: true,
              text: 'long ago',
              at: pageNow.subtract(const Duration(days: 1)),
            ),
            ChatMessage(
              id: 'then',
              fromPlayer: false,
              text: 'answered in time',
              at: pageNow.subtract(const Duration(days: 1)),
            ),
            ChatMessage(
              id: 'old',
              fromPlayer: true,
              text: 'late kheer',
              at: pageNow.subtract(const Duration(days: 1)),
              pending: true,
            ),
          ],
        ),
      ],
    );
    expect(repo.days[pageToday.addDays(-1)]!.meals, hasLength(1));
    expect(find.text('late kheer'), findsOneWidget);
    expect(find.text('Paneer or dal at dinner.'), findsOneWidget);
    expect(find.text(SystemCopy.chatLogged), findsOneWidget);
    expect(
      find.text(SystemCopy.chatForDay(pageToday.addDays(-1))),
      findsOneWidget,
    );
    expect(find.text(SystemCopy.undo), findsNothing);
    expect(find.text('answered in time'), findsNothing);
    expect(find.text('long ago'), findsNothing);
  });

  testWidgets('I ate this logs once; Undo offers it again', (tester) async {
    final repo = await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(
        const ChatReply(
          text: 'Eat.',
          options: [
            MealOption(text: 'Dal rice', kcal: 500, proteinG: 20, why: ''),
          ],
        ),
      ),
    );
    await send(tester, 'what next');
    await tester.tap(find.text(SystemCopy.chatAte));
    await tester.tap(find.text(SystemCopy.chatAte));
    await tester.pumpAndSettle();
    expect(repo.days[pageToday]!.meals, hasLength(1));
    expect(find.text(SystemCopy.chatAte), findsNothing);
    await tapOn(tester, find.text(SystemCopy.undo));
    expect(find.text(SystemCopy.chatAte), findsOneWidget);
  });

  testWidgets('small phone, three times the text, long draft: it fits', (
    t,
  ) async {
    for (final p in [
      PlayerState.fromJson(pagePlayer().toJson()..remove('profile')),
      pagePlayer().copyWith(
        targetSuggestion: const TargetSuggestion(
          from: 1750,
          kcal: 1900,
          reason: 'Losing too fast.',
          date: LocalDate(2026, 12, 28),
        ),
      ),
    ]) {
      await t.pumpWidget(const SizedBox());
      await pumpPage(
        t,
        const FoodScreen(),
        lib: lib,
        brain: _Brain(null),
        player: p,
        size: const Size(320, 568),
        textScale: 3,
      );
      await t.enterText(
        find.byKey(const Key('chatField')),
        'Tiffin with 3 rotis, bhindi bhaji, rice and dal ' * 4,
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
        t.getRect(find.byKey(const Key('chatField'))).bottom,
        lessThanOrEqualTo(568),
      );
    }
  });

  testWidgets('unsent words survive a look at Details', (t) async {
    await pumpPage(t, const FoodScreen(), lib: lib, brain: _Brain(null));
    await t.enterText(find.byKey(const Key('chatField')), 'half a tha');
    await tapOn(t, find.text(SystemCopy.foodDetailsTab));
    await tapOn(t, find.text(SystemCopy.foodChatTab));
    expect(find.text('half a tha'), findsOneWidget);
  });

  testWidgets('too long a message is refused with the reason', (t) async {
    final brain = _Brain(logged);
    await pumpPage(t, const FoodScreen(), lib: lib, brain: brain);
    await send(t, 'a' * 501);
    expect(find.text(SystemCopy.chatTooLong), findsOneWidget);
    expect(brain.asked, isEmpty);
  });

  testWidgets('a failed save keeps the words', (tester) async {
    final repo = _FailingRepository();
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(logged),
      repository: repo,
    );
    repo.fail = true;
    await send(tester, 'thali');
    expect(find.text(SystemCopy.actionFailed), findsOneWidget);
    expect(find.text('thali'), findsOneWidget);
  });

  testWidgets('a waiting suggestion leads to Details', (tester) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(null),
      player: pagePlayer().copyWith(
        targetSuggestion: const TargetSuggestion(
          from: 1750,
          kcal: 1900,
          reason: 'Losing too fast.',
          date: LocalDate(2026, 12, 28),
        ),
      ),
    );
    await tapOn(tester, find.text(SystemCopy.targetWaiting));
    expect(find.text(SystemCopy.targetAccept), findsOneWidget);
  });

  testWidgets('small screen, twice the text, keyboard open: box visible', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const FoodScreen(),
      lib: lib,
      brain: _Brain(logged),
      size: const Size(320, 640),
      textScale: 2,
    );
    await send(tester, 'Tiffin with 3 rotis, bhindi bhaji, rice and dal');
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final box = tester.getRect(find.byKey(const Key('chatField')));
    expect(box.bottom, lessThanOrEqualTo(340));
    expect(box.top, greaterThanOrEqualTo(0));
  });
}
