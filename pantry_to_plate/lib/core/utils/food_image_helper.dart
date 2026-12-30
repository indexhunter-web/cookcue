import '../models/dish.dart';
import '../models/user_profile.dart';

class FoodImageHelper {
  static const String logoAsset = 'assets/images/cookcue_logo.png';
  static const String heroProduceAsset =
      'assets/images/food/hero_fresh_produce.png';
  static const String breakfastAsset = 'assets/images/food/dish_breakfast.png';
  static const String lunchAsset = 'assets/images/food/dish_lunch.png';
  static const String dinnerAsset = 'assets/images/food/dish_dinner.png';

  static String assetForDish(Dish dish) {
    final lower = dish.name.toLowerCase();
    if (lower.contains('poha') ||
        lower.contains('upma') ||
        lower.contains('oats') ||
        lower.contains('toast') ||
        lower.contains('omelette') ||
        lower.contains('paratha') ||
        lower.contains('idli') ||
        lower.contains('dosa')) {
      return breakfastAsset;
    }
    if (lower.contains('pasta') ||
        lower.contains('salad') ||
        lower.contains('bowl') ||
        lower.contains('noodle')) {
      return dinnerAsset;
    }
    if (dish.mealTypes.contains(MealType.breakfast) &&
        !dish.mealTypes.contains(MealType.lunch)) {
      return breakfastAsset;
    }
    if (dish.mealTypes.contains(MealType.dinner) &&
        !dish.mealTypes.contains(MealType.lunch)) {
      return dinnerAsset;
    }
    return lunchAsset;
  }
}
