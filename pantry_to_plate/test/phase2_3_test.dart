import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pantry_to_plate/core/data/in_memory_repository.dart';
import 'package:pantry_to_plate/core/data/kitchen_repository.dart';
import 'package:pantry_to_plate/core/models/dish.dart';
import 'package:pantry_to_plate/core/models/pantry_item.dart';
import 'package:pantry_to_plate/core/models/user_profile.dart';
import 'package:pantry_to_plate/core/providers/app_providers.dart';
import 'package:pantry_to_plate/core/services/notification_service.dart';
import 'package:pantry_to_plate/core/services/open_food_facts_service.dart';
import 'package:pantry_to_plate/core/utils/recommendation_engine.dart';
import 'package:pantry_to_plate/main.dart';

void main() {
  group('RecommendationEngine', () {
    final now = DateTime(2026, 12, 28, 12, 0);
    const profile = UserProfile(
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      dislikes: ['Mushroom'],
      mealTimes: MealTimes(breakfast: '08:00', lunch: '13:00', dinner: '20:00'),
      leadMinutes: 45,
      onboardingComplete: true,
    );

    test('filters by diet, dislikes, and ignores expired pantry items', () {
      final dishes = [
        const Dish(
          id: 'veg_ok',
          name: 'Tomato Rice',
          mealTypes: [MealType.lunch],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.medium,
          cookMinutes: 20,
          ingredients: [
            DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
            DishIngredient(name: 'Tomato', quantity: 2, unit: 'pcs'),
          ],
          steps: ['Cook'],
        ),
        const Dish(
          id: 'disliked',
          name: 'Mushroom Rice',
          mealTypes: [MealType.lunch],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.medium,
          cookMinutes: 20,
          ingredients: [
            DishIngredient(name: 'mushroom', quantity: 100, unit: 'g'),
          ],
          steps: ['Cook'],
        ),
        const Dish(
          id: 'egg_excluded',
          name: 'Egg Fried Rice',
          mealTypes: [MealType.lunch],
          diet: DietType.egg,
          spiceLevel: SpiceLevel.medium,
          cookMinutes: 20,
          ingredients: [
            DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
          ],
          steps: ['Cook'],
        ),
      ];

      final pantry = [
        PantryItem(
          id: 'p1',
          name: 'Rice',
          quantity: 2,
          unit: 'cup',
          expiryDate: DateTime(2027, 1, 10),
          addedAt: now,
        ),
        PantryItem(
          id: 'p2',
          name: 'Tomato',
          quantity: 2,
          unit: 'pcs',
          // Expired yesterday -> must NOT count as available
          expiryDate: DateTime(2026, 12, 27),
          addedAt: now,
        ),
      ];

      final recs = RecommendationEngine.recommend(
        mealType: MealType.lunch,
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        now: now,
      );

      expect(recs.map((r) => r.dish.id), ['veg_ok']);
      expect(recs.first.availableRequiredCount, 1);
      expect(recs.first.totalRequiredCount, 2);
      expect(recs.first.missingIngredients.map((i) => i.name), ['Tomato']);
      expect(recs.first.score, closeTo(25.0, 0.01));
    });

    test('scores expiring bonus (+30), frequency (+20), and recency penalty (-40)',
        () {
      final dishes = [
        Dish(
          id: 'expiring_dish',
          name: 'Fresh Paneer',
          mealTypes: const [MealType.dinner],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.medium,
          cookMinutes: 20,
          ingredients: const [
            DishIngredient(name: 'Paneer', quantity: 200, unit: 'g'),
          ],
          steps: const ['Cook'],
          timesChosen: 5,
          lastCooked: null,
        ),
        Dish(
          id: 'recent_dish',
          name: 'Recent Dal',
          mealTypes: const [MealType.dinner],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.medium,
          cookMinutes: 20,
          ingredients: const [
            DishIngredient(name: 'Dal', quantity: 1, unit: 'cup'),
          ],
          steps: const ['Cook'],
          timesChosen: 0,
          lastCooked: now.subtract(const Duration(hours: 12)),
        ),
      ];

      final pantry = [
        PantryItem(
          id: 'p1',
          name: 'Paneer',
          quantity: 200,
          unit: 'g',
          expiryDate: DateTime(2026, 12, 30), // expiring in 2 days -> +30
          addedAt: now,
        ),
        PantryItem(
          id: 'p2',
          name: 'Dal',
          quantity: 1,
          unit: 'cup',
          expiryDate: DateTime(2027, 2, 1),
          addedAt: now,
        ),
      ];

      final recs = RecommendationEngine.recommend(
        mealType: MealType.dinner,
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        now: now,
      );

      expect(recs.first.dish.id, 'expiring_dish');
      // 50 (100% avail) + 30 (expiring) + 20 (5 choices) = 100
      expect(recs.first.score, closeTo(100.0, 0.01));
      // 50 (100% avail) - 40 (cooked < 48h) = 10
      expect(recs.last.score, closeTo(10.0, 0.01));
    });
  });

  group('NotificationService & OpenFoodFacts', () {
    test('schedules meal, prep-ahead, and expiry notifications', () {
      final now = DateTime(2026, 12, 28, 6, 0);
      const profile = UserProfile(
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        dislikes: [],
        mealTimes: MealTimes(breakfast: '08:00', lunch: '13:00', dinner: '20:00'),
        leadMinutes: 45,
        onboardingComplete: true,
      );
      final dishes = [
        const Dish(
          id: 'idli',
          name: 'Idli Batter',
          mealTypes: [MealType.breakfast],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.mild,
          cookMinutes: 20,
          prepAheadHours: 8,
          ingredients: [DishIngredient(name: 'Rice', quantity: 2, unit: 'cup')],
          steps: ['Soak and grind'],
        ),
      ];
      final pantry = [
        PantryItem(
          id: 'p1',
          name: 'Curd',
          quantity: 1,
          unit: 'cup',
          expiryDate: DateTime(2026, 12, 29),
          addedAt: now,
        ),
      ];

      final cues = NotificationService.buildSchedule(
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        now: now,
      );

      expect(cues.any((c) => c.title.contains('Breakfast in 45 min')), isTrue);
      expect(cues.any((c) => c.title.contains('Prep ahead for Idli Batter')), isTrue);
      expect(cues.any((c) => c.title.contains('expiring soon')), isTrue);
    });

    test('parses Open Food Facts quantity strings cleanly', () {
      expect(OpenFoodFactsService.parseQuantity('500 g'), (500.0, 'g'));
      expect(OpenFoodFactsService.parseQuantity('1.5 L'), (1.5, 'L'));
      expect(OpenFoodFactsService.parseQuantity('250ml'), (250.0, 'ml'));
      expect(OpenFoodFactsService.parseQuantity(null), (1.0, 'pcs'));
    });
  });

  group('Phase 2 & 3 End-to-End Flow', () {
    testWidgets(
        'cooks suggested dish, deducts pantry to shopping, ticks shopping back to pantry, and shows waste report',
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
          mealTimes: MealTimes(
            breakfast: '08:00',
            lunch: '13:00',
            dinner: '20:00',
          ),
          leadMinutes: 45,
          onboardingComplete: true,
        ),
      );

      await kitchenRepo.upsertPantryItem(
        user.uid,
        PantryItem(
          id: 'p_rice',
          name: 'Rice',
          quantity: 1,
          unit: 'cup',
          expiryDate: DateTime.now().add(const Duration(days: 2)),
          addedAt: DateTime.now(),
        ),
      );

      await kitchenRepo.upsertDish(
        user.uid,
        const Dish(
          id: 'd_khichdi',
          name: 'Simple Rice Bowl',
          mealTypes: [MealType.breakfast, MealType.lunch, MealType.dinner],
          diet: DietType.veg,
          spiceLevel: SpiceLevel.mild,
          cookMinutes: 15,
          ingredients: [
            DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
          ],
          steps: ['Boil rice for 15 minutes.'],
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

      // 1. Home shows top recommendation & expiring Rice
      expect(find.text('Simple Rice Bowl'), findsOneWidget);
      expect(find.text('Uses expiring: Rice'), findsOneWidget);
      expect(find.text('Cook this'), findsOneWidget);

      // 2. Tap Cook this -> Cooking Mode -> Finish cooking & confirm deduction
      await tester.tap(find.text('Cook this'));
      await tester.pumpAndSettle();
      expect(find.text('Cooking timer'), findsOneWidget);

      await tester.tap(find.text('Finish cooking & update pantry'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm pantry quantities used'), findsOneWidget);

      await tester.tap(find.text('Confirm & update pantry'));
      await tester.pumpAndSettle();

      // Verify shopping list in repo has Rice
      final repoShopping = await kitchenRepo.watchShopping(user.uid).first;
      expect(repoShopping.map((e) => e.name), ['Rice']);

      // 3. Rice reached zero and moved to Shopping list
      await tester.tap(find.text('Shopping'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Shopping list'), findsOneWidget);
      expect(find.text('Rice'), findsOneWidget);

      // 4. Tick Rice on Shopping list -> offer to add to pantry -> confirm
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(find.text('Add Rice to pantry?'), findsOneWidget);
      await tester.tap(find.text('Add to pantry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 5. Check Profile -> Monthly Waste Report shows 100% used before spoilage
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('100% used before spoilage'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly waste report'), findsOneWidget);
      expect(find.text('100% used before spoilage'), findsOneWidget);
    });
  });
}
