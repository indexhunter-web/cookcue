import 'user_profile.dart';

enum MealAction {
  cooked('cooked'),
  skipped('skipped'),
  swapped('swapped');

  const MealAction(this.value);
  final String value;

  static MealAction fromValue(String? value) {
    return MealAction.values.firstWhere(
      (a) => a.value == value,
      orElse: () => MealAction.cooked,
    );
  }
}

class MealHistoryEntry {
  const MealHistoryEntry({
    required this.id,
    required this.dishId,
    required this.mealType,
    required this.date,
    required this.action,
  });

  final String id;
  final String dishId;
  final MealType mealType;
  final DateTime date;
  final MealAction action;

  Map<String, dynamic> toMap() => {
        'dishId': dishId,
        'mealType': mealType.value,
        'date': date.toIso8601String(),
        'action': action.value,
      };

  factory MealHistoryEntry.fromMap(String id, Map<String, dynamic> map) {
    return MealHistoryEntry(
      id: id,
      dishId: (map['dishId'] as String?) ?? '',
      mealType: MealType.fromValue(map['mealType'] as String?),
      date: _parseDate(map['date']) ?? DateTime.now(),
      action: MealAction.fromValue(map['action'] as String?),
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
