import 'package:arise/core/local_date.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/quest_generator.dart';
import 'package:arise/domain/records.dart' show exerciseKey;
import 'package:arise/domain/system_directive.dart';

// The only two limits the AI System cannot break.
const int maxAiQuestMinutes = 90;

/// The morning Awakening must fit in this many minutes.
const int maxAwakeningMinutes = 10;

/// Direct core/ab work is refused by name, whatever the AI says.
const _coreWords = [
  'crunch',
  'sit-up',
  'sit up',
  'situp',
  'plank',
  'hollow',
  'leg raise',
  'knee raise',
  'russian twist',
  'v-up',
  'v up',
  'dead bug',
  'bicycle',
  'flutter kick',
  'ab wheel',
  'ab roll',
  'rollout',
  'toes to bar',
  'toes-to-bar',
  'windshield',
  'side bend',
  'dragon flag',
  'l-sit',
  'l sit',
  'jackknife',
  'oblique',
  'superman',
  'bird dog',
  'scissor kick',
  'heel touch',
];

bool isCoreExercise(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'\babs?\b|\bcore\b').hasMatch(n)) return true;
  return _coreWords.any(n.contains);
}

/// When the stored rule-based quest takes over for the day.
bool pastAiCutoff(DateTime now) =>
    now.hour > 20 || (now.hour == 20 && now.minute >= 30) || now.hour < 1;

String _slug(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

String? _text(Object? v, [int max = maxSystemTextLength]) {
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty) return null;
  return t.length > max ? t.substring(0, max) : t;
}

int? _int(Object? v) => v is num && v.isFinite ? v.round() : null;

/// Turns an untrusted AI quest into a [QuestPlan], or null if unusable.
/// Core sets are dropped; a quest over [maxAiQuestMinutes] is refused, and so
/// is one thinner than the minimum for its kind/focus (normal 4 exercises /
/// 10 sets, recovery 3 / 6, any other kind 3 exercises). [minExercises] and
/// [minSets] override those defaults. Stats clamp to 0..5; with [baseXp], xp
/// clamps to `[baseXp ~/ 2, baseXp * 2]`.
QuestPlan? parseAiQuest(
  Object? raw, {
  required QuestKind kind,
  required Focus focus,
  int? baseXp,
  int? minExercises,
  int? minSets,
}) {
  if (raw is! Map) return null;
  final rawSets = raw['sets'];
  if (rawSets is! List) return null;
  final sets = <ExerciseSet>[];
  for (final r in rawSets) {
    if (r is! Map) continue;
    final name = _text(r['name'], 60);
    if (name == null || isCoreExercise(name)) continue;
    final reps = _int(r['reps']);
    final seconds = _int(r['seconds']);
    final validReps = reps != null && reps >= 1 && reps <= 500;
    final validSecs = seconds != null && seconds >= 5 && seconds <= 3600;
    if (!validReps && !validSecs) continue;
    sets.add(
      ExerciseSet(
        exerciseId: 'ai:${_slug(name)}',
        name: name,
        cue: _text(r['cue']),
        targetReps: validReps ? reps : null,
        targetSeconds: validReps ? null : seconds,
        amrap: r['amrap'] == true && validReps,
        restSeconds: _int(r['restSeconds'])?.clamp(10, 300),
      ),
    );
  }
  if (sets.isEmpty) return null;

  final (defExercises, defSets) = kind == QuestKind.normal
      ? (focus == Focus.recovery ? (3, 6) : (4, 10))
      : (3, 0);
  final distinct = {
    for (final x in sets) exerciseKey(x.name ?? x.exerciseId),
  }.length;
  if (distinct < (minExercises ?? defExercises)) return null;
  if (sets.length < (minSets ?? defSets)) return null;

  final s = raw['stats'];
  int stat(String k) => s is Map ? (_int(s[k]) ?? 0).clamp(0, 5) : 0;
  final draft = QuestPlan(
    kind: kind,
    focus: focus,
    sets: sets,
    estimatedMinutes: 0,
    xp: baseXp == null
        ? (_int(raw['xp']) ?? 0).clamp(0, 1 << 30)
        : (_int(raw['xp']) ?? baseXp).clamp(baseXp ~/ 2, baseXp * 2),
    stats: Stats(
      str: stat('str'),
      agi: stat('agi'),
      vit: stat('vit'),
      sen: stat('sen'),
    ),
  );
  // Use the larger of our estimate and the AI's own, so rest-heavy plans
  // cannot sneak past the cap.
  final aiMinutes = _int(raw['minutes']) ?? 0;
  final minutes = [
    estimateMinutes(draft),
    aiMinutes,
  ].reduce((a, b) => a > b ? a : b);
  if (minutes > maxAiQuestMinutes) return null;
  return draft.copyWith(estimatedMinutes: minutes);
}

/// Everything the AI System sends for one day.
class DailyOrders {
  const DailyOrders({
    required this.directive,
    this.quest,
    this.penalty,
    this.awakening,
    this.movement,
  });

  /// Messages (brief, warnings) and legacy tuning knobs.
  final SystemDirective directive;

  /// Raw quest JSON, parsed by the controller with the day's kind/focus.
  final Object? quest;
  final Object? penalty;

  /// Raw morning Awakening JSON (10 minutes or less).
  final Object? awakening;

  /// Daily movement side quest (steps or minutes), if the System set one.
  final Movement? movement;
}

class RankVerdict {
  const RankVerdict({
    required this.date,
    required this.rank,
    required this.reason,
  });

  factory RankVerdict.fromJson(Map<String, dynamic> j) => RankVerdict(
    date: LocalDate.parse(j['date'] as String),
    rank: Rank.values.byName(j['rank'] as String),
    reason: j['reason'] as String,
  );

  final LocalDate date;
  final Rank rank;
  final String reason;

  Map<String, dynamic> toJson() => {
    'date': date.toKey(),
    'rank': rank.name,
    'reason': reason,
  };

  @override
  bool operator ==(Object other) =>
      other is RankVerdict &&
      other.date == date &&
      other.rank == rank &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(date, rank, reason);
}

/// What the AI System remembers between days (stored with the player).
class SystemMemory {
  const SystemMemory({
    this.rulebook,
    this.lastReview,
    this.verdicts = const [],
  });

  factory SystemMemory.fromJson(Map<String, dynamic> j) => SystemMemory(
    rulebook: j['rulebook'] as String?,
    lastReview: j['lastReview'] == null
        ? null
        : LocalDate.parse(j['lastReview'] as String),
    verdicts: [
      for (final v in (j['verdicts'] as List?) ?? const [])
        RankVerdict.fromJson(Map<String, dynamic>.from(v as Map)),
    ],
  );

  static const keepVerdicts = 12;
  static const reviewEveryDays = 7;

  final String? rulebook;
  final LocalDate? lastReview;
  final List<RankVerdict> verdicts;

  bool reviewDue(LocalDate today) =>
      lastReview == null ||
      today.compareTo(lastReview!.addDays(reviewEveryDays)) >= 0;

  SystemMemory record(RankVerdict v, {String? rulebook}) => SystemMemory(
    rulebook: rulebook ?? this.rulebook,
    lastReview: v.date,
    verdicts: [
      ...verdicts,
      v,
    ].reversed.take(keepVerdicts).toList().reversed.toList(),
  );

  Map<String, dynamic> toJson() => {
    'rulebook': rulebook,
    'lastReview': lastReview?.toKey(),
    'verdicts': [for (final v in verdicts) v.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is SystemMemory &&
      other.rulebook == rulebook &&
      other.lastReview == lastReview &&
      other.verdicts.length == verdicts.length &&
      Iterable.generate(
        verdicts.length,
      ).every((i) => other.verdicts[i] == verdicts[i]);

  @override
  int get hashCode =>
      Object.hash(rulebook, lastReview, Object.hashAll(verdicts));
}

/// A parsed rank review. [rulebook] is set only when the AI wrote one.
class RankReview {
  const RankReview({required this.rank, required this.reason, this.rulebook});
  final Rank rank;
  final String reason;
  final String? rulebook;
}

RankReview? parseRankReview(Map<String, dynamic> j) {
  final rankName = j['rank'];
  final rank = Rank.values.where((r) => r.name == rankName).firstOrNull;
  final reason = _text(j['reason'], 400);
  if (rank == null || reason == null) return null;
  return RankReview(
    rank: rank,
    reason: reason,
    rulebook: _text(j['rulebook'], 4000),
  );
}
