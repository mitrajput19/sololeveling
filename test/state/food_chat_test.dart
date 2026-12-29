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

MealEstimate est(int kcal) => MealEstimate(
  low: kcal,
  high: kcal,
  items: [MealItem(name: 'x', portion: '', kcal: kcal, proteinG: 10)],
);
ChatReply logs(int kcal, {String text = 'Dal next.'}) => ChatReply(
  text: text,
  actions: [
    ChatAction(kind: ChangeKind.log, text: 'thali', estimate: est(kcal)),
  ],
);

void main() {
  late ExerciseLibrary lib;
  setUpAll(() {
    lib = ExerciseLibrary.fromJson(
      File('assets/exercises.json').readAsStringSync(),
    );
  });
  const today = LocalDate(2026, 12, 28);
  late MemoryRepository repo;
  late FixedClock clock;
  late _Brain brain;
  late ProviderContainer c;
  setUp(() {
    clock = FixedClock(DateTime(2026, 12, 28, 13));
    repo = MemoryRepository()
      ..player = PlayerState.initial(clock.time).copyWith(
        profile: const BodyProfile(heightCm: 172.7, age: 25, sex: Sex.male),
        bodyChecks: const [BodyCheck(date: today, waistCm: 94, weightKg: 70.5)],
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

  Future<void> start({SystemBrain? ai}) async {
    c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        repositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith((ref) async => lib),
        systemBrainProvider.overrideWithValue(ai ?? brain),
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

  test('saved first, then answered and logged', () async {
    await start();
    await ctl().sendChat('  thali ');
    await settle();
    var v = await view();
    expect(repo.days[today]!.chat.single.text, 'thali');
    expect(v.today.chat.single.pending, isTrue);
    expect(v.answeringChat, v.today.chat.single.id);
    expect((brain.contexts.single['chat'] as Map)['message'], 'thali');
    expect(brain.contexts.single['daily'], hasLength(1));

    await answer(logs(700));
    v = await view();
    expect(eatenKcal(v.today.meals), 700);
    expect(v.today.chat.map((m) => m.fromPlayer), [true, false]);
    expect(v.today.chat.first.pending, isFalse);
    expect(v.today.chat.last.changes.single.kind, ChangeKind.log);
    expect(v.answeringChat, isNull);
    expect(repo.days[today], v.today);
  });

  test('account switch while asking: the new account is answered', () async {
    final other = MemoryRepository()
      ..player = repo.player
      ..days[today] = DayRecord(
        date: today,
        timeZone: 'IST',
        chat: [
          ChatMessage(
            id: 'b',
            fromPlayer: true,
            text: 'from B',
            at: clock.time,
            pending: true,
          ),
        ],
      );
    await start();
    await ctl().sendChat('from A');
    await settle();
    final first = brain.answers.single;
    c.updateOverrides([
      clockProvider.overrideWithValue(clock),
      repositoryProvider.overrideWithValue(other),
      libraryProvider.overrideWith((ref) async => lib),
      systemBrainProvider.overrideWithValue(brain),
    ]);
    await view();
    await settle();
    expect((brain.contexts.last['chat'] as Map)['message'], 'from B');
    first.complete(logs(700));
    await settle();
    expect((await view()).answeringChat, 'b');
    await answer(const ChatReply(text: 'hello B'));
    final v = await view();
    expect(v.today.chat.last.text, 'hello B');
    expect(v.today.meals, isEmpty);
  });

  test('a question changes no meals', () async {
    await start();
    await ctl().sendChat('can I eat vada pav?');
    await settle();
    await answer(const ChatReply(text: 'It fits.'));
    final v = await view();
    expect(v.today.meals, isEmpty);
    expect(v.today.chat.last.text, 'It fits.');
  });

  test('one at a time, each reply under its own message', () async {
    await start();
    await ctl().sendChat('one');
    await ctl().sendChat('two');
    await settle();
    expect(brain.answers, hasLength(1));
    await answer(const ChatReply(text: 'r1'));
    expect(brain.answers, hasLength(2));
    final history = (brain.contexts.last['chat'] as Map)['history'] as List;
    expect('$history', contains('r1'));
    await answer(const ChatReply(text: 'r2'));
    expect((await view()).today.chat.map((m) => m.text), [
      'one',
      'r1',
      'two',
      'r2',
    ]);
  });

  test('no answer: stays pending; refresh and retry ask again', () async {
    await start();
    await ctl().sendChat('thali');
    await settle();
    await answer(null);
    expect((await view()).today.chat.single.pending, isTrue);
    expect((await view()).answeringChat, isNull);
    await ctl().refresh();
    await settle();
    expect(brain.answers, hasLength(2));
    await answer(null);
    unawaited(ctl().retryChat());
    unawaited(ctl().retryChat());
    await settle();
    expect(brain.answers, hasLength(3));
    await answer(logs(500));
    expect(eatenKcal((await view()).today.meals), 500);
  });

  test('a stuck message can be deleted; the next is answered', () async {
    await start();
    await ctl().sendChat('stuck');
    await ctl().sendChat('next');
    await settle();
    await answer(null);
    await ctl().deleteChat((await view()).today.chat.first.id);
    await settle();
    expect((brain.contexts.last['chat'] as Map)['message'], 'next');
    await answer(const ChatReply(text: 'ok'));
    final chat = (await view()).today.chat;
    expect(chat.map((m) => m.text), ['next', 'ok']);
    // An answered message is not deleted this way.
    await ctl().deleteChat(chat.first.id);
    expect((await view()).today.chat, hasLength(2));
  });

  test('deleted while being answered: the late answer does nothing', () async {
    await start();
    await ctl().sendChat('thali');
    await settle();
    await ctl().deleteChat((await view()).today.chat.single.id);
    await answer(logs(700));
    final v = await view();
    expect(v.today.chat, isEmpty);
    expect(v.today.meals, isEmpty);
  });

  test('a meal gone meanwhile is not revived, and that is said', () async {
    await start();
    await ctl().logAgain(
      Meal(id: 'old', text: 'dal', at: clock.time, estimate: est(300)),
    );
    final id = (await view()).today.meals.single.id;
    await ctl().sendChat('it was 2 dal');
    await settle();
    await ctl().deleteMeal(id);
    await answer(
      ChatReply(
        text: 'Corrected.',
        actions: [
          ChatAction(
            kind: ChangeKind.correct,
            mealId: id,
            text: '2 dal',
            estimate: est(600),
          ),
        ],
      ),
    );
    final v = await view();
    expect(v.today.meals, isEmpty);
    expect(v.today.chat.last.text, SystemCopy.chatNothingChanged);
    expect(v.today.chat.last.changes, isEmpty);
  });

  test('some changes unusable: said in words, the rest applied', () async {
    await start();
    await ctl().sendChat('thali and more');
    await settle();
    final r = logs(700);
    await answer(ChatReply(text: 'Done.', actions: r.actions, dropped: 1));
    final v = await view();
    expect(eatenKcal(v.today.meals), 700);
    expect(v.today.chat.last.text, SystemCopy.chatPartly);
  });

  test('answered after the day changed: logged on its own day', () async {
    clock.time = DateTime(2026, 12, 28, 23, 50);
    await start();
    await ctl().sendChat('kheer');
    await settle();
    await answer(null);
    clock.time = DateTime(2026, 12, 29, 7);
    await ctl().refresh();
    await settle();
    await answer(logs(300));
    final v = await view();
    expect(v.today.date, today.addDays(1));
    expect(v.today.meals, isEmpty);
    expect(eatenKcal(repo.days[today]!.meals), 300);
    expect(repo.days[today]!.chat, hasLength(2));
    // Yesterday's changes are final.
    await expectLater(
      ctl().undoChat(repo.days[today]!.chat.last.id, 0),
      throwsStateError,
    );
  });

  test('undo restores; refused once the meal changed again', () async {
    await start();
    await ctl().sendChat('thali');
    await settle();
    await answer(logs(700));
    var v = await view();
    await ctl().undoChat(v.today.chat.last.id, 0);
    v = await view();
    expect(v.today.meals, isEmpty);
    expect(v.today.chat.last.changes.single.undone, isTrue);
    await expectLater(
      ctl().undoChat(v.today.chat.last.id, 0),
      throwsStateError,
    );
  });

  test('log again and an eaten option count at once, AI off', () async {
    await start(ai: const NoopSystemBrain());
    await ctl().logAgain(
      Meal(
        id: 'old',
        text: 'Poha',
        at: DateTime(2026, 12, 20),
        estimate: est(300),
      ),
    );
    await ctl().logOption(
      const MealOption(text: 'Dal, 2 rotis', kcal: 420, proteinG: 18, why: ''),
    );
    final v = await view();
    expect(eatenKcal(v.today.meals), 720);
    expect(v.today.meals.first.at, clock.time);
    expect(v.today.chat, hasLength(2));
    await ctl().undoChat(v.today.chat.first.id, 0);
    expect(eatenKcal((await view()).today.meals), 420);
  });

  test('over the target: extra quest offered, undo withdraws it', () async {
    await start();
    await ctl().sendChat('feast');
    await settle();
    await answer(logs(2100));
    var v = await view();
    expect(v.today.extraQuest, isNotNull);
    await ctl().undoChat(v.today.chat.last.id, 0);
    v = await view();
    expect(v.today.extraQuest, isNull);
  });

  test('empty or too long is refused; nothing saved', () async {
    await start();
    await expectLater(ctl().sendChat('x' * 501), throwsArgumentError);
    await expectLater(ctl().sendChat('  '), throwsArgumentError);
    expect((await view()).today.chat, isEmpty);
  });
}
