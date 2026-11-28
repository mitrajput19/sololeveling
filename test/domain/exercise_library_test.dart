import 'dart:io';

import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = ExerciseLibrary.fromJson(
    File('assets/exercises.json').readAsStringSync(),
  );

  test('loads all eight ladder families', () {
    expect(lib.ladders.map((l) => l.id).toSet(), {
      'push',
      'squat',
      'hinge',
      'pull',
      'core',
      'conditioning',
      'shoulder',
      'arms',
    });
  });

  test('every ladder has at least 8 steps that resolve', () {
    for (final l in lib.ladders) {
      expect(l.steps.length, greaterThanOrEqualTo(8), reason: l.id);
      for (final s in l.steps) {
        expect(() => lib.byId(s), returnsNormally, reason: s);
      }
    }
  });

  test('only allowed equipment and measure values, cues present', () {
    for (final e in lib.exercises) {
      expect(['bodyweight', 'db2', 'db5', 'db11'], contains(e.equipment));
      expect(['reps', 'seconds'], contains(e.measure));
      expect(e.cue.trim(), isNotEmpty);
      expect(StatType.values, contains(e.stat));
    }
  });

  test('ids unique, fixed exercises exist, ladder lookup', () {
    final ids = lib.exercises.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(lib.byId('brisk_walk').measure, 'seconds');
    expect(lib.byId('mobility_flow').stat, StatType.sen);
    expect(lib.ladder('push').family, 'push');
    expect(() => lib.byId('nope'), throwsA(anything));
  });

  test('rep ceilings', () {
    expect(repCeilFor('db2'), 25);
    expect(repCeilFor('db5'), 25);
    expect(repCeilFor('db11'), 20);
    expect(repCeilFor('bodyweight'), 20);
  });
}
