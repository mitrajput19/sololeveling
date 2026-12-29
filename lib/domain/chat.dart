import 'package:arise/core/local_date.dart';
import 'package:arise/domain/fuel.dart';
import 'package:arise/domain/models.dart';

const maxChatText = 500, maxChatReply = 600;
const maxChatStored = 100, chatContextMessages = 20;
const _maxActions = 10, _maxOptions = 3;
const _recentCount = 5, _recentDays = 14;

/// What a reply did to the day's meals.
enum ChangeKind { log, correct, delete }

class MealChange {
  const MealChange({
    required this.kind,
    this.before,
    this.after,
    this.undone = false,
  });

  factory MealChange.fromJson(Map<String, dynamic> j) {
    Meal? meal(Object? v) =>
        v is Map ? Meal.fromJson(Map<String, dynamic>.from(v)) : null;
    return MealChange(
      kind: ChangeKind.values.byName(j['kind'] as String),
      before: meal(j['before']),
      after: meal(j['after']),
      undone: (j['undone'] as bool?) ?? false,
    );
  }

  final ChangeKind kind;

  /// The meal as it was (correct, delete) and as it became (log, correct).
  final Meal? before, after;
  final bool undone;

  MealChange asUndone() =>
      MealChange(kind: kind, before: before, after: after, undone: true);

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    if (before != null) 'before': before!.toJson(),
    if (after != null) 'after': after!.toJson(),
    if (undone) 'undone': true,
  };

  @override
  bool operator ==(Object other) =>
      other is MealChange &&
      other.kind == kind &&
      other.before == before &&
      other.after == after &&
      other.undone == undone;

  @override
  int get hashCode => Object.hash(kind, before, after, undone);
}

/// A full meal the System proposes; the Player can log it with one tap.
class MealOption {
  const MealOption({
    required this.text,
    required this.kcal,
    required this.proteinG,
    required this.why,
  });

  factory MealOption.fromJson(Map<String, dynamic> j) => MealOption(
    text: j['text'] as String,
    kcal: (j['kcal'] as num).toInt(),
    proteinG: (j['proteinG'] as num?)?.toInt() ?? 0,
    why: (j['why'] as String?) ?? '',
  );

  final String text, why;
  final int kcal, proteinG;

  MealEstimate get estimate => MealEstimate(
    low: kcal,
    high: kcal,
    items: [MealItem(name: text, portion: '', kcal: kcal, proteinG: proteinG)],
  );

  Map<String, dynamic> toJson() => {
    'text': text,
    'kcal': kcal,
    'proteinG': proteinG,
    'why': why,
  };

  @override
  bool operator ==(Object other) =>
      other is MealOption &&
      other.text == text &&
      other.kcal == kcal &&
      other.proteinG == proteinG &&
      other.why == why;

  @override
  int get hashCode => Object.hash(text, kcal, proteinG, why);
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    this.topic = 'food',
    required this.fromPlayer,
    required this.text,
    required this.at,
    this.pending = false,
    this.changes = const [],
    this.options = const [],
    this.swaps = const [],
  });

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(Object? v, T Function(Map<String, dynamic>) f) => [
      if (v is List)
        for (final e in v) f(Map<String, dynamic>.from(e as Map)),
    ];
    return ChatMessage(
      id: j['id'] as String,
      topic: (j['topic'] as String?) ?? 'food',
      fromPlayer: j['fromPlayer'] as bool,
      text: j['text'] as String,
      at: DateTime.parse(j['at'] as String),
      pending: (j['pending'] as bool?) ?? false,
      changes: list(j['changes'], MealChange.fromJson),
      options: list(j['options'], MealOption.fromJson),
      swaps: list(j['swaps'], FoodSwap.fromJson),
    );
  }

  final String id, topic, text;
  final bool fromPlayer;

  /// The Player's message the System has not answered yet.
  final bool pending;
  final DateTime at;
  final List<MealChange> changes;
  final List<MealOption> options;
  final List<FoodSwap> swaps;

  ChatMessage copyWith({bool? pending, List<MealChange>? changes}) =>
      ChatMessage(
        id: id,
        topic: topic,
        fromPlayer: fromPlayer,
        text: text,
        at: at,
        pending: pending ?? this.pending,
        changes: changes ?? this.changes,
        options: options,
        swaps: swaps,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'topic': topic,
    'fromPlayer': fromPlayer,
    'text': text,
    'at': at.toIso8601String(),
    if (pending) 'pending': true,
    if (changes.isNotEmpty) 'changes': [for (final c in changes) c.toJson()],
    if (options.isNotEmpty) 'options': [for (final o in options) o.toJson()],
    if (swaps.isNotEmpty) 'swaps': [for (final s in swaps) s.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.topic == topic &&
      other.fromPlayer == fromPlayer &&
      other.text == text &&
      other.at == at &&
      other.pending == pending &&
      _eq(other.changes, changes) &&
      _eq(other.options, options) &&
      _eq(other.swaps, swaps);

  @override
  int get hashCode => Object.hash(
    id,
    topic,
    fromPlayer,
    text,
    at,
    pending,
    Object.hashAll(changes),
    Object.hashAll(options),
    Object.hashAll(swaps),
  );
}

bool _eq<T>(List<T> a, List<T> b) =>
    a.length == b.length &&
    Iterable.generate(a.length).every((i) => a[i] == b[i]);

/// One change the System wants to make, already checked for shape.
class ChatAction {
  const ChatAction({
    required this.kind,
    this.mealId,
    this.text = '',
    this.estimate,
  });
  final ChangeKind kind;
  final String? mealId;
  final String text;
  final MealEstimate? estimate;
}

class ChatReply {
  const ChatReply({
    required this.text,
    this.actions = const [],
    this.dropped = 0,
    this.options = const [],
    this.swaps = const [],
    this.extra,
  });
  final String text;
  final List<ChatAction> actions;

  /// Changes the System asked for that could not be read.
  final int dropped;
  final List<MealOption> options;
  final List<FoodSwap> swaps;

  /// Raw extra-quest JSON, checked by `parseExtraQuest`.
  final Object? extra;
}

String _cut(Object? v, int max) {
  final t = v is String ? v.trim() : '';
  return t.length > max ? t.substring(0, max) : t;
}

ChatAction? _action(Object? raw) {
  if (raw is! Map) return null;
  final kind = ChangeKind.values
      .where((k) => k.name == raw['kind'])
      .firstOrNull;
  final id = _cut(raw['mealId'], 60);
  final text = _cut(raw['text'], maxMealTextLength);
  final estimate = parseEstimate(raw);
  final usable = switch (kind) {
    null => false,
    ChangeKind.log => text.isNotEmpty && estimate != null,
    ChangeKind.correct => id.isNotEmpty && estimate != null,
    ChangeKind.delete => id.isNotEmpty,
  };
  return usable
      ? ChatAction(kind: kind!, mealId: id, text: text, estimate: estimate)
      : null;
}

/// Reads untrusted AI output; null when it holds nothing usable.
ChatReply? parseChatReply(Object? raw) {
  if (raw is! Map) return null;
  final text = _cut(raw['text'], maxChatReply);
  final actions = <ChatAction>[];
  var dropped = 0;
  if (raw['actions'] case final List list) {
    for (final a in list) {
      final action = actions.length < _maxActions ? _action(a) : null;
      action == null ? dropped++ : actions.add(action);
    }
  }
  final options = <MealOption>[
    if (raw['options'] case final List list)
      for (final o in list)
        if (o is Map)
          if (o['kcal'] case final num kcal when kcal.isFinite && kcal > 0)
            if (_cut(o['text'], 200) case final t when t.isNotEmpty)
              MealOption(
                text: t,
                kcal: kcal.clamp(1, maxMealKcal).round(),
                proteinG: switch (o['proteinG']) {
                  final num p when p.isFinite => p.clamp(0, 300).round(),
                  _ => 0,
                },
                why: _cut(o['why'], 160),
              ),
  ].take(_maxOptions).toList();
  final swaps = parseSwaps(raw['swaps']);
  if (text.isEmpty &&
      actions.isEmpty &&
      dropped == 0 &&
      options.isEmpty &&
      swaps.isEmpty) {
    return null;
  }
  return ChatReply(
    text: text,
    actions: actions,
    dropped: dropped,
    options: options,
    swaps: swaps,
    extra: raw['extra'],
  );
}

List<Meal> _insert(List<Meal> meals, Meal m) {
  final i = meals.indexWhere((x) => x.at.isAfter(m.at));
  return [...meals]..insert(i < 0 ? meals.length : i, m);
}

/// Applies [actions] to the meals as they are now. An action on a meal that
/// is gone is counted in `dropped`.
({List<Meal> meals, List<MealChange> changes, int dropped}) applyActions(
  List<Meal> meals,
  List<ChatAction> actions, {
  required DateTime at,
  required String Function() newId,
}) {
  var now = meals;
  final changes = <MealChange>[];
  var dropped = 0;
  for (final a in actions) {
    if (a.kind == ChangeKind.log) {
      final m = Meal(id: newId(), text: a.text, at: at, estimate: a.estimate);
      now = _insert(now, m);
      changes.add(MealChange(kind: a.kind, after: m));
      continue;
    }
    final old = now.where((m) => m.id == a.mealId).firstOrNull;
    if (old == null) {
      dropped++;
      continue;
    }
    if (a.kind == ChangeKind.delete) {
      now = [
        for (final m in now)
          if (m.id != old.id) m,
      ];
      changes.add(MealChange(kind: a.kind, before: old));
      continue;
    }
    // A new id, so an estimate still in flight for the old words is dropped.
    final next = Meal(
      id: newId(),
      text: a.text.isEmpty ? old.text : a.text,
      at: old.at,
      estimate: a.estimate,
    );
    now = [for (final m in now) m.id == old.id ? next : m];
    changes.add(MealChange(kind: a.kind, before: old, after: next));
  }
  return (meals: now, changes: changes, dropped: dropped);
}

/// False once undone, or when the meal has changed since.
bool canUndo(MealChange c, List<Meal> meals) =>
    !c.undone &&
    (c.kind == ChangeKind.delete
        ? !meals.any((m) => m.id == c.before!.id)
        : meals.contains(c.after));

List<Meal> undoChange(MealChange c, List<Meal> meals) => switch (c.kind) {
  ChangeKind.log => [
    for (final m in meals)
      if (m != c.after) m,
  ],
  ChangeKind.correct => [for (final m in meals) m == c.after ? c.before! : m],
  ChangeKind.delete => _insert(meals, c.before!),
};

/// Keeps the newest messages; one still waiting for an answer never goes.
List<ChatMessage> trimChat(List<ChatMessage> chat) {
  var extra = chat.length - maxChatStored;
  return [
    for (final m in chat)
      if (m.pending || extra-- <= 0) m,
  ];
}

/// The last different meals with known calories, newest first.
List<Meal> recentMeals(Map<LocalDate, DayRecord> days, LocalDate today) {
  final seen = <String>{};
  return [
    for (var i = 0; i < _recentDays; i++)
      for (final m
          in (days[today.addDays(-i)]?.meals ?? const <Meal>[]).reversed)
        if (m.counted && seen.add(m.text.trim().toLowerCase())) m,
  ].take(_recentCount).toList();
}
