import 'dart:convert';

import 'package:arise/core/local_date.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = LocalDate(2026, 12, 29);
  DateTime at(int h) => DateTime(2026, 12, 29, h);
  MealEstimate est(int kcal) => MealEstimate(
    low: kcal,
    high: kcal,
    items: [MealItem(name: 'x', portion: '', kcal: kcal, proteinG: 5)],
  );
  Meal meal(String id, int h, {int? kcal = 100, String? text}) => Meal(
    id: id,
    text: text ?? id,
    at: at(h),
    estimate: kcal == null ? null : est(kcal),
  );
  final meals = [meal('a', 8), meal('b', 10), meal('c', 12)];
  Map<String, Object?> action(String kind, {String? id, String? text}) => {
    'kind': kind,
    'mealId': ?id,
    'text': ?text,
    'items': [
      {'name': 'Roti', 'portion': '2', 'kcal': 190, 'proteinG': 6},
    ],
    'low': 180,
    'high': 200,
  };
  var n = 0;
  String newId() => 'new${n++}';

  test('reply: clamps, counts what it cannot use', () {
    final r = parseChatReply({
      'text': 'x' * 601,
      'actions': [
        action('log', text: '2 rotis'),
        {'kind': 'log', 'text': 'no numbers'},
        action('correct', text: 'no id'),
        action('fly', text: 'x'),
        {'kind': 'delete', 'mealId': 'a'},
        'junk',
      ],
      'options': [
        for (var i = 0; i < 5; i++)
          {'text': 'Dal $i', 'kcal': 400, 'proteinG': 20, 'why': 'Fits.'},
      ],
      'swaps': [
        {'product': 'Skyr', 'why': 'Protein'},
      ],
    })!;
    expect(r.text, hasLength(600));
    expect(r.actions.map((a) => a.kind), [ChangeKind.log, ChangeKind.delete]);
    expect(r.dropped, 4);
    expect(r.options, hasLength(3));
    expect(r.options.first.kcal, 400);
    expect(r.swaps.single.product, 'Skyr');
    expect(
      parseChatReply({
        'text': 'ok',
        'actions': [for (var i = 0; i < 14; i++) action('log', text: '$i')],
      })!.actions,
      hasLength(10),
    );
    expect(parseChatReply({'text': ' '}), isNull);
    expect(parseChatReply('no'), isNull);
  });

  test('an option without calories is not offered', () {
    final r = parseChatReply({
      'text': 'Eat.',
      'options': [
        {'text': 'Dal'},
        {'text': '', 'kcal': 100},
      ],
    })!;
    expect(r.options, isEmpty);
  });

  group('apply and undo', () {
    List<ChatAction> parse(List<Object?> a) =>
        parseChatReply({'text': 'ok', 'actions': a})!.actions;

    test('each kind goes back to the exact list', () {
      for (final a in [
        action('log', text: '2 rotis'),
        action('correct', id: 'b', text: '3 rotis'),
        {'kind': 'delete', 'mealId': 'b'},
      ]) {
        final r = applyActions(meals, parse([a]), at: at(14), newId: newId);
        expect(r.dropped, 0);
        expect(r.meals, isNot(meals));
        final c = r.changes.single;
        expect(canUndo(c, r.meals), isTrue);
        expect(undoChange(c, r.meals), meals);
        expect(canUndo(c.asUndone(), r.meals), isFalse);
      }
    });

    test('a correction keeps time and place, and gets a new id', () {
      final r = applyActions(
        meals,
        parse([action('correct', id: 'b', text: '3 rotis')]),
        at: at(14),
        newId: newId,
      );
      expect(r.meals[1].text, '3 rotis');
      expect(r.meals[1].at, at(10));
      expect(r.meals[1].id, isNot('b'));
      expect(r.meals[1].estimate!.kcal, 190);
    });

    test('unknown ids are dropped; a changed meal cannot be undone', () {
      final r = applyActions(
        meals,
        parse([
          action('correct', id: 'zz', text: 'x'),
          {'kind': 'delete', 'mealId': 'zz'},
          action('log', text: 'chai'),
        ]),
        at: at(14),
        newId: newId,
      );
      expect(r.dropped, 2);
      expect(r.changes, hasLength(1));
      expect(canUndo(r.changes.single, meals), isFalse);
    });

    test('a meal sent earlier is put in time order', () {
      final r = applyActions(
        meals,
        parse([action('log', text: 'chai')]),
        at: at(9),
        newId: newId,
      );
      expect(r.meals.map((m) => m.text), ['a', 'chai', 'b', 'c']);
    });
  });

  ChatMessage msg(int i, {bool pending = false}) => ChatMessage(
    id: '$i',
    fromPlayer: pending,
    text: 'm$i',
    at: at(9),
    pending: pending,
  );

  test('at most 100 messages; pending ones always stay', () {
    final t = trimChat([
      msg(0, pending: true),
      for (var i = 1; i < 105; i++) msg(i),
    ]);
    expect(t, hasLength(100));
    expect(t.first.id, '0');
    expect(t[1].id, '6');
    expect(t.last.id, '104');
  });

  test('recent meals: newest first, once each, only counted ones', () {
    final days = {
      today: DayRecord(date: today, timeZone: '', meals: [meal('Poha', 9)]),
      today.addDays(-1): DayRecord(
        date: today.addDays(-1),
        timeZone: '',
        meals: [
          meal('q', 8, text: 'poha '),
          meal('Dal', 9),
          meal('z', 10, kcal: null),
        ],
      ),
      today.addDays(-20): DayRecord(
        date: today.addDays(-20),
        timeZone: '',
        meals: [meal('Old', 9)],
      ),
    };
    expect(recentMeals(days, today).map((m) => m.text), ['Poha', 'Dal']);
  });

  test('chat is stored on the day; old days load without it', () {
    final d = DayRecord(
      date: today,
      timeZone: 'IST',
      chat: [
        msg(1, pending: true),
        ChatMessage(
          id: 'r',
          fromPlayer: false,
          text: 'Eat dal.',
          at: at(10),
          changes: [
            MealChange(
              kind: ChangeKind.correct,
              before: meals[0],
              after: meals[1],
            ),
            MealChange(kind: ChangeKind.delete, before: meals[0], undone: true),
          ],
          options: const [
            MealOption(text: 'Dal', kcal: 300, proteinG: 15, why: 'Fits.'),
          ],
          swaps: const [FoodSwap(product: 'Skyr', why: '')],
        ),
      ],
    );
    expect(DayRecord.fromJson(d.toJson()), d);
    expect(DayRecord.fromJson(d.toJson()..remove('chat')).chat, isEmpty);
    final found = lookupResult(
      const RecordLookup(RecordKind.chat, today, today),
      {today: d},
      PlayerState.initial(DateTime(2026)),
    );
    expect('${found['data']}', contains('Eat dal.'));
  });

  test('entries and offers survive JSON; old messages load', () {
    final m = ChatMessage(
      id: 'a',
      fromPlayer: false,
      text: 'x',
      at: at(13),
      page: ChatPage.body,
      entries: [
        ChatEntry.drink(WaterEntry(container: 'Glass', ml: 250, at: at(13))),
        const ChatEntry.weight(70.2, replaced: 70.9).asUndone(),
      ],
      offers: const [
        ChatOffer(
          kind: OfferKind.target,
          kcal: 1800,
          note: 'Flat for 3 weeks.',
        ),
        ChatOffer(
          kind: OfferKind.openPage,
          page: ChatPage.body,
          state: OfferState.dismissed,
        ),
      ],
    );
    final json = jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>;
    expect(ChatMessage.fromJson(json), m);
    final old = ChatMessage(id: 'b', fromPlayer: true, text: 'dal', at: at(8));
    for (final k in ['page', 'entries', 'offers']) {
      expect(old.toJson(), isNot(contains(k)));
    }
    // Written by a newer app: unknown kinds are left out, not a crash.
    (json['offers'] as List).add({'kind': 'later'});
    (json['entries'] as List).add({'later': 1});
    json['page'] = 'later';
    final read = ChatMessage.fromJson(json);
    expect(read.offers, m.offers);
    expect(read.entries, m.entries);
    expect(read.page, isNull);
  });

  test('reply: drinks, weight and offers are checked', () {
    final r = parseChatReply({
      'text': 'ok',
      'drinks': [
        {'ml': 750, 'container': 'Office bottle'},
        {'ml': 20},
        {'ml': 'x'},
        5,
      ],
      'weightKg': 702,
      'offers': [
        {'kind': 'nope'},
        {'kind': 'target'},
        {'kind': 'openPage'},
        {'kind': 'newOrders', 'note': 'n' * 300},
        {'kind': 'newOrders'},
        {'kind': 'shorter'},
        {'kind': 'heavyTomorrow'},
      ],
    })!;
    expect(r.drinks, [(container: 'Office bottle', ml: 750)]);
    expect(r.weightKg, isNull);
    expect(r.dropped, 4); // three drinks, one weight
    expect(r.offers.map((o) => o.kind), [
      OfferKind.newOrders,
      OfferKind.shorter,
    ]);
    expect(r.offers.first.note, hasLength(maxOfferNote));
    expect(r.droppedOffers, 5);
  });

  test('reply with only a drink, a weight or a card is usable', () {
    final drink = parseChatReply({
      'drinks': [
        {'ml': 250},
      ],
    });
    expect(drink!.drinks.single.ml, 250);
    expect(parseChatReply({'weightKg': 70.24})!.weightKg, 70.2);
    final card = parseChatReply({
      'offers': [
        {'kind': 'openPage', 'page': 'body'},
      ],
    });
    expect(card!.offers.single.page, ChatPage.body);
  });
}
