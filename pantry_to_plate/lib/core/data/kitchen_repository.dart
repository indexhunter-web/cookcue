import '../models/dish.dart';
import '../models/meal_history_entry.dart';
import '../models/meal_plan_day.dart';
import '../models/pantry_item.dart';
import '../models/shopping_item.dart';
import '../models/user_profile.dart';
import '../models/waste_record.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    this.displayName,
  });

  final String uid;
  final String email;
  final String? displayName;
}

class IngredientDeduction {
  const IngredientDeduction({
    required this.ingredientName,
    required this.quantity,
    required this.unit,
  });

  final String ingredientName;
  final double quantity;
  final String unit;
}

abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();
  AppUser? get currentUser;

  Future<AppUser> signInWithEmail(String email, String password);
  Future<AppUser> signUpWithEmail(String email, String password);
  Future<AppUser> signInWithGoogle();
  Future<void> signOut();
}

abstract class KitchenRepository {
  Stream<UserProfile?> watchProfile(String uid);
  Future<void> saveProfile(String uid, UserProfile profile);

  Stream<List<PantryItem>> watchPantry(String uid);
  Future<void> upsertPantryItem(String uid, PantryItem item);
  Future<void> deletePantryItem(String uid, String itemId);

  Stream<List<Dish>> watchDishes(String uid);
  Future<void> upsertDish(String uid, Dish dish);
  Future<void> deleteDish(String uid, String dishId);
  Future<void> addStarterDishes(String uid, List<Dish> dishes);

  Stream<List<ShoppingItem>> watchShopping(String uid);
  Future<void> upsertShoppingItem(String uid, ShoppingItem item);
  Future<void> deleteShoppingItem(String uid, String itemId);

  Stream<List<MealHistoryEntry>> watchHistory(String uid);
  Future<void> addHistoryEntry(String uid, MealHistoryEntry entry);

  Stream<List<WasteRecord>> watchWaste(String uid);
  Future<void> addWasteRecord(String uid, WasteRecord record);

  Stream<List<MealPlanDay>> watchMealPlans(String uid);
  Future<void> saveMealPlanDay(String uid, MealPlanDay day);

  /// Deducts [deductions] from matching non-expired pantry items, moves depleted
  /// items (<= 0) to shopping, logs waste ('used'), updates dish metadata, and
  /// logs meal history ('cooked'). Returns names of depleted items added to shopping.
  Future<List<String>> cookDish({
    required String uid,
    required Dish dish,
    required MealType mealType,
    required List<IngredientDeduction> deductions,
  });

  /// Moves a checked-off shopping item into the pantry with [expiryDate].
  Future<void> moveShoppingItemToPantry({
    required String uid,
    required ShoppingItem item,
    required DateTime expiryDate,
  });

  /// Removes a pantry item and records whether it was used or discarded.
  Future<void> recordPantryOutcome({
    required String uid,
    required PantryItem item,
    required WasteOutcome outcome,
  });
}
