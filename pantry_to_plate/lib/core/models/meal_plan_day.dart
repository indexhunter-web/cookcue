class MealPlanDay {
  const MealPlanDay({
    required this.dayKey,
    this.breakfastDishId,
    this.lunchDishId,
    this.dinnerDishId,
    required this.updatedAt,
  });

  final String dayKey; // YYYY-MM-DD
  final String? breakfastDishId;
  final String? lunchDishId;
  final String? dinnerDishId;
  final DateTime updatedAt;

  Map<String, dynamic> toMap() => {
        'dayKey': dayKey,
        'breakfastDishId': breakfastDishId,
        'lunchDishId': lunchDishId,
        'dinnerDishId': dinnerDishId,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory MealPlanDay.fromMap(String id, Map<String, dynamic> map) {
    return MealPlanDay(
      dayKey: (map['dayKey'] as String?) ?? id,
      breakfastDishId: map['breakfastDishId'] as String?,
      lunchDishId: map['lunchDishId'] as String?,
      dinnerDishId: map['dinnerDishId'] as String?,
      updatedAt: _parseDate(map['updatedAt']) ?? DateTime.now(),
    );
  }

  MealPlanDay copyWith({
    String? breakfastDishId,
    bool clearBreakfast = false,
    String? lunchDishId,
    bool clearLunch = false,
    String? dinnerDishId,
    bool clearDinner = false,
    DateTime? updatedAt,
  }) {
    return MealPlanDay(
      dayKey: dayKey,
      breakfastDishId:
          clearBreakfast ? null : (breakfastDishId ?? this.breakfastDishId),
      lunchDishId: clearLunch ? null : (lunchDishId ?? this.lunchDishId),
      dinnerDishId: clearDinner ? null : (dinnerDishId ?? this.dinnerDishId),
      updatedAt: updatedAt ?? this.updatedAt,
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
