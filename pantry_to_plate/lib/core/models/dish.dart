import 'user_profile.dart';

class DishIngredient {
  const DishIngredient({
    required this.name,
    required this.quantity,
    required this.unit,
    this.optional = false,
  });

  final String name;
  final double quantity;
  final String unit;
  final bool optional;

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'quantity': quantity,
        'unit': unit.trim(),
        'optional': optional,
      };

  factory DishIngredient.fromMap(Map<String, dynamic> map) {
    return DishIngredient(
      name: (map['name'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1,
      unit: (map['unit'] as String?) ?? 'pcs',
      optional: (map['optional'] as bool?) ?? false,
    );
  }

  DishIngredient copyWith({
    String? name,
    double? quantity,
    String? unit,
    bool? optional,
  }) {
    return DishIngredient(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      optional: optional ?? this.optional,
    );
  }
}

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.mealTypes,
    required this.diet,
    required this.spiceLevel,
    required this.cookMinutes,
    required this.ingredients,
    required this.steps,
    this.prepAheadHours = 0,
    this.lastCooked,
    this.timesChosen = 0,
  });

  final String id;
  final String name;
  final List<MealType> mealTypes;
  final DietType diet;
  final SpiceLevel spiceLevel;
  final int cookMinutes;
  final List<DishIngredient> ingredients;
  final List<String> steps;
  final int prepAheadHours;
  final DateTime? lastCooked;
  final int timesChosen;

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'mealTypes': mealTypes.map((m) => m.value).toList(),
        'diet': diet.value,
        'spiceLevel': spiceLevel.value,
        'cookMinutes': cookMinutes,
        'ingredients': ingredients.map((i) => i.toMap()).toList(),
        'steps': steps,
        'prepAheadHours': prepAheadHours,
        'lastCooked': lastCooked?.toIso8601String(),
        'timesChosen': timesChosen,
      };

  factory Dish.fromMap(String id, Map<String, dynamic> map) {
    final rawMeals = List<String>.from((map['mealTypes'] as List?) ?? const []);
    final rawIngredients = (map['ingredients'] as List?) ?? const [];
    return Dish(
      id: id,
      name: (map['name'] as String?) ?? '',
      mealTypes: rawMeals.map(MealType.fromValue).toList(),
      diet: DietType.fromValue(map['diet'] as String?),
      spiceLevel: SpiceLevel.fromValue(map['spiceLevel'] as String?),
      cookMinutes: (map['cookMinutes'] as num?)?.toInt() ?? 20,
      ingredients: rawIngredients
          .whereType<Map>()
          .map((m) => DishIngredient.fromMap(Map<String, dynamic>.from(m)))
          .toList(),
      steps: List<String>.from((map['steps'] as List?) ?? const []),
      prepAheadHours: (map['prepAheadHours'] as num?)?.toInt() ?? 0,
      lastCooked: _parseDate(map['lastCooked']),
      timesChosen: (map['timesChosen'] as num?)?.toInt() ?? 0,
    );
  }

  Dish copyWith({
    String? id,
    String? name,
    List<MealType>? mealTypes,
    DietType? diet,
    SpiceLevel? spiceLevel,
    int? cookMinutes,
    List<DishIngredient>? ingredients,
    List<String>? steps,
    int? prepAheadHours,
    DateTime? lastCooked,
    int? timesChosen,
  }) {
    return Dish(
      id: id ?? this.id,
      name: name ?? this.name,
      mealTypes: mealTypes ?? this.mealTypes,
      diet: diet ?? this.diet,
      spiceLevel: spiceLevel ?? this.spiceLevel,
      cookMinutes: cookMinutes ?? this.cookMinutes,
      ingredients: ingredients ?? this.ingredients,
      steps: steps ?? this.steps,
      prepAheadHours: prepAheadHours ?? this.prepAheadHours,
      lastCooked: lastCooked ?? this.lastCooked,
      timesChosen: timesChosen ?? this.timesChosen,
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    try {
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }
}
