import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/dish.dart';
import '../../core/models/meal_plan_day.dart';
import '../../core/models/pantry_item.dart';
import '../../core/models/shopping_item.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/utils/recommendation_engine.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/soft_3d_card.dart';

class WeeklyPlannerScreen extends ConsumerStatefulWidget {
  const WeeklyPlannerScreen({super.key});

  @override
  ConsumerState<WeeklyPlannerScreen> createState() =>
      _WeeklyPlannerScreenState();
}

class _WeeklyPlannerScreenState extends ConsumerState<WeeklyPlannerScreen> {
  bool _busy = false;

  String _dayKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  List<DateTime> _nextSevenDays() {
    final today = DateTime.now();
    final base = DateTime(today.year, today.month, today.day);
    return List.generate(7, (i) => base.add(Duration(days: i)));
  }

  Future<void> _autoFillWeek() async {
    final user = ref.read(authStateProvider).value;
    final profile = ref.read(userProfileProvider).value;
    final dishes = ref.read(dishesProvider).value ?? const [];
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    final history = ref.read(historyProvider).value ?? const [];
    if (user == null || profile == null || dishes.isEmpty) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(kitchenRepositoryProvider);
      final bRecs = RecommendationEngine.recommend(
        mealType: MealType.breakfast,
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        history: history,
      );
      final lRecs = RecommendationEngine.recommend(
        mealType: MealType.lunch,
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        history: history,
      );
      final dRecs = RecommendationEngine.recommend(
        mealType: MealType.dinner,
        profile: profile,
        dishes: dishes,
        pantryItems: pantry,
        history: history,
      );

      final days = _nextSevenDays();
      for (var i = 0; i < days.length; i++) {
        final plan = MealPlanDay(
          dayKey: _dayKey(days[i]),
          breakfastDishId:
              bRecs.isEmpty ? null : bRecs[i % bRecs.length].dish.id,
          lunchDishId: lRecs.isEmpty ? null : lRecs[i % lRecs.length].dish.id,
          dinnerDishId: dRecs.isEmpty ? null : dRecs[i % dRecs.length].dish.id,
          updatedAt: DateTime.now(),
        );
        await repo.saveMealPlanDay(user.uid, plan);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Planned 7 days from your top dishes!')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buildShoppingList(List<MealPlanDay> plans) async {
    final user = ref.read(authStateProvider).value;
    final dishes = ref.read(dishesProvider).value ?? const [];
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    final existingShop = ref.read(shoppingItemsProvider).value ?? const [];
    if (user == null) return;

    final dishById = {for (final d in dishes) d.id: d};
    final dayKeys = _nextSevenDays().map(_dayKey).toSet();
    final activePlans = plans.where((p) => dayKeys.contains(p.dayKey));

    final needed = <String, ({String name, double qty, String unit})>{};

    void accumulateDish(String? dishId) {
      if (dishId == null) return;
      final dish = dishById[dishId];
      if (dish == null) return;
      for (final ing in dish.ingredients) {
        if (ing.optional) continue;
        final key = IngredientMatcher.normalize(ing.name);
        final prev = needed[key];
        needed[key] = (
          name: prev?.name ?? ing.name,
          qty: (prev?.qty ?? 0) + ing.quantity,
          unit: prev?.unit ?? ing.unit,
        );
      }
    }

    for (final day in activePlans) {
      accumulateDish(day.breakfastDishId);
      accumulateDish(day.lunchDishId);
      accumulateDish(day.dinnerDishId);
    }

    if (needed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan at least one meal first.')),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      final repo = ref.read(kitchenRepositoryProvider);
      var addedCount = 0;

      for (final entry in needed.entries) {
        final inPantry = pantry
            .where(
              (p) =>
                  p.expiryStatus() != ExpiryStatus.expired &&
                  IngredientMatcher.matches(p.name, entry.value.name),
            )
            .fold<double>(0, (sum, p) => sum + p.quantity);

        final missingQty = entry.value.qty - inPantry;
        if (missingQty <= 0) continue;

        final existing = existingShop
            .where((s) => IngredientMatcher.matches(s.name, entry.value.name))
            .firstOrNull;

        await repo.upsertShoppingItem(
          user.uid,
          ShoppingItem(
            id: existing?.id ?? '',
            name: entry.value.name,
            quantity: missingQty,
            unit: entry.value.unit,
            done: false,
          ),
        );
        addedCount += 1;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              addedCount == 0
                  ? 'You already have everything in your pantry!'
                  : 'Added $addedCount item(s) to your shopping list.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDishForSlot(
    MealPlanDay current,
    MealType meal,
    List<Dish> dishes,
  ) async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final candidates =
        dishes.where((d) => d.mealTypes.contains(meal)).toList();
    final pool = candidates.isNotEmpty ? candidates : dishes;

    final chosen = await showModalBottomSheet<Dish>(
      context: context,
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Pick ${meal.label.toLowerCase()} dish',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            ...pool.map(
              (d) => ListTile(
                title: Text(d.name),
                subtitle: Text('${d.cookMinutes} min'),
                onTap: () => Navigator.of(context).pop(d),
              ),
            ),
          ],
        ),
      ),
    );
    if (chosen == null) return;

    final updated = switch (meal) {
      MealType.breakfast => current.copyWith(
          breakfastDishId: chosen.id,
          updatedAt: DateTime.now(),
        ),
      MealType.lunch => current.copyWith(
          lunchDishId: chosen.id,
          updatedAt: DateTime.now(),
        ),
      MealType.dinner => current.copyWith(
          dinnerDishId: chosen.id,
          updatedAt: DateTime.now(),
        ),
    };
    await ref.read(kitchenRepositoryProvider).saveMealPlanDay(user.uid, updated);
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(mealPlansProvider);
    final dishes = ref.watch(dishesProvider).value ?? const [];
    final dishById = {for (final d in dishes) d.id: d};
    final theme = Theme.of(context);
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(strings.t('weekly_planner'))),
      body: plansAsync.when(
        loading: () => AsyncStateView.loading(message: 'Loading weekly plan...'),
        error: (err, _) => AsyncStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load meal plan',
          message: err.toString(),
          isError: true,
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(mealPlansProvider),
        ),
        data: (plans) {
          final planMap = {for (final p in plans) p.dayKey: p};
          final days = _nextSevenDays();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _autoFillWeek,
                      icon: const Icon(Icons.auto_fix_high_rounded),
                      label: const Text('Auto-fill week'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _buildShoppingList(plans),
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: const Text('Build list'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ...days.map((date) {
                final key = _dayKey(date);
                final dayPlan = planMap[key] ??
                    MealPlanDay(dayKey: key, updatedAt: DateTime.now());
                final bDish = dishById[dayPlan.breakfastDishId];
                final lDish = dishById[dayPlan.lunchDishId];
                final dDish = dishById[dayPlan.dinnerDishId];

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Soft3DSurface(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('EEEE, MMM d').format(date),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _SlotRow(
                          mealLabel: 'Breakfast',
                          dishName: bDish?.name ?? 'Tap to choose',
                          onTap: () => _pickDishForSlot(
                            dayPlan,
                            MealType.breakfast,
                            dishes,
                          ),
                        ),
                        const Divider(),
                        _SlotRow(
                          mealLabel: 'Lunch',
                          dishName: lDish?.name ?? 'Tap to choose',
                          onTap: () =>
                              _pickDishForSlot(dayPlan, MealType.lunch, dishes),
                        ),
                        const Divider(),
                        _SlotRow(
                          mealLabel: 'Dinner',
                          dishName: dDish?.name ?? 'Tap to choose',
                          onTap: () => _pickDishForSlot(
                            dayPlan,
                            MealType.dinner,
                            dishes,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({
    required this.mealLabel,
    required this.dishName,
    required this.onTap,
  });

  final String mealLabel;
  final String dishName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 82,
              child: Text(
                mealLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Text(
                dishName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: dishName == 'Tap to choose'
                      ? AppTheme.mutedInk
                      : AppTheme.ink,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.mutedInk,
            ),
          ],
        ),
      ),
    );
  }
}
