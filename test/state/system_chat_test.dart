import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/ai_system.dart';
import 'package:arise/domain/assessment.dart';
import 'package:arise/domain/calorie_target.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_directive.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Brain extends NoopSystemBrain {
  final contexts = <Map<String, dynamic>>[];
  final answers = <Completer<ChatReply?>>[];
  final orderContexts = <Map<String, dynamic>>[];
  bool silent = false, thin = false;

  /// What the weekly body check suggests.
  ({int kcal, String reason})? weekly;
  int weeklyAsked = 0;

  @override
  bool get enabled => true;
  @override
  Future<DailyOrders?> dailyOrders(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    if (silent) return null;
    orderContexts.add(context);
    final tag = 'v${orderContexts.length}';
    return DailyOrders(
      directive: const SystemDirective(),
      quest: {
        'sets': [
          for (final n in thin ? ['Row'] : ['Push-Up', 'Squat', 'Row', 'Dip'])
            for (var i = 0; i < 3; i++) {'name': '$n $tag', 'reps': 10},
        ],
        'minutes': 20,
      },
    );
  }

  @override
  Future<({int kcal, String reason})?> suggestTarget(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) async {
    weeklyAsked++;
    return weekly;
  }

  @override
  Future<ChatReply?> chat(
    Map<String, dynamic> context, {
    SystemLookup? lookup,
  }) {
    contexts.add(context);
    answers.add(Completer());
    return answers.last.future;
  }
}

/// Counts writes; [fail] refuses them.
class _Repo extends MemoryRepository {
  var both = 0, dayOnly = 0, playerOnly = 0;
  bool fail = false;
  void _check() {
    if (fail) throw Exception('no write');
  }

  @override
  Future<void> saveDay(DayRecord d) async {
    _check();
    dayOnly++;
    await super.saveDay(d);
  }

  @override
  Future<void> savePlayer(PlayerState p) async {
    _check();
    playerOnly++;
    await super.savePlayer(p);
  }

  @override
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p) async {
    _check();
    both++;
    days[d.date] = d;
    player = p;
  }
}

ChatReply drinks(List<int> ml, {double? kg, int dropped = 0}) => ChatReply(
  text: 'Good.',
  drinks: [for (final m in ml) (container: 'Office bottle', ml: m)],
  weightKg: kg,
  dropped: dropped,
);
ChatReply offers(List<ChatOffer> list) =>
    ChatReply(text: 'Your call.', offers: list);
ChatReply offer(OfferKind k, {String note = '', int? kcal}) =>
    offers([ChatOffer(kind: k, note: note, kcal: kcal)]);
ChatReply weight(double kg) => ChatReply(text: 'Noted.', weightKg: kg);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  const today = LocalDate(2026, 12, 28);
  late _Repo repo;
  late FixedClock clock;
  late _Brain brain;
  late ProviderContainer c;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clock = FixedClock(DateTime(2026, 12, 28, 13));
    repo = _Repo()
      ..player = PlayerState.initial(clock.time).copyWith(
        profile: const BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male),
        lastClosedDate: today.addDays(-1),
        assessments: [
          AssessmentResult(
            date: today.addDays(-1),
            pushUps: 10,
            gobletSquats: 10,
            burpees3min: 10,
            sen: 0,
            rankAfter: Rank.e,
            passed: true,
          ),
        ],
        bodyChecks: [
          BodyCheck(date: today.addDays(-3), waistCm: 94, weightKg: 70.5),
        ],
      );
    brain = _Brain();
  });

  Future<GameView> view() => c.read(gameControllerProvider.future);
  GameController ctl() => c.read(gameControllerProvider.notifier);
  Future<void> settle() async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> start() async {
    c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        systemBrainProvider.overrideWithValue(brain),
        accountLabelProvider.overrideWithValue('hunter@example.com'),
      ],
    );
    addTearDown(c.dispose);
    await view();
    await settle();
  }

  Future<void> answer(ChatReply? r) async {
    brain.answers.last.complete(r);
    await settle();
  }

  /// Sends [text] and has it answered with [r]; returns the System's reply.
  Future<ChatMessage> say(String text, ChatReply r, {ChatPage? page}) async {
    await ctl().sendChat(text, page: page);
    await settle();
    await answer(r);
    return (await view()).today.chat.last;
  }

  List<int> water(GameView v) => [for (final w in v.today.water) w.ml];

  group('logging', () {
    test('a drink is logged once, shown on the reply, and undone', () async {
      await start();
      final m = await say('I drank a bottle', drinks([750]));
      var v = await view();
      expect(water(v), [750]);
      expect(v.today.water.single.container, 'Office bottle');
      expect(v.today.water.single.at, clock.time);
      expect(m.text, 'Good.');
      expect(m.entries.single.drink, v.today.water.single);
      expect(GameController.canUndoEntry(m.entries.single, v), isTrue);
      await ctl().undoEntry(m.id, 0);
      v = await view();
      expect(water(v), isEmpty);
      expect(v.today.chat.last.entries.single.undone, isTrue);
      expect(
        GameController.canUndoEntry(v.today.chat.last.entries.single, v),
        isFalse,
      );
      await expectLater(ctl().undoEntry(m.id, 0), throwsStateError);
      expect(repo.days[today], v.today);
    });

    test('two equal drinks are undone one by one; no name is fine', () async {
      await start();
      final m = await say(
        'two glasses',
        const ChatReply(
          text: 'ok',
          drinks: [(container: '', ml: 250), (container: '', ml: 250)],
        ),
      );
      expect((await view()).today.water.first.container, SystemCopy.chatDrink);
      await ctl().undoEntry(m.id, 1);
      expect(water(await view()), [250]);
      await ctl().undoEntry(m.id, 0);
      expect(water(await view()), isEmpty);
    });

    test('reaching the water target pays once', () async {
      await start();
      final before = (await view()).player.totalXp;
      final m = await say('a lot', drinks([2000, 2000]));
      expect((await view()).player.totalXp, before + wellnessXp);
      await ctl().undoEntry(m.id, 0);
      await say('again', drinks([2000]));
      expect((await view()).player.totalXp, before + wellnessXp);
    });

    test("a weight replaces today's; undo brings the old one back", () async {
      await start();
      await ctl().addWeighIn(70.9);
      final m = await say('I weigh 70.2', weight(70.2));
      var v = await view();
      expect(v.player.weighIns.single, WeighIn(date: today, weightKg: 70.2));
      expect(m.entries.single.replaced, 70.9);
      await ctl().undoEntry(m.id, 0);
      v = await view();
      expect(v.player.weighIns.single.weightKg, 70.9);
      expect(repo.player!.weighIns, v.player.weighIns);
      expect(v.today.chat.last.entries.single.undone, isTrue);
    });

    test('undo of a first weight leaves none', () async {
      await start();
      final m = await say('70.2', weight(70.2));
      await ctl().undoEntry(m.id, 0);
      expect((await view()).player.weighIns, isEmpty);
    });

    test('undo is refused after the weight was changed elsewhere', () async {
      await start();
      final m = await say('70.2', weight(70.2));
      await ctl().addWeighIn(70.4);
      final v = await view();
      expect(GameController.canUndoEntry(m.entries.single, v), isFalse);
      await expectLater(ctl().undoEntry(m.id, 0), throwsStateError);
      expect((await view()).player.weighIns.single.weightKg, 70.4);
    });

    test('on a body check day the weight stays, and that is said', () async {
      repo.player = repo.player!.copyWith(
        bodyChecks: const [BodyCheck(date: today, waistCm: 94, weightKg: 70.5)],
      );
      await start();
      final m = await say('70.2', weight(70.2));
      expect((await view()).player.weighIns, isEmpty);
      expect(m.entries, isEmpty);
      expect(m.text, SystemCopy.chatWeightOnCheckDay);
    });

    test('answered after the day ended: kept on the day written', () async {
      clock.time = DateTime(2026, 12, 28, 23, 50);
      await start();
      await ctl().sendChat('bottle, 70.2');
      await settle();
      await answer(null);
      clock.time = DateTime(2026, 12, 29, 7);
      await ctl().refresh();
      await settle();
      final before = (await view()).player.totalXp;
      await answer(drinks([2000, 2000], kg: 70.2));
      final v = await view();
      expect(v.today.date, today.addDays(1));
      expect(v.today.water, isEmpty);
      expect(v.player.weighIns.single.date, today);
      expect(waterTotalMl(repo.days[today]!.water), 4000);
      expect(repo.days[today]!.waterRewarded, isTrue);
      expect(v.player.totalXp, before + wellnessXp);
      final m = repo.days[today]!.chat.last;
      expect(m.entries, hasLength(3));
      await expectLater(ctl().undoEntry(m.id, 0), throwsStateError);
      expect(waterTotalMl(repo.days[today]!.water), 4000);
    });

    test('meal, drink and weight are saved in one write', () async {
      await start();
      await ctl().sendChat('all');
      await settle();
      repo.both = repo.dayOnly = repo.playerOnly = 0;
      await answer(
        ChatReply(
          text: 'Done.',
          drinks: const [(container: 'Glass', ml: 250)],
          weightKg: 70.2,
          actions: [
            ChatAction(
              kind: ChangeKind.log,
              text: 'thali',
              estimate: MealEstimate(
                low: 700,
                high: 700,
                items: const [
                  MealItem(name: 'x', portion: '', kcal: 700, proteinG: 10),
                ],
              ),
            ),
          ],
        ),
      );
      expect((repo.both, repo.dayOnly, repo.playerOnly), (1, 0, 0));
      final v = await view();
      expect(v.today.meals, hasLength(1));
      expect(v.today.chat.last.entries, hasLength(2));
      expect(v.today.chat.last.text, 'Done.');
    });

    test('a dropped drink changes the words', () async {
      await start();
      expect(
        (await say('x', drinks([], dropped: 1))).text,
        SystemCopy.chatNothingChanged,
      );
      expect(
        (await say('y', drinks([250], dropped: 1))).text,
        SystemCopy.chatPartly,
      );
    });

    test('a failed save logs nothing; the message waits', () async {
      await start();
      await ctl().sendChat('bottle');
      await settle();
      repo.fail = true;
      await answer(drinks([750], kg: 70.2));
      repo.fail = false;
      final v = await view();
      expect(v.today.water, isEmpty);
      expect(v.player.weighIns, isEmpty);
      expect(v.today.chat.single.pending, isTrue);
      expect(v.answeringChat, isNull);
    });
  });

  group('cards', () {
    final evening = DateTime(2026, 12, 28, 18);
    int? target(GameView v) => currentTarget(v.player, v.today.date);

    test('an offer changes nothing until it is taken', () async {
      await start();
      final before = await view();
      final m = await say('my knee hurts', offer(OfferKind.newOrders));
      final v = await view();
      expect(m.offers.single.state, OfferState.open);
      expect(v.today.quest, before.today.quest);
      expect(v.today.rerolls, 0);
      expect(v.player, before.player);
    });

    test('not possible now: dropped, and the reply says so', () async {
      await start(); // 13:00
      final m = await say('tired', offer(OfferKind.shorter));
      expect(m.offers, isEmpty);
      expect(m.text, 'Your call. ${SystemCopy.chatOfferClosed}');
    });

    test('new orders carry the wish and count as one of the two', () async {
      await start();
      await ctl().startQuest(QuestKind.normal);
      await ctl().logSet(0, reps: 10);
      final m = await say(
        'x',
        offer(OfferKind.newOrders, note: 'No jumps, knee hurts.'),
      );
      expect(await ctl().takeOffer(m.id, 0), isTrue);
      final v = await view();
      expect(
        brain.orderContexts.last['playerRequest'],
        'No jumps, knee hurts.',
      );
      expect(brain.orderContexts.first, isNot(contains('playerRequest')));
      expect(v.today.rerolls, 1);
      expect(v.today.quest!.sets.first.done, isTrue);
      expect(v.today.quest!.sets.last.name, endsWith('v2'));
      expect(v.today.chat.last.offers.single.state, OfferState.taken);
    });

    test('silent System: card stays open, nothing is spent', () async {
      await start();
      final m = await say('x', offer(OfferKind.newOrders));
      brain.silent = true;
      expect(await ctl().takeOffer(m.id, 0), isFalse);
      final v = await view();
      expect(v.today.rerolls, 0);
      expect(v.today.chat.last.offers.single.state, OfferState.open);
    });

    test('shorter is the tired path; heavy plans tomorrow', () async {
      clock.time = evening;
      await start();
      final m = await say(
        'x',
        offers(const [
          ChatOffer(kind: OfferKind.shorter),
          ChatOffer(kind: OfferKind.heavyTomorrow),
        ]),
      );
      expect(m.offers, hasLength(2));
      await ctl().takeOffer(m.id, 1);
      expect((await view()).player.heavyDayFor, today.addDays(1));
      expect((await view()).today.path, isNot(DayPath.tired));
      await ctl().takeOffer(m.id, 0);
      final v = await view();
      expect(v.today.path, DayPath.tired);
      expect(
        v.today.chat.last.offers.map((o) => o.state),
        everyElement(OfferState.taken),
      );
    });

    test('tapped twice at once: runs once', () async {
      await start();
      final m = await say('x', offer(OfferKind.newOrders));
      await Future.wait([ctl().takeOffer(m.id, 0), ctl().takeOffer(m.id, 0)]);
      expect((await view()).today.rerolls, 1);
      await expectLater(ctl().takeOffer(m.id, 0), throwsStateError);
      expect((await view()).today.rerolls, 1);
    });

    test('limit used up meanwhile: refused, nothing changes', () async {
      await start();
      final m = await say('x', offer(OfferKind.newOrders));
      await ctl().rerollQuest();
      await ctl().rerollQuest();
      final quest = (await view()).today.quest;
      await expectLater(ctl().takeOffer(m.id, 0), throwsStateError);
      final v = await view();
      expect(v.today.quest, quest);
      expect(v.today.chat.last.offers.single.state, OfferState.open);
    });

    test('Not now closes a card', () async {
      await start();
      final m = await say('x', offer(OfferKind.newOrders));
      await ctl().dismissOffer(m.id, 0);
      expect(
        (await view()).today.chat.last.offers.single.state,
        OfferState.dismissed,
      );
      await expectLater(ctl().takeOffer(m.id, 0), throwsStateError);
    });

    test('a target: at most 150, on tap, then none for 7 days', () async {
      await start();
      final now = target(await view())!;
      final m = await say(
        'flat',
        offer(OfferKind.target, kcal: now + 1000, note: 'Flat.'),
      );
      expect(m.offers.single.kcal, greaterThan(now));
      expect(m.offers.single.kcal, lessThanOrEqualTo(now + maxTargetStep));
      var v = await view();
      expect(target(v), now);
      expect(v.player.targetSuggestion!.fromChat, isTrue);
      expect(v.player.targetSuggestion!.reason, 'Flat.');
      await ctl().takeOffer(m.id, 0);
      v = await view();
      expect(target(v), m.offers.single.kcal);
      expect(v.player.targetAcceptedOn, today);
      expect(v.today.chat.last.offers.single.state, OfferState.taken);
      expect(PlayerState.fromJson(v.player.toJson()), v.player);
      final again = await say(
        'more',
        offer(OfferKind.target, kcal: now, note: 'x'),
      );
      expect(again.offers, isEmpty);
      expect((await view()).player.targetSuggestion!.answered, isTrue);
    });

    test('Not now on a target keeps the target', () async {
      await start();
      final now = target(await view())!;
      final m = await say('x', offer(OfferKind.target, kcal: now + 100));
      await ctl().dismissOffer(m.id, 0);
      final v = await view();
      expect(target(v), now);
      expect(v.player.targetSuggestion!.answered, isTrue);
      expect(v.player.targetAcceptedOn, isNull);
    });

    test('a target answered on the Food page closes the card', () async {
      await start();
      final now = target(await view())!;
      final m = await say('x', offer(OfferKind.target, kcal: now + 100));
      await ctl().answerTarget(false);
      await expectLater(ctl().takeOffer(m.id, 0), throwsStateError);
      expect(target(await view()), now);
    });

    test('a chat target is not taken for the maintenance offer', () async {
      await start();
      final now = target(await view())!;
      await ctl().addBodyCheck(94, 70.5, bellyVisible: false);
      await ctl().answerTarget(false);
      final m = await say('x', offer(OfferKind.target, kcal: now + 100));
      await ctl().takeOffer(m.id, 0);
      final before = (await view()).player;
      await ctl().removeBodyCheck(today);
      final after = (await view()).player;
      expect(after.targetSuggestion, before.targetSuggestion);
      expect(after.acceptedKcal, before.acceptedKcal);
    });

    test('a declined chat target leaves the weekly one alone', () async {
      repo.player = repo.player!.copyWith(
        bodyChecks: [
          BodyCheck(date: today.addDays(-7), waistCm: 94, weightKg: 70.5),
        ],
      );
      await start();
      final now = target(await view())!;
      final m = await say('x', offer(OfferKind.target, kcal: now + 100));
      await ctl().dismissOffer(m.id, 0);
      brain.weekly = (kcal: now + 100, reason: 'Weekly.');
      await ctl().addBodyCheck(94, 70.5);
      await settle();
      expect(brain.weeklyAsked, 1);
      expect((await view()).player.targetSuggestion!.reason, 'Weekly.');
    });

    test('answered after the day ended: no cards', () async {
      clock.time = DateTime(2026, 12, 28, 19);
      await start();
      await ctl().sendChat('x');
      await settle();
      await answer(null);
      clock.time = DateTime(2026, 12, 29, 7);
      await ctl().refresh();
      await settle();
      await answer(offer(OfferKind.newOrders));
      expect(repo.days[today]!.chat.last.offers, isEmpty);
    });

    test("yesterday's card cannot be taken", () async {
      await start();
      final m = await say('x', offer(OfferKind.newOrders));
      clock.time = DateTime(2026, 12, 29, 7);
      await expectLater(ctl().takeOffer(m.id, 0), throwsStateError);
      expect((await view()).today.rerolls, 0);
    });
  });

  group('what it is told', () {
    List<String> kinds(Map<String, dynamic> ctx) => [
      for (final p in ctx['possible'] as List) (p as Map)['kind'] as String,
    ];

    test('page, drinks, weight, containers and what is possible', () async {
      clock.time = DateTime(2026, 12, 28, 18);
      await start();
      await ctl().addWeighIn(70.4);
      await say('bottle', drinks([750]), page: ChatPage.water);
      await say('x', offer(OfferKind.newOrders), page: ChatPage.body);
      await ctl().dismissOffer((await view()).today.chat.last.id, 0);
      await ctl().sendChat('why?', page: ChatPage.body);
      await settle();
      final ctx = brain.contexts.last;
      expect(ctx['page'], 'body');
      expect(ctx['todaysWater'], [
        {'container': 'Office bottle', 'ml': 750, 'at': '18:00'},
      ]);
      expect(ctx['todaysWeightKg'], 70.4);
      expect(ctx['containers'], [
        for (final w in defaultWaterContainers) w.toJson(),
      ]);
      expect(ctx['possible'], [
        {'kind': 'newOrders', 'left': 2},
        {'kind': 'shorter', 'left': 2},
        {'kind': 'heavyTomorrow', 'left': 2},
        {'kind': 'target'},
        {
          'kind': 'openPage',
          'pages': ['training', 'food', 'water', 'body', 'steps', 'appeal'],
        },
      ]);
      final history = '${(ctx['chat'] as Map)['history']}';
      expect(history, contains('drink: Office bottle, 750 ml'));
      expect(history, contains('newOrders: dismissed'));
      await answer(const ChatReply(text: 'ok'));

      clock.time = DateTime(2026, 12, 28, 21);
      await ctl().sendChat('and now?');
      await settle();
      expect(kinds(brain.contexts.last), isNot(contains('newOrders')));
      expect(brain.contexts.last, isNot(contains('page')));
      await answer(null);

      clock.time = DateTime(2026, 12, 29, 7);
      await ctl().refresh();
      await settle();
      expect(kinds(brain.contexts.last), isEmpty);
    });

    test('never the account', () async {
      await start();
      await ctl().sendChat('hi');
      await settle();
      expect(jsonEncode(brain.contexts.last), isNot(contains('hunter@')));
    });
  });

  group('review', () {
    test('no short version after orders with a wish', () async {
      clock.time = DateTime(2026, 12, 28, 18);
      await start();
      final m = await say('x', offer(OfferKind.newOrders, note: 'Knee hurts'));
      await ctl().takeOffer(m.id, 0);
      final next = await say('tired', offer(OfferKind.shorter));
      expect(next.offers, isEmpty);
      expect('${brain.contexts.last['possible']}', isNot(contains('shorter')));
    });

    test('a thin quest for a wish is refused, not padded', () async {
      await start();
      final before = (await view()).today.quest;
      brain.thin = true;
      expect(await ctl().rerollQuest(note: 'Knee hurts'), isFalse);
      expect((await view()).today.quest, before);
      expect((await view()).today.rerolls, 0);
      expect(await ctl().rerollQuest(), isTrue); // without a wish: padded
    });

    test('logged drinks are sent with their time', () async {
      await start();
      await say('bottle', drinks([750]));
      await say('bottle', drinks([750]));
      expect(brain.contexts.last['todaysWater'], [
        {'container': 'Office bottle', 'ml': 750, 'at': '13:00'},
      ]);
      expect(water(await view()), [750, 750]);
    });

    test('day ended with the app left open: no cards, no target', () async {
      clock.time = DateTime(2026, 12, 29, 0, 59);
      await start();
      final now = currentTarget(repo.player!, today)!;
      await ctl().sendChat('x');
      await settle();
      clock.time = DateTime(2026, 12, 29, 1, 1);
      await answer(offer(OfferKind.target, kcal: now + 100));
      expect((await view()).today.date, today.addDays(1));
      expect(repo.days[today]!.chat.last.offers, isEmpty);
      expect(repo.player!.targetSuggestion, isNull);
    });

    test('a weight entered after the message was written stays', () async {
      await start();
      await ctl().sendChat('70.2');
      await settle();
      await answer(null);
      clock.time = DateTime(2026, 12, 28, 14);
      await ctl().addWeighIn(70.4);
      unawaited(ctl().retryChat());
      await settle();
      await answer(weight(70.2));
      final v = await view();
      expect(v.player.weighIns.single.weightKg, 70.4);
      expect(v.today.chat.last.text, SystemCopy.chatWeightNewer);
      expect(v.today.chat.last.entries, isEmpty);
    });

    test('what the page shows is sent along', () async {
      await start();
      await ctl().sendChat(
        'why?',
        page: ChatPage.progress,
        about: '2026-12-20',
      );
      await settle();
      expect(brain.contexts.last['about'], '2026-12-20');
      expect(
        ChatMessage.fromJson(repo.days[today]!.chat.last.toJson()).about,
        '2026-12-20',
      );
    });

    test('the appeal is offered only while it is open', () async {
      final appeal = offers(const [
        ChatOffer(kind: OfferKind.openPage, page: ChatPage.appeal),
      ]);
      await start();
      expect((await say('x', appeal)).offers, hasLength(1));
      expect('${brain.contexts.last['possible']}', contains('appeal'));
      repo.days[today] = repo.days[today]!.copyWith(
        outcome: DayOutcome.cleared,
      );
      c.dispose();
      await start();
      expect((await say('x', appeal)).offers, isEmpty);
      expect('${brain.contexts.last['possible']}', isNot(contains('appeal')));
    });

    test('goal reached: no lower target, a higher one is fine', () async {
      repo.player = repo.player!.copyWith(
        bodyChecks: [
          BodyCheck(
            date: today.addDays(-3),
            waistCm: 80,
            weightKg: 70.5,
            bellyVisible: false,
          ),
        ],
        acceptedKcal: 2000,
      );
      await start();
      final low = await say('x', offer(OfferKind.target, kcal: 1900));
      expect(low.offers, isEmpty);
      expect((await view()).player.targetSuggestion, isNull);
      final high = await say('x', offer(OfferKind.target, kcal: 2100));
      expect(high.offers.single.kcal, 2100);
    });
  });
}
