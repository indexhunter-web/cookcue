import 'dart:async';

import '../models/dish.dart';
import '../models/meal_history_entry.dart';
import '../models/meal_plan_day.dart';
import '../models/pantry_item.dart';
import '../models/shopping_item.dart';
import '../models/user_profile.dart';
import '../models/waste_record.dart';
import '../utils/ingredient_matcher.dart';
import 'kitchen_repository.dart';

/// Local in-memory implementation used for widget tests and offline demo mode
/// when Firebase project config (google-services.json) is not yet attached.
class InMemoryAuthRepository implements AuthRepository {
  InMemoryAuthRepository({AppUser? initialUser}) : _current = initialUser;

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _current;
  final Map<String, String> _passwords = {};

  @override
  AppUser? get currentUser => _current;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  void _emit(AppUser? user) {
    _current = user;
    _controller.add(user);
  }

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) {
      throw AuthFailure('Enter a valid email address.');
    }
    if (password.length < 6) {
      throw AuthFailure('Password must be at least 6 characters.');
    }
    final existing = _passwords[normalized];
    if (existing != null && existing != password) {
      throw AuthFailure('Incorrect password for $normalized.');
    }
    _passwords.putIfAbsent(normalized, () => password);
    final user = AppUser(
      uid: 'local_${normalized.hashCode.abs()}',
      email: normalized,
      displayName: normalized.split('@').first,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signUpWithEmail(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) {
      throw AuthFailure('Enter a valid email address.');
    }
    if (password.length < 6) {
      throw AuthFailure('Password must be at least 6 characters.');
    }
    if (_passwords.containsKey(normalized)) {
      throw AuthFailure('An account already exists for $normalized.');
    }
    _passwords[normalized] = password;
    final user = AppUser(
      uid: 'local_${normalized.hashCode.abs()}',
      email: normalized,
      displayName: normalized.split('@').first,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    const user = AppUser(
      uid: 'local_google_demo',
      email: 'cook@cookcue.local',
      displayName: 'Home Cook',
    );
    _emit(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    _emit(null);
  }

  void dispose() {
    _controller.close();
  }
}

class InMemoryKitchenRepository implements KitchenRepository {
  final Map<String, UserProfile?> _profiles = {};
  final Map<String, List<PantryItem>> _pantries = {};
  final Map<String, List<Dish>> _dishes = {};
  final Map<String, List<ShoppingItem>> _shopping = {};
  final Map<String, List<MealHistoryEntry>> _history = {};
  final Map<String, List<WasteRecord>> _waste = {};
  final Map<String, List<MealPlanDay>> _mealPlans = {};

  final _profileControllers = <String, StreamController<UserProfile?>>{};
  final _pantryControllers = <String, StreamController<List<PantryItem>>>{};
  final _dishControllers = <String, StreamController<List<Dish>>>{};
  final _shoppingControllers = <String, StreamController<List<ShoppingItem>>>{};
  final _historyControllers =
      <String, StreamController<List<MealHistoryEntry>>>{};
  final _wasteControllers = <String, StreamController<List<WasteRecord>>>{};
  final _mealPlanControllers =
      <String, StreamController<List<MealPlanDay>>>{};

  StreamController<UserProfile?> _profileCtrl(String uid) =>
      _profileControllers.putIfAbsent(
        uid,
        () => StreamController<UserProfile?>.broadcast(),
      );

  StreamController<List<PantryItem>> _pantryCtrl(String uid) =>
      _pantryControllers.putIfAbsent(
        uid,
        () => StreamController<List<PantryItem>>.broadcast(),
      );

  StreamController<List<Dish>> _dishCtrl(String uid) =>
      _dishControllers.putIfAbsent(
        uid,
        () => StreamController<List<Dish>>.broadcast(),
      );

  StreamController<List<ShoppingItem>> _shoppingCtrl(String uid) =>
      _shoppingControllers.putIfAbsent(
        uid,
        () => StreamController<List<ShoppingItem>>.broadcast(),
      );

  StreamController<List<MealHistoryEntry>> _historyCtrl(String uid) =>
      _historyControllers.putIfAbsent(
        uid,
        () => StreamController<List<MealHistoryEntry>>.broadcast(),
      );

  StreamController<List<WasteRecord>> _wasteCtrl(String uid) =>
      _wasteControllers.putIfAbsent(
        uid,
        () => StreamController<List<WasteRecord>>.broadcast(),
      );

  StreamController<List<MealPlanDay>> _mealPlanCtrl(String uid) =>
      _mealPlanControllers.putIfAbsent(
        uid,
        () => StreamController<List<MealPlanDay>>.broadcast(),
      );

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield _profiles[uid];
    yield* _profileCtrl(uid).stream;
  }

  @override
  Future<void> saveProfile(String uid, UserProfile profile) async {
    _profiles[uid] = profile;
    _profileCtrl(uid).add(profile);
  }

  @override
  Stream<List<PantryItem>> watchPantry(String uid) async* {
    yield List.unmodifiable(_pantries[uid] ?? const []);
    yield* _pantryCtrl(uid).stream;
  }

  @override
  Future<void> upsertPantryItem(String uid, PantryItem item) async {
    final list = List<PantryItem>.from(_pantries[uid] ?? const []);
    final id = item.id.isEmpty
        ? 'pantry_${DateTime.now().microsecondsSinceEpoch}'
        : item.id;
    final saved = item.copyWith(id: id);
    final idx = list.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    list.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    _pantries[uid] = list;
    _pantryCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<void> deletePantryItem(String uid, String itemId) async {
    final list = List<PantryItem>.from(_pantries[uid] ?? const []);
    list.removeWhere((e) => e.id == itemId);
    _pantries[uid] = list;
    _pantryCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Stream<List<Dish>> watchDishes(String uid) async* {
    yield List.unmodifiable(_dishes[uid] ?? const []);
    yield* _dishCtrl(uid).stream;
  }

  @override
  Future<void> upsertDish(String uid, Dish dish) async {
    final list = List<Dish>.from(_dishes[uid] ?? const []);
    final id = dish.id.isEmpty
        ? 'dish_${DateTime.now().microsecondsSinceEpoch}'
        : dish.id;
    final saved = dish.copyWith(id: id);
    final idx = list.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _dishes[uid] = list;
    _dishCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<void> deleteDish(String uid, String dishId) async {
    final list = List<Dish>.from(_dishes[uid] ?? const []);
    list.removeWhere((e) => e.id == dishId);
    _dishes[uid] = list;
    _dishCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<void> addStarterDishes(String uid, List<Dish> dishes) async {
    final list = List<Dish>.from(_dishes[uid] ?? const []);
    for (final dish in dishes) {
      final id = dish.id.isEmpty
          ? 'dish_${DateTime.now().microsecondsSinceEpoch}_${list.length}'
          : dish.id;
      if (!list.any((e) => e.id == id)) {
        list.add(dish.copyWith(id: id));
      }
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _dishes[uid] = list;
    _dishCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Stream<List<ShoppingItem>> watchShopping(String uid) async* {
    yield List.unmodifiable(_shopping[uid] ?? const []);
    yield* _shoppingCtrl(uid).stream;
  }

  @override
  Future<void> upsertShoppingItem(String uid, ShoppingItem item) async {
    final list = List<ShoppingItem>.from(_shopping[uid] ?? const []);
    final id = item.id.isEmpty
        ? 'shop_${DateTime.now().microsecondsSinceEpoch}'
        : item.id;
    final saved = item.copyWith(id: id);
    final idx = list.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    _shopping[uid] = list;
    _shoppingCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<void> deleteShoppingItem(String uid, String itemId) async {
    final list = List<ShoppingItem>.from(_shopping[uid] ?? const []);
    list.removeWhere((e) => e.id == itemId);
    _shopping[uid] = list;
    _shoppingCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Stream<List<MealHistoryEntry>> watchHistory(String uid) async* {
    yield List.unmodifiable(_history[uid] ?? const []);
    yield* _historyCtrl(uid).stream;
  }

  @override
  Future<void> addHistoryEntry(String uid, MealHistoryEntry entry) async {
    final list = List<MealHistoryEntry>.from(_history[uid] ?? const []);
    final id = entry.id.isEmpty
        ? 'hist_${DateTime.now().microsecondsSinceEpoch}'
        : entry.id;
    list.insert(
      0,
      MealHistoryEntry(
        id: id,
        dishId: entry.dishId,
        mealType: entry.mealType,
        date: entry.date,
        action: entry.action,
      ),
    );
    _history[uid] = list;
    _historyCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Stream<List<WasteRecord>> watchWaste(String uid) async* {
    yield List.unmodifiable(_waste[uid] ?? const []);
    yield* _wasteCtrl(uid).stream;
  }

  @override
  Stream<List<MealPlanDay>> watchMealPlans(String uid) async* {
    yield List.unmodifiable(_mealPlans[uid] ?? const []);
    yield* _mealPlanCtrl(uid).stream;
  }

  @override
  Future<void> saveMealPlanDay(String uid, MealPlanDay day) async {
    final list = List<MealPlanDay>.from(_mealPlans[uid] ?? const []);
    final idx = list.indexWhere((d) => d.dayKey == day.dayKey);
    if (idx >= 0) {
      list[idx] = day;
    } else {
      list.add(day);
    }
    list.sort((a, b) => a.dayKey.compareTo(b.dayKey));
    _mealPlans[uid] = list;
    _mealPlanCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<void> addWasteRecord(String uid, WasteRecord record) async {
    final list = List<WasteRecord>.from(_waste[uid] ?? const []);
    final id = record.id.isEmpty
        ? 'waste_${DateTime.now().microsecondsSinceEpoch}'
        : record.id;
    list.insert(
      0,
      WasteRecord(
        id: id,
        itemName: record.itemName,
        quantity: record.quantity,
        date: record.date,
        outcome: record.outcome,
      ),
    );
    _waste[uid] = list;
    _wasteCtrl(uid).add(List.unmodifiable(list));
  }

  @override
  Future<List<String>> cookDish({
    required String uid,
    required Dish dish,
    required MealType mealType,
    required List<IngredientDeduction> deductions,
  }) async {
    final now = DateTime.now();
    final pantry = List<PantryItem>.from(_pantries[uid] ?? const []);
    final shopping = List<ShoppingItem>.from(_shopping[uid] ?? const []);
    final depletedNames = <String>[];

    for (final deduction in deductions) {
      if (deduction.quantity <= 0) continue;

      final matchIdx = pantry.indexWhere(
        (p) =>
            p.expiryStatus(now: now) != ExpiryStatus.expired &&
            IngredientMatcher.matches(p.name, deduction.ingredientName),
      );

      if (matchIdx >= 0) {
        final item = pantry[matchIdx];
        final usedAmount = deduction.quantity.clamp(0.0, item.quantity);
        final remaining = item.quantity - deduction.quantity;

        await addWasteRecord(
          uid,
          WasteRecord(
            id: '',
            itemName: item.name,
            quantity: usedAmount,
            date: now,
            outcome: WasteOutcome.used,
          ),
        );

        if (remaining <= 0.001) {
          pantry.removeAt(matchIdx);
          depletedNames.add(item.name);

          final shopIdx = shopping.indexWhere(
            (s) => IngredientMatcher.matches(s.name, item.name),
          );
          if (shopIdx < 0) {
            shopping.add(
              ShoppingItem(
                id: 'shop_${now.microsecondsSinceEpoch}_${shopping.length}',
                name: item.name,
                quantity: 1,
                unit: item.unit,
                done: false,
              ),
            );
          } else {
            shopping[shopIdx] = shopping[shopIdx].copyWith(done: false);
          }
        } else {
          pantry[matchIdx] = item.copyWith(quantity: remaining);
        }
      }
    }

    pantry.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    _pantries[uid] = pantry;
    _pantryCtrl(uid).add(List.unmodifiable(pantry));

    _shopping[uid] = shopping;
    _shoppingCtrl(uid).add(List.unmodifiable(shopping));

    await upsertDish(
      uid,
      dish.copyWith(
        lastCooked: now,
        timesChosen: dish.timesChosen + 1,
      ),
    );

    await addHistoryEntry(
      uid,
      MealHistoryEntry(
        id: '',
        dishId: dish.id,
        mealType: mealType,
        date: now,
        action: MealAction.cooked,
      ),
    );

    return depletedNames;
  }

  @override
  Future<void> moveShoppingItemToPantry({
    required String uid,
    required ShoppingItem item,
    required DateTime expiryDate,
  }) async {
    await upsertPantryItem(
      uid,
      PantryItem(
        id: '',
        name: item.name,
        quantity: item.quantity,
        unit: item.unit,
        expiryDate: expiryDate,
        addedAt: DateTime.now(),
      ),
    );
    await deleteShoppingItem(uid, item.id);
  }

  @override
  Future<void> recordPantryOutcome({
    required String uid,
    required PantryItem item,
    required WasteOutcome outcome,
  }) async {
    await addWasteRecord(
      uid,
      WasteRecord(
        id: '',
        itemName: item.name,
        quantity: item.quantity,
        date: DateTime.now(),
        outcome: outcome,
      ),
    );
    await deletePantryItem(uid, item.id);
  }
}

class AuthFailure implements Exception {
  AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}
