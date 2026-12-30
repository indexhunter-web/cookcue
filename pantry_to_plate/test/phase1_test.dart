import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pantry_to_plate/core/data/in_memory_repository.dart';
import 'package:pantry_to_plate/core/models/pantry_item.dart';
import 'package:pantry_to_plate/core/models/user_profile.dart';
import 'package:pantry_to_plate/core/providers/app_providers.dart';
import 'package:pantry_to_plate/core/utils/ingredient_matcher.dart';
import 'package:pantry_to_plate/core/utils/starter_dishes.dart';
import 'package:pantry_to_plate/main.dart';

void main() {
  group('PantryItem expiry status', () {
    final now = DateTime(2026, 12, 28, 12, 0);

    test('classifies fresh (> 3 days), expiring (<= 3 days), and expired', () {
      final fresh = PantryItem(
        id: '1',
        name: 'Rice',
        quantity: 1,
        unit: 'kg',
        expiryDate: DateTime(2027, 1, 2),
        addedAt: now,
      );
      final expiringToday = PantryItem(
        id: '2',
        name: 'Milk',
        quantity: 1,
        unit: 'L',
        expiryDate: DateTime(2026, 12, 28),
        addedAt: now,
      );
      final expiringThreeDays = PantryItem(
        id: '3',
        name: 'Paneer',
        quantity: 200,
        unit: 'g',
        expiryDate: DateTime(2026, 12, 31),
        addedAt: now,
      );
      final expired = PantryItem(
        id: '4',
        name: 'Bread',
        quantity: 1,
        unit: 'pack',
        expiryDate: DateTime(2026, 12, 27),
        addedAt: now,
      );

      expect(fresh.expiryStatus(now: now), ExpiryStatus.fresh);
      expect(expiringToday.expiryStatus(now: now), ExpiryStatus.expiringSoon);
      expect(
        expiringThreeDays.expiryStatus(now: now),
        ExpiryStatus.expiringSoon,
      );
      expect(expired.expiryStatus(now: now), ExpiryStatus.expired);
    });
  });

  group('IngredientMatcher', () {
    test('matches case-insensitively and ignores extra whitespace', () {
      expect(IngredientMatcher.matches('  tomato ', 'TOMATO'), isTrue);
      expect(IngredientMatcher.matches('Green   Chilli', 'green chilli'), isTrue);
      expect(IngredientMatcher.matches('Onion', 'Garlic'), isFalse);
    });

    test('filters autocomplete suggestions prioritizing prefix matches', () {
      final suggestions = IngredientMatcher.buildSuggestions(
        pantryItems: [
          PantryItem(
            id: '1',
            name: 'Cherry Tomato',
            quantity: 1,
            unit: 'pack',
            expiryDate: DateTime(2027, 1, 1),
            addedAt: DateTime(2026, 12, 28),
          ),
        ],
      );
      final matches = IngredientMatcher.filterSuggestions('tom', suggestions);
      expect(matches, contains('Tomato'));
      expect(matches, contains('Cherry Tomato'));
      expect(matches.first, 'Tomato');
    });
  });

  group('StarterDishes', () {
    test('provides at least 3 dishes per meal for every diet', () {
      for (final diet in DietType.values) {
        final dishes = StarterDishes.forDiet(diet);
        for (final meal in MealType.values) {
          final count = dishes.where((d) => d.mealTypes.contains(meal)).length;
          expect(
            count,
            greaterThanOrEqualTo(3),
            reason: '$diet should have >= 3 starter dishes for $meal',
          );
        }
      }
    });
  });

  group('Phase 1 UI flow', () {
    testWidgets('shows Sign In, completes Onboarding, and manages Pantry & Dishes',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final authRepo = InMemoryAuthRepository();
      final kitchenRepo = InMemoryKitchenRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            kitchenRepositoryProvider.overrideWithValue(kitchenRepo),
          ],
          child: const PantryToPlateApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 0. Splash intro shows Cookcue and quote, then transitions to Get Started
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Cookcue'), findsOneWidget);
      expect(
        find.text('"reminds you what to cook before each meal"'),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();

      // 1. Get Started / Sign In screen appears
      expect(find.text('Cookcue'), findsOneWidget);
      expect(find.text('Get Started'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.ensureVisible(find.text('Continue with Google'));
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      // 2. Onboarding Step 1 -> Step 2 -> Step 3 -> Finish
      expect(find.text('Your food preferences'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Meal times & reminders'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Your usual dishes'), findsOneWidget);
      await tester.tap(find.text('Finish setup'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 3. Lands on Home tab, switch to Pantry tab with empty state
      expect(find.textContaining('Next up:'), findsOneWidget);
      await tester.tap(find.text('Pantry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Your pantry is empty'), findsOneWidget);

      // 4. Add a pantry item and verify it renders
      await tester.tap(find.text('Add first item'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Item name'),
        'Milk',
      );
      await tester.tap(find.text('Add item'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Milk'), findsOneWidget);

      // 5. Switch to Dishes tab, verify starter dishes, and test swipe-to-cook -> Cooking Mode + Hero editor
      await tester.tap(find.text('Dishes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Kanda Poha'), findsOneWidget);

      // Swipe right on Kanda Poha to open quick cook sheet (Tilting3DCard must not block)
      await tester.drag(find.text('Kanda Poha'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Start cooking'), findsOneWidget);
      await tester.tap(find.text('Start cooking'));
      await tester.pumpAndSettle();
      expect(find.text('Finish cooking & update pantry'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tap Kanda Poha to verify Hero transition to Edit dish
      await tester.tap(find.text('Kanda Poha'));
      await tester.pumpAndSettle();
      expect(find.text('Edit dish'), findsOneWidget);
    });
  });
}
