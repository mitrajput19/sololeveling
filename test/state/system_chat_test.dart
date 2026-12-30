import 'dart:async';
import 'dart:io';

import 'package:arise/core/clock.dart';
import 'package:arise/core/local_date.dart';
import 'package:arise/data/memory_repository.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/domain/system_record.dart';
import 'package:arise/domain/wellness.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Brain extends NoopSystemBrain {
  final contexts = <Map<String, dynamic>>[];
  final answers = <Completer<ChatReply?>>[];
  @override
  bool get enabled => true;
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
}
