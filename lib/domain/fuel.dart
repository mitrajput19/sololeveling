import 'package:arise/core/local_date.dart';
import 'package:arise/domain/wellness.dart';

const maxMealKcal = 4000;
const maxMealTextLength = 500;

enum Sex { male, female }

/// What the calorie target needs besides weight (from the body checks).
class BodyProfile {
  const BodyProfile({
    required this.heightCm,
    required this.age,
    required this.sex,
  });

  factory BodyProfile.fromJson(Map<String, dynamic> j) => BodyProfile(
    heightCm: (j['heightCm'] as num).toDouble(),
    age: (j['age'] as num).toInt(),
    sex: Sex.values.byName(j['sex'] as String),
  );

  final double heightCm;
  final int age;
  final Sex sex;

  /// Adults only: the target is a calorie deficit.
  bool get valid =>
      heightCm.isFinite &&
      heightCm >= 120 &&
      heightCm <= 220 &&
      age >= 18 &&
      age <= 100;

  Map<String, dynamic> toJson() => {
    'heightCm': heightCm,
    'age': age,
    'sex': sex.name,
  };

  @override
  bool operator ==(Object other) =>
      other is BodyProfile &&
      other.heightCm == heightCm &&
      other.age == age &&
      other.sex == sex;

  @override
  int get hashCode => Object.hash(heightCm, age, sex);
}

int _round50(double v) => (v / 50).round() * 50;

/// Mifflin-St Jeor resting burn.
double restingKcal(BodyProfile p, double weightKg) =>
    10 * weightKg +
    6.25 * p.heightCm -
    5 * p.age +
    (p.sex == Sex.male ? 5 : -161);

/// The target never drops below this.
int kcalFloor(BodyProfile p, double weightKg) =>
    _round50(restingKcal(p, weightKg));

/// Usual steps plus workout, and the deficit until / after the goal date.
const usualActivityKcal = 400, _pushDeficit = 650, _steadyDeficit = 500;

/// The fixed daily calorie target, or null while height or weight is unknown.
int? kcalTarget({
  BodyProfile? profile,
  double? weightKg,
  required LocalDate today,
}) {
  if (profile == null || weightKg == null) return null;
  final deficit = today.compareTo(fatLossGoalDate) <= 0
      ? _pushDeficit
      : _steadyDeficit;
  final t = _round50(
    restingKcal(profile, weightKg) * 1.2 + usualActivityKcal - deficit,
  );
  final floor = kcalFloor(profile, weightKg);
  return t < floor ? floor : t;
}

/// One food inside a meal, as the AI read it.
class MealItem {
  const MealItem({
    required this.name,
    required this.portion,
    required this.kcal,
    required this.proteinG,
  });

  factory MealItem.fromJson(Map<String, dynamic> j) => MealItem(
    name: j['name'] as String,
    portion: (j['portion'] as String?) ?? '',
    kcal: (j['kcal'] as num?)?.toInt() ?? 0,
    proteinG: (j['proteinG'] as num?)?.toInt() ?? 0,
  );

  final String name, portion;
  final int kcal, proteinG;

  Map<String, dynamic> toJson() => {
    'name': name,
    'portion': portion,
    'kcal': kcal,
    'proteinG': proteinG,
  };

  @override
  bool operator ==(Object other) =>
      other is MealItem &&
      other.name == name &&
      other.portion == portion &&
      other.kcal == kcal &&
      other.proteinG == proteinG;

  @override
  int get hashCode => Object.hash(name, portion, kcal, proteinG);
}

/// The AI's calorie range for a meal. The middle of the range counts.
class MealEstimate {
  const MealEstimate({
    required this.items,
    required this.low,
    required this.high,
  });

  factory MealEstimate.fromJson(Map<String, dynamic> j) => MealEstimate(
    items: [
      for (final i in j['items'] as List)
        MealItem.fromJson(Map<String, dynamic>.from(i as Map)),
    ],
    low: (j['low'] as num).toInt(),
    high: (j['high'] as num).toInt(),
  );

  final List<MealItem> items;
  final int low, high;

  int get kcal => ((low + high) / 2).round();
  int get proteinG => items.fold(0, (a, i) => a + i.proteinG);

  Map<String, dynamic> toJson() => {
    'items': [for (final i in items) i.toJson()],
    'low': low,
    'high': high,
  };

  @override
  bool operator ==(Object other) =>
      other is MealEstimate &&
      other.low == low &&
      other.high == high &&
      _eq(other.items, items);

  @override
  int get hashCode => Object.hash(low, high, Object.hashAll(items));
}

bool _eq<T>(List<T> a, List<T> b) =>
    a.length == b.length &&
    Iterable.generate(a.length).every((i) => a[i] == b[i]);

/// A meal in the Player's words. Without an [estimate] it is not counted yet.
class Meal {
  const Meal({
    required this.id,
    required this.text,
    required this.at,
    this.estimate,
  });

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
    id: j['id'] as String,
    text: j['text'] as String,
    at: DateTime.parse(j['at'] as String),
    estimate: j['estimate'] is Map
        ? MealEstimate.fromJson(Map<String, dynamic>.from(j['estimate'] as Map))
        : null,
  );

  final String id, text;
  final DateTime at;
  final MealEstimate? estimate;

  bool get counted => estimate != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'at': at.toIso8601String(),
    if (estimate != null) 'estimate': estimate!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is Meal &&
      other.id == id &&
      other.text == text &&
      other.at == at &&
      other.estimate == estimate;

  @override
  int get hashCode => Object.hash(id, text, at, estimate);
}

int eatenKcal(List<Meal> meals) =>
    meals.fold(0, (a, m) => a + (m.estimate?.kcal ?? 0));

int eatenProteinG(List<Meal> meals) =>
    meals.fold(0, (a, m) => a + (m.estimate?.proteinG ?? 0));

/// A product or food that saves calories or adds protein.
class FoodSwap {
  const FoodSwap({required this.product, required this.why});

  factory FoodSwap.fromJson(Map<String, dynamic> j) => FoodSwap(
    product: j['product'] as String,
    why: (j['why'] as String?) ?? '',
  );

  final String product, why;

  Map<String, dynamic> toJson() => {'product': product, 'why': why};

  @override
  bool operator ==(Object other) =>
      other is FoodSwap && other.product == product && other.why == why;

  @override
  int get hashCode => Object.hash(product, why);
}

/// The AI's answer: an estimate for the meal, if one was sent, and advice.
class FuelReply {
  const FuelReply({
    this.estimate,
    this.advice,
    this.swaps = const [],
    this.extra,
  });
  final MealEstimate? estimate;
  final String? advice;
  final List<FoodSwap> swaps;

  /// Raw extra-quest JSON, checked by `parseExtraQuest`.
  final Object? extra;
}

String? _text(Object? v, int max) {
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty) return null;
  return t.length > max ? t.substring(0, max) : t;
}

int? _int(Object? v, int max) =>
    v is num && v.isFinite ? v.clamp(0, max).round() : null;

/// The items and range of a meal, or null when it cannot be counted.
MealEstimate? parseEstimate(Object? raw) {
  if (raw is! Map) return null;
  final items = <MealItem>[
    if (raw['items'] case final List list)
      for (final i in list.take(20))
        if (i is Map)
          if (_text(i['name'], 60) case final name?)
            MealItem(
              name: name,
              portion: _text(i['portion'], 40) ?? '',
              kcal: _int(i['kcal'], maxMealKcal) ?? 0,
              proteinG: _int(i['proteinG'], 300) ?? 0,
            ),
  ];
  final a = _int(raw['low'], maxMealKcal);
  final b = _int(raw['high'], maxMealKcal);
  return items.isEmpty || a == null || b == null
      ? null
      : MealEstimate(items: items, low: a < b ? a : b, high: a < b ? b : a);
}

List<FoodSwap> parseSwaps(Object? raw) => [
  if (raw is List)
    for (final s in raw.take(3))
      if (s is Map)
        if (_text(s['product'], 80) case final product?)
          FoodSwap(product: product, why: _text(s['why'], 160) ?? ''),
];

/// Reads untrusted AI output; null when it holds nothing usable.
FuelReply? parseFuelReply(Object? raw) {
  if (raw is! Map) return null;
  final estimate = parseEstimate(raw);
  final advice = _text(raw['advice'], 400);
  final swaps = parseSwaps(raw['swaps']);
  if (estimate == null && advice == null && swaps.isEmpty) return null;
  return FuelReply(
    estimate: estimate,
    advice: advice,
    swaps: swaps,
    extra: raw['extra'],
  );
}
