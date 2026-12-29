/// The muscles counted per week. Core is left out: the Player chose no
/// direct core work, so it is never a gap.
enum Muscle {
  chest,
  back,
  shoulders,
  biceps,
  triceps,
  quads,
  hamstrings,
  glutes,
}

/// [other] is a known exercise that trains none of the eight, like a plank or
/// a stretch.
enum TagKind { muscles, conditioning, other }

/// What an exercise trains.
class ExerciseTag {
  const ExerciseTag.muscles(Muscle this.main, [this.helping = const []])
    : kind = TagKind.muscles;
  const ExerciseTag.conditioning()
    : kind = TagKind.conditioning,
      main = null,
      helping = const [];
  const ExerciseTag.other()
    : kind = TagKind.other,
      main = null,
      helping = const [];

  final TagKind kind;
  final Muscle? main;
  final List<Muscle> helping;

  Map<String, dynamic> toJson() => switch (kind) {
    TagKind.muscles => {
      'main': main!.name,
      if (helping.isNotEmpty) 'helping': [for (final m in helping) m.name],
    },
    TagKind.conditioning => {'conditioning': true},
    TagKind.other => const {},
  };

  @override
  bool operator ==(Object other) =>
      other is ExerciseTag &&
      other.kind == kind &&
      other.main == main &&
      other.helping.length == helping.length &&
      Iterable.generate(
        helping.length,
      ).every((i) => other.helping[i] == helping[i]);

  @override
  int get hashCode => Object.hash(kind, main, Object.hashAll(helping));
}

Muscle? muscleNamed(Object? v) =>
    Muscle.values.where((m) => m.name == v).firstOrNull;

/// Reads a stored or AI-given (untrusted) tag; null when unusable.
ExerciseTag? parseTag(Object? raw) {
  if (raw is! Map) return null;
  if (raw['conditioning'] == true) return const ExerciseTag.conditioning();
  final main = muscleNamed(raw['main']);
  if (main == null) return null;
  final helping = <Muscle>{
    if (raw['helping'] case final List list)
      for (final h in list) ?muscleNamed(h),
  }..remove(main);
  return ExerciseTag.muscles(main, helping.toList());
}
