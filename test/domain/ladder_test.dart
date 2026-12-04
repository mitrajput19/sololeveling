import 'dart:io';

import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/ladder.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );
  final push = lib.ladder('push'); // all bodyweight, ceil 20
  final core = lib.ladder('conditioning'); // step 0 jumping_jacks, timed

  LadderPosition pos(int step, int reps, int streak) =>
      LadderPosition(step: step, reps: reps, hitStreak: streak);

  test('all sets hit and final AMRAP >= target+3 raises reps by 1', () {
    final r = advance(
      pos(0, 10, 0),
      push,
      finalSetAmrap: 13,
      loggedPerSet: [10, 10, 13],
    );
    expect(r, pos(0, 11, 0));
  });

  test('catch-up: 15 against a target of 8 jumps to 13', () {
    final r = advance(
      pos(0, 8, 0),
      push,
      finalSetAmrap: 15,
      loggedPerSet: [8, 8, 15],
    );
    expect(r.reps, 13);
  });

  test('catch-up never passes the ceiling', () {
    final r = advance(
      pos(0, 10, 0),
      push,
      finalSetAmrap: 40,
      loggedPerSet: [10, 10, 40],
    );
    expect(r.reps, repCeilFor(push.equipmentAt(0)));
  });

  test('timed catch-up: 60 s against 30 s jumps to 50 s', () {
    final r = advance(
      pos(0, 30, 0),
      core,
      finalSetAmrap: 60,
      loggedPerSet: [30, 30, 60],
    );
    expect(r.reps, 50);
  });

  test('all sets hit but AMRAP < target+3 keeps reps', () {
    final r = advance(
      pos(0, 10, 0),
      push,
      finalSetAmrap: 12,
      loggedPerSet: [10, 10, 12],
    );
    expect(r, pos(0, 10, 0));
  });

  test('timed adds 5 s, capped at secondsCeil', () {
    expect(
      advance(
        pos(0, 40, 0),
        core,
        finalSetAmrap: 50,
        loggedPerSet: [40, 40, 50],
      ),
      pos(0, 45, 0),
    );
    expect(
      advance(
        pos(0, 118, 0),
        core,
        finalSetAmrap: 130,
        loggedPerSet: [118, 118, 130],
      ).reps,
      120,
    );
  });

  test('promotes after 2 consecutive ceiling sessions', () {
    final a = advance(
      pos(0, 20, 0),
      push,
      finalSetAmrap: 20,
      loggedPerSet: [20, 20, 20],
    );
    expect(a, pos(0, 20, 1));
    final b = advance(a, push, finalSetAmrap: 21, loggedPerSet: [20, 20, 21]);
    expect(b, pos(1, repFloor, 0));
  });

  test('timed promotion resets to secondsFloor', () {
    final b = advance(
      pos(0, 120, 1),
      core,
      finalSetAmrap: 120,
      loggedPerSet: [120, 120, 120],
    );
    expect(b, pos(1, secondsFloor, 0));
  });

  test('miss resets hitStreak and changes nothing', () {
    final r = advance(
      pos(2, 15, 1),
      push,
      finalSetAmrap: 18,
      loggedPerSet: [15, 14, 18],
    );
    expect(r, pos(2, 15, 0));
  });

  test('never exceeds last step', () {
    final last = push.steps.length - 1;
    final r = advance(
      pos(last, 20, 1),
      push,
      finalSetAmrap: 20,
      loggedPerSet: [20, 20, 20],
    );
    expect(r.step, last);
    expect(r.reps, 20);
  });

  test('promotion reps -> seconds starts at secondsFloor', () {
    final c = lib.ladder('core'); // dead_bug (reps) -> plank (seconds)
    final r = advance(
      pos(0, 20, 1),
      c,
      finalSetAmrap: 20,
      loggedPerSet: [20, 20, 20],
    );
    expect(r, pos(1, secondsFloor, 0));
  });

  test('promotion seconds -> reps starts at repFloor', () {
    final c = lib.ladder(
      'conditioning',
    ); // mountain_climbers (s) -> squat_thrusts
    final r = advance(
      pos(2, 120, 1),
      c,
      finalSetAmrap: 120,
      loggedPerSet: [120, 120, 120],
    );
    expect(r, pos(3, repFloor, 0));
  });

  test('hitStreak capped at 2 on the last step', () {
    final last = push.steps.length - 1;
    final r = advance(
      pos(last, 20, 2),
      push,
      finalSetAmrap: 20,
      loggedPerSet: [20, 20, 20],
    );
    expect(r, pos(last, 20, 2));
  });

  test('db5 ladder step uses ceiling 25', () {
    final squat = lib.ladder('squat'); // step 1 goblet_squat_5
    final r = advance(
      pos(1, 24, 0),
      squat,
      finalSetAmrap: 30,
      loggedPerSet: [24, 24, 30],
    );
    expect(r, pos(1, 25, 1));
  });
}
