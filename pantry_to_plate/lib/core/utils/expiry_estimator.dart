import '../utils/ingredient_matcher.dart';

class ExpiryEstimate {
  const ExpiryEstimate({
    required this.days,
    required this.reason,
    this.fromAi = false,
  });

  final int days;
  final String reason;
  final bool fromAi;
}

/// Deterministic shelf-life estimator for groceries without a printed date.
class ExpiryEstimator {
  static const Map<String, (int, String)> _shelfLifeDays = {
    'coriander': (3, 'Fresh herbs stay crisp ~3 days refrigerated'),
    'spinach': (3, 'Leafy greens last ~3 days in the fridge'),
    'lettuce': (4, 'Leafy greens last ~4 days refrigerated'),
    'milk': (4, 'Fresh milk lasts ~4 days chilled'),
    'curd': (5, 'Fresh yogurt/curd keeps ~5 days refrigerated'),
    'yogurt': (5, 'Yogurt keeps ~5 days refrigerated'),
    'paneer': (5, 'Fresh paneer lasts ~5 days chilled'),
    'bread': (5, 'Bakery bread keeps ~5 days at room temp'),
    'chicken': (2, 'Raw poultry keeps ~2 days refrigerated'),
    'fish': (2, 'Fresh seafood keeps ~2 days chilled'),
    'meat': (3, 'Fresh meat keeps ~3 days refrigerated'),
    'banana': (4, 'Bananas ripen in ~4 days on the counter'),
    'tomato': (6, 'Tomatoes stay fresh ~6 days'),
    'capsicum': (7, 'Bell peppers last ~7 days in the crisper'),
    'carrot': (14, 'Carrots keep ~2 weeks refrigerated'),
    'onion': (21, 'Onions store ~3 weeks in a cool dry spot'),
    'potato': (21, 'Potatoes store ~3 weeks in a cool dark spot'),
    'garlic': (30, 'Whole garlic bulbs last ~1 month'),
    'ginger': (14, 'Fresh ginger lasts ~2 weeks'),
    'lemon': (14, 'Lemons keep ~2 weeks refrigerated'),
    'eggs': (18, 'Eggs keep ~2–3 weeks refrigerated'),
    'butter': (30, 'Butter keeps ~1 month refrigerated'),
    'cheese': (21, 'Block/sliced cheese keeps ~3 weeks chilled'),
    'rice': (180, 'Dry rice stores ~6 months sealed'),
    'dal': (180, 'Dry lentils/dal store ~6 months sealed'),
    'flour': (120, 'Whole grain flour keeps ~4 months'),
    'atta': (120, 'Whole wheat atta keeps ~4 months'),
    'oats': (180, 'Dry oats keep ~6 months'),
    'pasta': (365, 'Dry pasta keeps ~1 year'),
    'oil': (270, 'Cooking oil keeps ~9 months'),
    'ghee': (180, 'Ghee keeps ~6 months'),
    'salt': (730, 'Salt keeps indefinitely'),
    'sugar': (730, 'Sugar keeps indefinitely'),
  };

  static ExpiryEstimate estimateOffline(String itemName) {
    final norm = IngredientMatcher.normalize(itemName);
    for (final entry in _shelfLifeDays.entries) {
      if (norm.contains(entry.key)) {
        return ExpiryEstimate(days: entry.value.$1, reason: entry.value.$2);
      }
    }
    return const ExpiryEstimate(
      days: 7,
      reason: 'Default 7-day estimate for fresh pantry items',
    );
  }
}
