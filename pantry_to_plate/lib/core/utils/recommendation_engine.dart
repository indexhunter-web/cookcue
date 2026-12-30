import 'dart:math' as math;

import '../models/dish.dart';
import '../models/meal_history_entry.dart';
import '../models/pantry_item.dart';
import '../models/user_profile.dart';
import 'ingredient_matcher.dart';

class DishRecommendation {
  const DishRecommendation({
    required this.dish,
    required this.score,
    required this.availableRequiredCount,
    required this.totalRequiredCount,
    required this.missingIngredients,
    required this.expiringMatches,
  });

  final Dish dish;
  final double score;
  final int availableRequiredCount;
  final int totalRequiredCount;
  final List<DishIngredient> missingIngredients;
  final List<String> expiringMatches;
}

class RecommendationEngine {
  /// Determines the upcoming meal based on [now] and [mealTimes].
  static MealType nextMealType(MealTimes mealTimes, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final nowMinutes = current.hour * 60 + current.minute;

    final bMinutes = _parseHhMm(mealTimes.breakfast, fallback: 8 * 60);
    final lMinutes = _parseHhMm(mealTimes.lunch, fallback: 13 * 60);
    final dMinutes = _parseHhMm(mealTimes.dinner, fallback: 20 * 60);

    // Give a 60-minute grace window around each meal before moving to the next.
    if (nowMinutes <= bMinutes + 60) return MealType.breakfast;
    if (nowMinutes <= lMinutes + 60) return MealType.lunch;
    if (nowMinutes <= dMinutes + 90) return MealType.dinner;
    return MealType.breakfast;
  }

  static int _parseHhMm(String hhMm, {required int fallback}) {
    final parts = hhMm.split(':');
    if (parts.length != 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return h * 60 + m;
  }

  static bool _isDietAllowed(DietType dishDiet, DietType userDiet) {
    return switch (userDiet) {
      DietType.veg => dishDiet == DietType.veg,
      DietType.egg => dishDiet == DietType.veg || dishDiet == DietType.egg,
      DietType.nonVeg => true,
    };
  }

  /// Scores and ranks dishes according to Section 5 of the spec, plus learned
  /// feedback from recent cook/skip/swap [history]:
  /// 1. Filter by mealType, diet, and no disliked ingredients.
  /// 2. Score = 50 * (required available / total required)
  ///          + 30 if uses an expiring item
  ///          + up to 20 for timesChosen
  ///          - 40 if cooked in the last 2 days
  ///          + learned adjustment from cooked (+), skipped (-), swapped (-).
  /// 3. Expired pantry items never count as available.
  static List<DishRecommendation> recommend({
    required MealType mealType,
    required UserProfile profile,
    required List<Dish> dishes,
    required List<PantryItem> pantryItems,
    List<MealHistoryEntry> history = const [],
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();

    // Expired items never count as available.
    final usablePantry = pantryItems
        .where(
          (p) =>
              p.quantity > 0 &&
              p.expiryStatus(now: reference) != ExpiryStatus.expired,
        )
        .toList();

    final recommendations = <DishRecommendation>[];

    for (final dish in dishes) {
      if (!dish.mealTypes.contains(mealType)) continue;
      if (!_isDietAllowed(dish.diet, profile.diet)) continue;

      final hasDisliked = dish.ingredients.any(
        (ing) => profile.dislikes.any(
          (dislike) => IngredientMatcher.matches(ing.name, dislike),
        ),
      );
      if (hasDisliked) continue;

      final requiredIngredients =
          dish.ingredients.where((ing) => !ing.optional).toList();
      final missing = <DishIngredient>[];
      final expiringUsed = <String>{};
      var availableRequired = 0;

      for (final ing in dish.ingredients) {
        final matches = usablePantry
            .where((p) => IngredientMatcher.matches(p.name, ing.name))
            .toList();
        final isAvailable = matches.isNotEmpty;

        if (!ing.optional) {
          if (isAvailable) {
            availableRequired += 1;
          } else {
            missing.add(ing);
          }
        } else if (!isAvailable) {
          missing.add(ing);
        }

        for (final match in matches) {
          if (match.expiryStatus(now: reference) == ExpiryStatus.expiringSoon) {
            expiringUsed.add(match.name);
          }
        }
      }

      final totalRequired = requiredIngredients.length;
      final availabilityRatio =
          totalRequired == 0 ? 1.0 : availableRequired / totalRequired;
      final availabilityScore = 50.0 * availabilityRatio;
      final expiringScore = expiringUsed.isNotEmpty ? 30.0 : 0.0;
      final chosenScore = math.min(20.0, dish.timesChosen * 4.0);
      final recentlyCooked = dish.lastCooked != null &&
          reference.difference(dish.lastCooked!).inHours < 48;
      final recencyPenalty = recentlyCooked ? 40.0 : 0.0;

      // Learn from recent cook / skip / swap behavior (last 14 days).
      var behaviorDelta = 0.0;
      for (final entry in history) {
        if (entry.dishId != dish.id) continue;
        final ageDays = reference.difference(entry.date).inDays;
        if (ageDays > 14) continue;
        switch (entry.action) {
          case MealAction.cooked:
            behaviorDelta += 3.0;
          case MealAction.skipped:
            behaviorDelta -= 10.0;
          case MealAction.swapped:
            behaviorDelta -= 5.0;
        }
      }
      behaviorDelta = behaviorDelta.clamp(-25.0, 15.0);

      final totalScore = availabilityScore +
          expiringScore +
          chosenScore -
          recencyPenalty +
          behaviorDelta;

      recommendations.add(
        DishRecommendation(
          dish: dish,
          score: totalScore,
          availableRequiredCount: availableRequired,
          totalRequiredCount: totalRequired,
          missingIngredients: missing,
          expiringMatches: expiringUsed.toList(),
        ),
      );
    }

    recommendations.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.dish.name.compareTo(b.dish.name);
    });

    return recommendations;
  }
}
