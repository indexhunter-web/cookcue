import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/in_memory_repository.dart';
import '../data/kitchen_repository.dart';
import '../l10n/app_strings.dart';
import '../models/dish.dart';
import '../models/meal_history_entry.dart';
import '../models/meal_plan_day.dart';
import '../models/pantry_item.dart';
import '../models/shopping_item.dart';
import '../models/user_profile.dart';
import '../models/waste_record.dart';
import '../services/ai_service.dart';
import '../services/notification_service.dart';
import '../services/open_food_facts_service.dart';
import '../utils/ingredient_matcher.dart';

final useFirebaseProvider = Provider<bool>((ref) => false);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return InMemoryAuthRepository();
});

final kitchenRepositoryProvider = Provider<KitchenRepository>((ref) {
  return InMemoryKitchenRepository();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final openFoodFactsServiceProvider = Provider<OpenFoodFactsService>((ref) {
  return OpenFoodFactsService();
});

class BackendUrlNotifier extends Notifier<String> {
  static const _prefKey = 'cookcue_backend_url';
  static const defaultBackendUrl = String.fromEnvironment(
    'COOKCUE_BACKEND_URL',
    defaultValue: 'https://cookcue.onrender.com',
  );

  @override
  String build() {
    _load();
    return defaultBackendUrl;
  }

  static const _legacyLocalUrls = {
    'http://127.0.0.1:8787',
    'http://localhost:8787',
    'http://10.0.2.2:8787',
  };

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cookcue_openrouter_api_key');
      final saved = prefs.getString(_prefKey)?.trim();
      if (saved != null &&
          saved.isNotEmpty &&
          !_legacyLocalUrls.contains(saved)) {
        state = saved;
      } else if (saved != null && _legacyLocalUrls.contains(saved)) {
        // Migrate old local/emulator default to the deployed cloud backend.
        await prefs.setString(_prefKey, defaultBackendUrl);
      }
    } catch (_) {}
  }

  Future<void> setUrl(String url) async {
    final trimmed = url.trim().replaceFirst(RegExp(r'/+$'), '');
    state = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, trimmed);
    } catch (_) {}
  }
}

final backendUrlProvider =
    NotifierProvider<BackendUrlNotifier, String>(BackendUrlNotifier.new);

final aiServiceProvider = Provider<AiService>((ref) {
  final backendUrl = ref.watch(backendUrlProvider);
  final useFirebase = ref.watch(useFirebaseProvider);
  return AiService(
    backendUrl: backendUrl,
    authTokenProvider: useFirebase
        ? () async => FirebaseAuth.instance.currentUser?.getIdToken()
        : null,
  );
});

class AppLanguageNotifier extends Notifier<AppLanguage> {
  static const _prefKey = 'cookcue_language_code';

  @override
  AppLanguage build() {
    _load();
    return AppLanguage.en;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_prefKey);
      if (code != null) {
        state = AppLanguage.fromCode(code);
      }
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguage lang) async {
    state = lang;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, lang.code);
    } catch (_) {}
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(AppLanguageNotifier.new);

final appStringsProvider = Provider<AppStrings>((ref) {
  final profileLang = ref.watch(userProfileProvider).value?.language;
  final localLang = ref.watch(appLanguageProvider);
  final effective =
      profileLang != null ? AppLanguage.fromCode(profileLang) : localLang;
  return AppStrings(effective);
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

final userProfileProvider = StreamProvider<UserProfile?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(null);
  return ref.watch(kitchenRepositoryProvider).watchProfile(user.uid);
});

final pantryItemsProvider = StreamProvider<List<PantryItem>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchPantry(user.uid);
});

final dishesProvider = StreamProvider<List<Dish>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchDishes(user.uid);
});

final shoppingItemsProvider = StreamProvider.autoDispose<List<ShoppingItem>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchShopping(user.uid);
});

final historyProvider = StreamProvider<List<MealHistoryEntry>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchHistory(user.uid);
});

final wasteProvider = StreamProvider.autoDispose<List<WasteRecord>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchWaste(user.uid);
});

final mealPlansProvider = StreamProvider.autoDispose<List<MealPlanDay>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(kitchenRepositoryProvider).watchMealPlans(user.uid);
});

final ingredientSuggestionsProvider = Provider<List<String>>((ref) {
  final pantry = ref.watch(pantryItemsProvider).value ?? const [];
  final dishes = ref.watch(dishesProvider).value ?? const [];
  final shopping = ref.watch(shoppingItemsProvider).value ?? const [];
  return IngredientMatcher.buildSuggestions(
    pantryItems: pantry,
    dishes: dishes,
    extra: shopping.map((s) => s.name).toList(),
  );
});

/// Automatically reschedules meal, prep-ahead, and expiry notifications
/// whenever profile timings, dishes, or pantry items change.
final notificationSyncProvider = Provider<void>((ref) {
  final profile = ref.watch(userProfileProvider).value;
  final dishes = ref.watch(dishesProvider).value;
  final pantry = ref.watch(pantryItemsProvider).value;
  if (profile == null || !profile.onboardingComplete) return;
  if (dishes == null || pantry == null) return;

  ref.read(notificationServiceProvider).rescheduleAll(
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
      );
});
