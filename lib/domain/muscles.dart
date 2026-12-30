import 'package:arise/core/local_date.dart';
import 'package:arise/domain/ai_system.dart' show isCoreExercise;
import 'package:arise/domain/exercise_library.dart';
import 'package:arise/domain/exercise_tag.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart' show weeklySetTarget;
import 'package:arise/domain/records.dart' show exerciseKey, exerciseName;

export 'package:arise/domain/exercise_tag.dart';

const muscleWindowDays = 7;
const _helpingShare = 0.5;

// Phrases are written as [exerciseKey] spells them: lower case, singular,
// words joined by '-'. They match whole words only.

const _easy = [
  'stretch',
  'stretching',
  'mobility',
  'yoga',
  'pose',
  'cat-cow',
  'foam',
  'arm-swing',
  'leg-swing',
  'arm-circle',
];

/// Checked before the cardio words they contain.
const _exceptions = {
  'wall-walk': ExerciseTag.muscles(Muscle.shoulders),
  'skater-squat': _squat,
};

const _cardio = [
  'jump',
  'jumping',
  'jack',
  'burpee',
  'run',
  'running',
  'sprint',
  'jog',
  'jogging',
  'walk',
  'hike',
  'climber',
  'high-knee',
  'butt-kick',
  'squat-thrust',
  'skater',
  'hop',
  'skip',
  'skipping',
  'rope',
  'boxing',
  'crawl',
  'inchworm',
  'cycling',
  'stair',
];

const _press = ExerciseTag.muscles(Muscle.shoulders, [Muscle.triceps]);
const _pushUp = ExerciseTag.muscles(Muscle.chest, [Muscle.triceps]);
const _tricep = ExerciseTag.muscles(Muscle.triceps);
const _dip = ExerciseTag.muscles(Muscle.triceps, [Muscle.chest]);
const _delt = ExerciseTag.muscles(Muscle.shoulders);
const _row = ExerciseTag.muscles(Muscle.back, [Muscle.biceps]);
const _curl = ExerciseTag.muscles(Muscle.biceps);
const _squat = ExerciseTag.muscles(Muscle.quads, [Muscle.glutes]);
const _thruster = ExerciseTag.muscles(Muscle.quads, [
  Muscle.shoulders,
  Muscle.glutes,
]);
const _hinge = ExerciseTag.muscles(Muscle.hamstrings, [Muscle.glutes]);
const _glute = ExerciseTag.muscles(Muscle.glutes, [Muscle.hamstrings]);

final _phrases = <String, ExerciseTag>{
  'push-up': _pushUp,
  'pushup': _pushUp,
  'press-up': _pushUp,
  'floor-press': _pushUp,
  'chest-press': _pushUp,
  'bench-press': _pushUp,
  'chest-fly': const ExerciseTag.muscles(Muscle.chest),
  'floor-fly': const ExerciseTag.muscles(Muscle.chest),
  'fly': const ExerciseTag.muscles(Muscle.chest),
  'flye': const ExerciseTag.muscles(Muscle.chest),
  'close-grip-push-up': _dip,
  'close-push-up': _dip,
  'diamond-push-up': _dip,
  'tricep-push-up': _dip,
  'dip': _dip,
  'close-grip-floor-press': _dip,
  'tricep': _tricep,
  'tricep-extension': _tricep,
  'overhead-tricep-extension': _tricep,
  'overhead-extension': _tricep,
  'kickback': _tricep,
  'skull-crusher': _tricep,
  'pike-push-up': _press,
  'handstand-push-up': _press,
  'handstand': _delt,
  'overhead-press': _press,
  'shoulder-press': _press,
  'military-press': _press,
  'push-press': _press,
  'arnold-press': _press,
  'z-press': _press,
  'dumbbell-press': _press,
  'incline-dumbbell-press': _pushUp,
  'incline-press': _pushUp,
  'lateral-raise': _delt,
  'front-raise': _delt,
  'side-raise': _delt,
  'y-raise': _delt,
  'reverse-fly': _delt,
  'rear-delt-fly': _delt,
  'reverse-flye': _delt,
  'rear-delt': _delt,
  'upright-row': _delt,
  'row': _row,
  'renegade-row': _row,
  'pull-up': _row,
  'pullup': _row,
  'chin-up': _row,
  'pulldown': _row,
  'pullover': const ExerciseTag.muscles(Muscle.back, [Muscle.chest]),
  'shrug': const ExerciseTag.muscles(Muscle.back),
  'curl': _curl,
  'hammer-curl': _curl,
  'leg-curl': const ExerciseTag.muscles(Muscle.hamstrings),
  'hamstring-curl': const ExerciseTag.muscles(Muscle.hamstrings),
  'nordic-curl': const ExerciseTag.muscles(Muscle.hamstrings),
  'squat': _squat,
  'lunge': _squat,
  'step-up': _squat,
  'wall-sit': _squat,
  'leg-extension': const ExerciseTag.muscles(Muscle.quads),
  'thruster': _thruster,
  'squat-to-press': _thruster,
  'squat-to-overhead-press': _thruster,
  'deadlift': _hinge,
  'romanian-deadlift': _hinge,
  'rdl': _hinge,
  'good-morning': _hinge,
  'swing': _glute,
  'hip-thrust': _glute,
  'glute-bridge': _glute,
  'bridge': _glute,
  'glute-kickback': _glute,
  'donkey-kick': _glute,
  'fire-hydrant': _glute,
  'clamshell': _glute,
  'hip-abduction': _glute,
};

final _longestFirst = _phrases.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

/// The name without a load in brackets, as a key.
String _plainKey(String name) =>
    exerciseKey(name.replaceAll(RegExp(r'\([^)]*\)'), ' '));

final _libraryKeys = Expando<Map<String, ExerciseDef>>();

ExerciseTag _libraryTag(ExerciseDef def) {
  if (def.id == 'mobility_flow') return const ExerciseTag.other();
  if (def.muscles.any(const {'legs', 'full body', 'heart'}.contains)) {
    return const ExerciseTag.conditioning();
  }
  final muscles = [for (final m in def.muscles) ?muscleNamed(m)];
  // Core first with a helping muscle is still a core exercise.
  return muscles.isEmpty || def.muscles.first != muscles.first.name
      ? const ExerciseTag.other()
      : ExerciseTag.muscles(muscles.first, muscles.sublist(1));
}

/// What [s] trains: its own tag, the library's, or what its name says. Null
/// when nobody knows; it is then listed, never guessed.
ExerciseTag? tagOf(ExerciseSet s, ExerciseLibrary lib) {
  final key = _plainKey(s.name ?? s.exerciseId);
  bool has(String phrase) => '-$key-'.contains('-$phrase-');
  // The System tags stretches with the muscle they stretch; that is no set.
  if (_easy.any(has)) return const ExerciseTag.other();
  if (s.tag != null) return s.tag;
  final def = lib.tryById(s.exerciseId);
  if (def != null) return _libraryTag(def);
  final byName = (_libraryKeys[lib] ??= {
    for (final e in lib.exercises) _plainKey(e.name): e,
  })[key];
  if (byName != null) return _libraryTag(byName);

  for (final e in _exceptions.entries) {
    if (has(e.key)) return e.value;
  }
  if (_cardio.any(has)) return const ExerciseTag.conditioning();
  final phrase = _longestFirst.where(has).firstOrNull;
  if (phrase != null) return _phrases[phrase];
  return isCoreExercise(s.name ?? '') ? const ExerciseTag.other() : null;
}

/// Finished sets per muscle in the last [muscleWindowDays] days.
class MuscleWeek {
  const MuscleWeek({
    required this.goal,
    required this.sets,
    required this.lastTrained,
    required this.byExercise,
    required this.conditioningSets,
    required this.unknown,
  });

  final int goal, conditioningSets;

  /// All eight; a helping muscle gets half a set.
  final Map<Muscle, double> sets;

  /// The last day it was the main muscle, in all the days given.
  final Map<Muscle, LocalDate> lastTrained;

  /// Exercise name to its share of the muscle's sets, most first.
  final Map<Muscle, Map<String, double>> byExercise;

  /// Exercises whose muscles nobody knows, with their sets.
  final Map<String, int> unknown;

  double missing(Muscle m) => sets[m]! >= goal ? 0 : goal - sets[m]!;

  /// Most missing first.
  List<Muscle> get ranked => [...Muscle.values]
    ..sort((a, b) {
      final d = missing(b).compareTo(missing(a));
      return d != 0 ? d : a.index.compareTo(b.index);
    });

  /// Null when every muscle is on goal.
  Muscle? get furthestBehind => missing(ranked.first) > 0 ? ranked.first : null;

  /// Nothing at all was trained.
  bool get isEmpty =>
      conditioningSets == 0 &&
      unknown.isEmpty &&
      sets.values.every((v) => v == 0);
}

/// Every quest of a day; the work was done, whatever it was called.
List<QuestPlan> questsOf(DayRecord d) => [
  ?d.quest,
  ?d.penaltyQuest,
  ?d.awakeningQuest,
  ?d.extraQuest,
];

/// Whether [s] was logged with any work in it.
bool worked(ExerciseSet s) => (s.loggedReps ?? s.loggedSeconds ?? 0) > 0;

MuscleWeek muscleWeek(
  Map<LocalDate, DayRecord> days,
  LocalDate today,
  Rank rank,
  ExerciseLibrary lib,
) {
  final sets = {for (final m in Muscle.values) m: 0.0};
  final last = <Muscle, LocalDate>{};
  final by = {for (final m in Muscle.values) m: <String, double>{}};
  final unknown = <String, int>{};
  var conditioning = 0;
  final first = today.addDays(1 - muscleWindowDays);
  for (final date in days.keys.toList()..sort()) {
    if (date.compareTo(today) > 0) break;
    final inWindow = date.compareTo(first) >= 0;
    final day = days[date]!;
    for (final s in questsOf(day).expand((q) => q.sets).where(worked)) {
      final name = exerciseName(s, lib);
      final tag = tagOf(s, lib);
      if (tag?.main case final main?) last[main] = date;
      if (!inWindow) continue;
      void add(Muscle m, double share) {
        sets[m] = sets[m]! + share;
        by[m]![name] = (by[m]![name] ?? 0) + share;
      }

      switch (tag?.kind) {
        case null:
          unknown[name] = (unknown[name] ?? 0) + 1;
        case TagKind.conditioning:
          conditioning++;
        case TagKind.other:
          break;
        case TagKind.muscles:
          add(tag!.main!, 1);
          for (final m in tag.helping) {
            add(m, _helpingShare);
          }
      }
    }
  }
  return MuscleWeek(
    goal: weeklySetTarget(rank),
    sets: sets,
    lastTrained: last,
    byExercise: {
      for (final e in by.entries)
        e.key: Map.fromEntries(
          e.value.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
        ),
    },
    conditioningSets: conditioning,
    unknown: unknown,
  );
}
