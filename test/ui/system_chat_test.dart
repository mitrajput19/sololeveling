import 'dart:async';

import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/ui/screens/body/body_screen.dart';
import 'package:arise/ui/screens/chat/chat_screen.dart';
import 'package:arise/ui/screens/food/food_screen.dart';
import 'package:flutter/material.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_harness.dart';

class _Brain extends NoopSystemBrain {
  ChatReply? reply;
  final contexts = <Map<String, dynamic>>[];

  /// Holds back new orders asked for by a card.
  Completer<void>? gate;
  bool silent = false;
  @override
  bool get enabled => true;
  @override
  Future<ChatReply?> chat(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    contexts.add(context);
    return reply;
  }

  @override
  Future<DailyOrders?> dailyOrders(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    await gate?.future;
    if (silent) return null;
    return DailyOrders(
      directive: const SystemDirective(),
      quest: {
        'sets': [
          for (final n in ['Push-Up', 'Squat', 'Row', 'Dip'])
            for (var i = 0; i < 3; i++) {'name': n, 'reps': 10},
        ],
        'minutes': 20,
      },
    );
  }
}

void main() {
  late ExerciseLibrary lib;
  setUpAll(() => lib = loadLibrary());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // No check today, so a weight can be logged.
  PlayerState player() => pagePlayer().copyWith(
    bodyChecks: [
      BodyCheck(date: pageToday.addDays(-3), waistCm: 94, weightKg: 70.5),
    ],
  );

  /// A System message of today.
  ChatMessage reply({
    String id = 's',
    String text = 'Your call.',
    List<ChatOffer> offers = const [],
    List<ChatEntry> entries = const [],
    DateTime? at,
  }) => ChatMessage(
    id: id,
    fromPlayer: false,
    text: text,
    at: at ?? pageNow,
    offers: offers,
    entries: entries,
  );
  DayRecord dayWith(List<ChatMessage> chat, {int back = 0}) => DayRecord(
    date: pageToday.addDays(-back),
    timeZone: 'IST',
    chat: chat,
    outcome: back > 0 ? DayOutcome.missed : null,
  );

  Future<MemoryRepository> open(
    WidgetTester t, {
    _Brain? brain,
    ChatPage from = ChatPage.home,
    List<ChatMessage> chat = const [],
    List<DayRecord> past = const [],
    Widget? page,
    Size size = const Size(400, 1600),
    double textScale = 1,
  }) => pumpPage(
    t,
    page ?? ChatScreen(from: from),
    lib: lib,
    player: player(),
    brain: brain ?? _Brain(),
    day: chat.isEmpty ? null : dayWith(chat),
    past: past,
    size: size,
    textScale: textScale,
  );

  Future<void> send(WidgetTester t, String text) async {
    await t.enterText(find.byKey(const Key('chatField')), text);
    await tapOn(t, find.byTooltip(SystemCopy.chatSend));
  }

  testWidgets('a drink and a weight are logged, shown and undone', (t) async {
    final brain = _Brain()
      ..reply = const ChatReply(
        text: 'Good.',
        drinks: [(container: 'Office bottle', ml: 750)],
        weightKg: 70.2,
      );
    final repo = await open(t, brain: brain, from: ChatPage.water);
    expect(find.text(SystemCopy.chatIntroAll), findsOneWidget);
    await send(t, 'bottle, 70.2');
    expect(brain.contexts.single['page'], 'water');
    expect(find.text('Office bottle, 750 ml'), findsOneWidget);
    expect(find.text('70.2 kg'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.undo).first);
    expect(repo.days[pageToday]!.water, isEmpty);
    expect(find.text(SystemCopy.chatUndone), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.undo));
    expect(repo.player!.weighIns, isEmpty);
    expect(find.text(SystemCopy.undo), findsNothing);
  });

  testWidgets("Food's Chat tab shows the same conversation", (t) async {
    await open(
      t,
      page: const FoodScreen(),
      chat: [
        reply(
          offers: const [
            ChatOffer(kind: OfferKind.newOrders, note: 'No jumps'),
          ],
        ),
      ],
    );
    expect(find.text('Your call.'), findsOneWidget);
    expect(
      find.text(SystemCopy.offerTitle(OfferKind.newOrders)),
      findsOneWidget,
    );
    expect(find.text(SystemCopy.chatSuggest), findsOneWidget);
  });

  testWidgets('cards say what they do and cost', (t) async {
    await open(
      t,
      chat: [
        reply(
          offers: const [
            ChatOffer(kind: OfferKind.newOrders, note: 'No jumps'),
            ChatOffer(kind: OfferKind.shorter),
          ],
        ),
        reply(
          id: 's2',
          offers: const [
            ChatOffer(kind: OfferKind.heavyTomorrow),
            ChatOffer(kind: OfferKind.openPage, page: ChatPage.body),
          ],
        ),
      ],
    );
    expect(find.text('No jumps'), findsOneWidget);
    expect(find.text('2 of 2 left today.'), findsOneWidget);
    expect(
      find.text(
        'Push-ups, squats and high knees. Half XP. 2 of 2 left this week.',
      ),
      findsOneWidget,
    );
    expect(find.text('2 of 2 left this week.'), findsOneWidget);
    expect(find.text(SystemCopy.offerNotNow), findsNWidgets(3));
    await tapOn(t, find.text('Open Body'));
    expect(find.byType(BodyScreen), findsOneWidget);
  });

  testWidgets('new orders: busy, silent, then taken', (t) async {
    final brain = _Brain();
    final repo = await open(
      t,
      brain: brain,
      chat: [
        reply(offers: const [ChatOffer(kind: OfferKind.newOrders)]),
      ],
    );
    final take = find.text(SystemCopy.offerTake(OfferKind.newOrders));
    brain
      ..gate = Completer()
      ..silent = true;
    await t.tap(take);
    await t.pump();
    expect(find.text(SystemCopy.askingSystem), findsOneWidget);
    expect(take, findsNothing);
    brain.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text(SystemCopy.rerollSilent), findsOneWidget);
    expect(take, findsOneWidget);
    brain
      ..gate = null
      ..silent = false;
    await tapOn(t, take);
    expect(repo.days[pageToday]!.rerolls, 1);
    expect(find.text(SystemCopy.offerTaken), findsOneWidget);
    expect(take, findsNothing);
  });

  testWidgets('a silent System is said even after leaving the chat', (t) async {
    final brain = _Brain();
    await open(
      t,
      brain: brain,
      page: const BodyScreen(),
      chat: [
        reply(offers: const [ChatOffer(kind: OfferKind.newOrders)]),
      ],
    );
    await tapOn(t, find.byTooltip(SystemCopy.askSystem));
    brain
      ..gate = Completer()
      ..silent = true;
    await t.tap(find.text(SystemCopy.offerTake(OfferKind.newOrders)));
    await t.pump();
    await t.pageBack();
    await t.pumpAndSettle();
    brain.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text(SystemCopy.rerollSilent), findsOneWidget);
  });

  testWidgets('target: numbers and reason; Not now closes it', (t) async {
    final brain = _Brain()
      ..reply = const ChatReply(
        text: 'Lower it.',
        offers: [ChatOffer(kind: OfferKind.target, kcal: 2400, note: 'Flat.')],
      );
    final repo = await open(t, brain: brain);
    await send(t, 'weight is flat');
    final s = repo.player!.targetSuggestion!;
    expect(find.text(SystemCopy.targetChange(s.from, s.kcal)), findsOneWidget);
    expect(find.text('Flat.'), findsOneWidget);
    await tapOn(t, find.text(SystemCopy.offerNotNow));
    expect(repo.player!.acceptedKcal, isNull);
    expect(find.text(SystemCopy.offerTake(OfferKind.target)), findsNothing);
  });

  testWidgets('a target answered elsewhere is shown as closed', (t) async {
    await open(
      t,
      chat: [
        reply(offers: const [ChatOffer(kind: OfferKind.target, kcal: 1900)]),
      ],
    );
    expect(find.text(SystemCopy.offerClosed), findsOneWidget);
    expect(find.text(SystemCopy.offerTake(OfferKind.target)), findsNothing);
  });

  testWidgets('starters fit the page and are sent with it', (t) async {
    final brain = _Brain()..reply = const ChatReply(text: 'Back.');
    await open(t, brain: brain, from: ChatPage.training);
    await tapOn(t, find.text('Which muscle is behind?'));
    expect(
      (brain.contexts.single['chat'] as Map)['message'],
      'Which muscle is behind?',
    );
    expect(brain.contexts.single['page'], 'training');
    expect(find.text('Back.'), findsOneWidget);
    for (final p in ChatPage.values) {
      if (p != ChatPage.food) expect(SystemCopy.chatStarters(p), hasLength(2));
    }
  });

  testWidgets('earlier days: on request, to read only', (t) async {
    await open(t, chat: [reply(text: 'Today.')]);
    expect(find.text(SystemCopy.chatEarlier), findsNothing);
    await open(
      t,
      chat: [reply(id: 't', text: 'Today.')],
      past: [
        dayWith([
          reply(
            text: 'Long ago.',
            at: DateTime(2026, 12, 18, 13),
            offers: const [ChatOffer(kind: OfferKind.newOrders)],
            entries: const [ChatEntry.weight(70.9)],
          ),
        ], back: 10),
      ],
    );
    expect(find.text('Long ago.'), findsNothing);
    await tapOn(t, find.text(SystemCopy.chatEarlier));
    expect(find.text('Long ago.'), findsOneWidget);
    expect(find.text(SystemCopy.chatEarlier), findsNothing);
    expect(find.text(SystemCopy.offerNotNow), findsNothing);
    expect(find.text(SystemCopy.offerTake(OfferKind.newOrders)), findsNothing);
    expect(find.text(SystemCopy.undo), findsNothing);
    expect(
      t.getTopLeft(find.text('Long ago.')).dy,
      lessThan(t.getTopLeft(find.text('Today.')).dy),
    );
  });

  testWidgets('small phone, twice the text size, keyboard open', (t) async {
    await open(
      t,
      size: const Size(320, 568),
      textScale: 2,
      chat: [
        reply(
          offers: const [
            ChatOffer(kind: OfferKind.shorter),
            ChatOffer(kind: OfferKind.newOrders, note: 'No jumps, knee hurts'),
          ],
        ),
      ],
    );
    expect(t.takeException(), isNull);
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(
      t.getBottomLeft(find.byKey(const Key('chatField'))).dy,
      lessThanOrEqualTo(568 - 250),
    );
  });

  testWidgets('a new reply is announced', (t) async {
    await open(t, brain: _Brain()..reply = const ChatReply(text: 'Hello.'));
    await send(t, 'hi');
    final live = find.ancestor(
      of: find.text('Hello.'),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true,
      ),
    );
    expect(live, findsOneWidget);
  });
}
