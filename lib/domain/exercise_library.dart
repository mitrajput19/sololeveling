import 'dart:convert';

import 'package:arise/domain/models.dart';

const int repFloor = 8;
const int secondsFloor = 20;
const int secondsCeil = 120;

/// Rep ceiling by equipment: light dumbbells go higher before moving on.
int repCeilFor(String equipment) =>
    (equipment == 'db2' || equipment == 'db5') ? 25 : 20;

class ExerciseDef {
  const ExerciseDef({
    required this.id,
    required this.name,
    required this.cue,
    required this.muscles,
    required this.equipment,
    required this.measure,
    required this.stat,
  });

  factory ExerciseDef.fromJson(Map<String, dynamic> j) => ExerciseDef(
    id: j['id'] as String,
    name: j['name'] as String,
    cue: j['cue'] as String,
    muscles: List<String>.from(j['muscles'] as List),
    equipment: j['equipment'] as String,
    measure: j['measure'] as String,
    stat: StatType.values.firstWhere(
      (s) => s.name == j['stat'],
      orElse: () => throw FormatException('Unknown stat', j['stat']),
    ),
  );

  final String id, name, cue, equipment, measure;
  final List<String> muscles;
  final StatType stat;

  bool get timed => measure == 'seconds';
}

class Ladder {
  const Ladder({
    required this.id,
    required this.family,
    required this.steps,
    this.stepEquipment = const [],
    this.stepMeasure = const [],
  });

  final String id, family;
  final List<String> steps;

  /// Equipment of each step (parallel to [steps]); empty means bodyweight.
  final List<String> stepEquipment;

  /// Measure of each step ('reps' | 'seconds'); empty means reps.
  final List<String> stepMeasure;

  bool timedAt(int step) =>
      step < stepMeasure.length && stepMeasure[step] == 'seconds';

  String equipmentAt(int step) =>
      step < stepEquipment.length ? stepEquipment[step] : 'bodyweight';
}

class ExerciseLibrary {
  ExerciseLibrary._(this.exercises, this.ladders)
    : _byId = {for (final e in exercises) e.id: e};

  factory ExerciseLibrary.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final exercises = [
      for (final e in j['exercises'] as List)
        ExerciseDef.fromJson(e as Map<String, dynamic>),
    ];
    final byId = {for (final e in exercises) e.id: e};
    final ladders = <Ladder>[];
    for (final l in j['ladders'] as List) {
      final m = l as Map<String, dynamic>;
      final steps = List<String>.from(m['steps'] as List);
      ladders.add(
        Ladder(
          id: m['id'] as String,
          family: m['family'] as String,
          steps: steps,
          stepEquipment: [
            for (final s in steps)
              (byId[s] ?? (throw FormatException('Unknown step', s))).equipment,
          ],
          stepMeasure: [for (final s in steps) byId[s]!.measure],
        ),
      );
    }
    return ExerciseLibrary._(exercises, ladders);
  }

  final List<ExerciseDef> exercises;
  final List<Ladder> ladders;
  final Map<String, ExerciseDef> _byId;

  ExerciseDef byId(String id) =>
      _byId[id] ?? (throw ArgumentError('Unknown exercise: $id'));

  ExerciseDef? tryById(String id) => _byId[id];

  /// Name and cue for a set: library entry, or the AI's own text.
  ({String name, String cue}) describe(ExerciseSet s) {
    final def = _byId[s.exerciseId];
    if (def != null) return (name: def.name, cue: def.cue);
    return (name: s.name ?? s.exerciseId, cue: s.cue ?? '');
  }

  Ladder ladder(String id) => ladders.firstWhere(
    (l) => l.id == id,
    orElse: () => throw ArgumentError('Unknown ladder: $id'),
  );
}
