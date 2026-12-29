import 'package:arise/core/local_date.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_record.dart';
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
}
