import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pantry_to_plate/core/data/in_memory_repository.dart';
import 'package:pantry_to_plate/core/data/kitchen_repository.dart';
import 'package:pantry_to_plate/core/l10n/app_strings.dart';
import 'package:pantry_to_plate/core/models/dish.dart';
import 'package:pantry_to_plate/core/models/meal_history_entry.dart';
import 'package:pantry_to_plate/core/models/pantry_item.dart';
import 'package:pantry_to_plate/core/models/user_profile.dart';
import 'package:pantry_to_plate/core/providers/app_providers.dart';
import 'package:pantry_to_plate/core/services/ai_service.dart';
import 'package:pantry_to_plate/core/utils/expiry_estimator.dart';
import 'package:pantry_to_plate/core/utils/recommendation_engine.dart';
import 'package:pantry_to_plate/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  group('ExpiryEstimator', () {
    test('suggests shelf life for common groceries and default fallback', () {
      expect(ExpiryEstimator.estimateOffline('Fresh Coriander').days, 3);
      expect(ExpiryEstimator.estimateOffline('Milk').days, 4);
      expect(ExpiryEstimator.estimateOffline('Basmati Rice').days, 180);
      expect(ExpiryEstimator.estimateOffline('Exotic Fruit').days, 7);
    });
  });

  group('Smarter RecommendationEngine', () {
    test('learns from cooked, skipped, and swapped history', () {
      final now = DateTime(2026, 12, 28, 12, 0);
      const profile = UserProfile(
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        dislikes: [],
        mealTimes: MealTimes(),
        onboardingComplete: true,
      );
      const dishA = Dish(
        id: 'a',
        name: 'Dish A',
        mealTypes: [MealType.lunch],
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        cookMinutes: 15,
        ingredients: [DishIngredient(name: 'Rice', quantity: 1, unit: 'cup')],
        steps: ['Cook'],
      );
      const dishB = Dish(
        id: 'b',
        name: 'Dish B',
        mealTypes: [MealType.lunch],
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        cookMinutes: 15,
        ingredients: [DishIngredient(name: 'Rice', quantity: 1, unit: 'cup')],
        steps: ['Cook'],
      );

      final recs = RecommendationEngine.recommend(
        mealType: MealType.lunch,
        profile: profile,
        dishes: const [dishA, dishB],
        pantryItems: [
          PantryItem(
            id: 'p1',
            name: 'Rice',
            quantity: 2,
            unit: 'cup',
            expiryDate: DateTime(2027, 1, 10),
            addedAt: now,
          ),
        ],
        history: [
          MealHistoryEntry(
            id: 'h1',
            dishId: 'a',
            mealType: MealType.lunch,
            date: now.subtract(const Duration(days: 3)),
            action: MealAction.cooked,
          ),
          MealHistoryEntry(
            id: 'h2',
            dishId: 'b',
            mealType: MealType.lunch,
            date: now.subtract(const Duration(days: 1)),
            action: MealAction.skipped,
          ),
          MealHistoryEntry(
            id: 'h3',
            dishId: 'b',
            mealType: MealType.lunch,
            date: now.subtract(const Duration(days: 2)),
            action: MealAction.swapped,
          ),
        ],
        now: now,
      );

      expect(recs.first.dish.id, 'a');
      expect(recs.first.score, greaterThan(recs.last.score));
    });
  });

  group('Localization (Tamil & other languages)', () {
    test('provides translations across English, Tamil, Hindi, Telugu, Malayalam', () {
      expect(AppStrings(AppLanguage.en).t('home'), 'Home');
      expect(AppStrings(AppLanguage.ta).t('home'), 'முகப்பு');
      expect(AppStrings(AppLanguage.hi).t('home'), 'होम');
      expect(AppStrings(AppLanguage.te).t('home'), 'హోమ్');
      expect(AppStrings(AppLanguage.ml).t('home'), 'ഹോം');
    });
  });

  group('AiService', () {
    test('calls backend proxy without client API key and parses photo/recipe JSON', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/ai/chat');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = body['messages'] as List;
        final isImage = messages.first['content'] is List;
        final content = isImage
            ? '```json\n[{"name":"Tomato","quantity":4,"unit":"pcs","estimatedDaysToExpiry":6}]\n```'
            : '{"name":"Quick Tomato Rice","cookMinutes":15,"prepAheadHours":0,"ingredients":[{"name":"Rice","quantity":1,"unit":"cup","optional":false}],"steps":["Cook rice with tomato."]}';
        return http.Response(
          jsonEncode({'content': content}),
          200,
        );
      });

      final service = AiService(
        client: client,
        backendUrl: 'http://127.0.0.1:8787',
      );
      final items = await service.extractItemsFromPhoto(
        imageBytes: Uint8List.fromList([1, 2, 3]),
      );
      expect(items.length, 1);
      expect(items.first.name, 'Tomato');
      expect(items.first.estimatedDaysToExpiry, 6);

      const profile = UserProfile(
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        dislikes: [],
        mealTimes: MealTimes(),
        onboardingComplete: true,
      );
      final dish = await service.generateRecipe(
        profile: profile,
        pantry: const [],
        mealType: MealType.lunch,
      );
      expect(dish.name, 'Quick Tomato Rice');
      expect(dish.cookMinutes, 15);
    });
  });

  group('Phase 4 UI: Weekly Planner, Expiry Estimator & Tamil Language', () {
    testWidgets(
        'plans a week, builds shopping list, and switches UI to Tamil',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const user = AppUser(uid: 'u1', email: 'cook@cookcue.local');
      final authRepo = InMemoryAuthRepository(initialUser: user);
      final kitchenRepo = InMemoryKitchenRepository();

      await kitchenRepo.saveProfile(
        user.uid,
        const UserProfile(
          diet: DietType.veg,
          spiceLevel: SpiceLevel.medium,
          dislikes: [],
          mealTimes: MealTimes(),
          onboardingComplete: true,
        ),
      );
      await kitchenRepo.upsertDish(
        user.uid,
        const Dish(
          id: 'd1',
          name: 'Dal Rice',
          mealTypes: [MealType.breakfast, MealType.lunch, MealType.dinner],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.mild,
          cookMinutes: 20,
          ingredients: [
            DishIngredient(name: 'Toor Dal', quantity: 1, unit: 'cup'),
          ],
          steps: ['Boil dal'],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            kitchenRepositoryProvider.overrideWithValue(kitchenRepo),
          ],
          child: const PantryToPlateApp(skipIntro: true),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open Weekly Planner from Home quick tool bar -> Auto-fill -> Build list
      await tester.tap(find.text('Meal planner'));
      await tester.pumpAndSettle();
      expect(find.text('Auto-fill week'), findsOneWidget);

      await tester.tap(find.text('Auto-fill week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build list'));
      await tester.pumpAndSettle();

      // Navigate back to Home -> Shopping tab shows Toor Dal needed for the week
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      expect(find.text('Toor Dal'), findsOneWidget);

      // 2. Switch language to Tamil in Profile
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('தமிழ் (Tamil)'));
      await tester.pumpAndSettle();

      // Bottom nav immediately reflects Tamil labels
      expect(find.text('முகப்பு'), findsOneWidget);
      expect(find.text('சமையலறை'), findsOneWidget);
    });
  });
}
