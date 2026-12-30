import '../models/dish.dart';
import '../models/pantry_item.dart';

/// Case-insensitive ingredient normalization, matching, and autocomplete.
class IngredientMatcher {
  static const List<String> commonIngredients = [
    'Atta (Whole Wheat Flour)',
    'Baking Powder',
    'Banana',
    'Basmati Rice',
    'Besan (Gram Flour)',
    'Bread',
    'Butter',
    'Capsicum',
    'Carrot',
    'Cheese',
    'Chicken Breast',
    'Chilli Powder',
    'Coriander Leaves',
    'Cumin Seeds',
    'Curd (Yogurt)',
    'Eggs',
    'Garlic',
    'Ghee',
    'Ginger',
    'Green Chilli',
    'Lemon',
    'Milk',
    'Moong Dal',
    'Mustard Seeds',
    'Oats',
    'Olive Oil',
    'Onion',
    'Paneer',
    'Pasta',
    'Peas',
    'Poha (Flattened Rice)',
    'Potato',
    'Rava (Semolina)',
    'Rice',
    'Salt',
    'Spinach',
    'Sugar',
    'Toor Dal',
    'Tomato',
    'Turmeric Powder',
    'Vegetable Oil',
  ];

  static const List<String> commonUnits = [
    'pcs',
    'g',
    'kg',
    'ml',
    'L',
    'cup',
    'tbsp',
    'tsp',
    'bunch',
    'pack',
  ];

  static String normalize(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static bool matches(String a, String b) => normalize(a) == normalize(b);

  static bool containsIgnoreCase(String haystack, String needle) {
    final q = normalize(needle);
    if (q.isEmpty) return true;
    return normalize(haystack).contains(q);
  }

  /// Builds a deduplicated, sorted list of ingredient suggestions from
  /// pantry items, dishes, and common kitchen staples.
  static List<String> buildSuggestions({
    List<PantryItem> pantryItems = const [],
    List<Dish> dishes = const [],
    List<String> extra = const [],
  }) {
    final seen = <String, String>{};

    void addCandidate(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final key = normalize(trimmed);
      seen.putIfAbsent(key, () => trimmed);
    }

    for (final item in pantryItems) {
      addCandidate(item.name);
    }
    for (final dish in dishes) {
      for (final ing in dish.ingredients) {
        addCandidate(ing.name);
      }
    }
    for (final item in extra) {
      addCandidate(item);
    }
    for (final staple in commonIngredients) {
      addCandidate(staple);
    }

    final result = seen.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  static List<String> filterSuggestions(
    String query,
    List<String> candidates, {
    int limit = 8,
  }) {
    final q = normalize(query);
    if (q.isEmpty) return const [];

    final startsWith = <String>[];
    final contains = <String>[];
    for (final candidate in candidates) {
      final norm = normalize(candidate);
      if (norm.startsWith(q)) {
        startsWith.add(candidate);
      } else if (norm.contains(q)) {
        contains.add(candidate);
      }
    }
    return [...startsWith, ...contains].take(limit).toList();
  }
}
