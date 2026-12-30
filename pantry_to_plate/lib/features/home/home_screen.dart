import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/meal_history_entry.dart';
import '../../core/models/pantry_item.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/waste_record.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/recommendation_engine.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/dish_photo.dart';
import '../../core/widgets/soft_3d_card.dart';
import '../assistant/kitchen_assistant_screen.dart';
import '../assistant/substitutes_leftovers_screen.dart';
import '../cooking/cooking_mode_screen.dart';
import '../dishes/recipe_generator_sheet.dart';
import '../pantry/pantry_item_sheet.dart';
import '../pantry/photo_to_pantry_screen.dart';
import '../planner/weekly_planner_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  MealType? _selectedMealOverride;
  final Set<String> _hiddenDishIds = {};

  void _openCookingMode(DishRecommendation rec, MealType mealType) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CookingModeScreen(
          dish: rec.dish,
          mealType: mealType,
        ),
      ),
    );
  }

  Future<void> _skipDish(String dishId, MealType mealType) async {
    final user = ref.read(authStateProvider).value;
    setState(() => _hiddenDishIds.add(dishId));
    if (user == null) return;
    await ref.read(kitchenRepositoryProvider).addHistoryEntry(
          user.uid,
          MealHistoryEntry(
            id: '',
            dishId: dishId,
            mealType: mealType,
            date: DateTime.now(),
            action: MealAction.skipped,
          ),
        );
  }

  Future<void> _swapDish(
    String dishId,
    MealType mealType,
    int totalCandidates,
  ) async {
    final user = ref.read(authStateProvider).value;
    setState(() {
      if (_hiddenDishIds.length + 1 >= totalCandidates) {
        _hiddenDishIds.clear();
      }
      _hiddenDishIds.add(dishId);
    });
    if (user == null) return;
    await ref.read(kitchenRepositoryProvider).addHistoryEntry(
          user.uid,
          MealHistoryEntry(
            id: '',
            dishId: dishId,
            mealType: mealType,
            date: DateTime.now(),
            action: MealAction.swapped,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);
    final dishesAsync = ref.watch(dishesProvider);
    final pantryAsync = ref.watch(pantryItemsProvider);
    final history = ref.watch(historyProvider).value ?? const [];
    final strings = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

    // Trigger notification rescheduling whenever profile/dishes/pantry update.
    ref.watch(notificationSyncProvider);

    return Scaffold(
      body: SafeArea(
        child: profileAsync.when(
          loading: () => AsyncStateView.loading(message: 'Planning your meal...'),
          error: (err, _) => AsyncStateView(
            icon: Icons.error_outline_rounded,
            title: 'Could not load profile',
            message: err.toString(),
            isError: true,
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(userProfileProvider),
          ),
          data: (profile) {
            if (profile == null) {
              return AsyncStateView.loading(message: 'Loading preferences...');
            }
            if (dishesAsync.isLoading || pantryAsync.isLoading) {
              return AsyncStateView.loading(
                message: 'Checking pantry & recipes...',
              );
            }
            if (dishesAsync.hasError) {
              return AsyncStateView(
                icon: Icons.error_outline_rounded,
                title: 'Could not load dishes',
                message: dishesAsync.error.toString(),
                isError: true,
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(dishesProvider),
              );
            }
            if (pantryAsync.hasError) {
              return AsyncStateView(
                icon: Icons.error_outline_rounded,
                title: 'Could not load pantry',
                message: pantryAsync.error.toString(),
                isError: true,
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(pantryItemsProvider),
              );
            }

            final dishes = dishesAsync.value ?? const [];
            final pantry = pantryAsync.value ?? const [];
            final activeMeal = _selectedMealOverride ??
                RecommendationEngine.nextMealType(profile.mealTimes);

            final allRecommendations = RecommendationEngine.recommend(
              mealType: activeMeal,
              profile: profile,
              dishes: dishes,
              pantryItems: pantry,
              history: history,
            );

            final visiblePool = allRecommendations
                .where((r) => !_hiddenDishIds.contains(r.dish.id))
                .toList();
            final topThree = (visiblePool.isNotEmpty
                    ? visiblePool
                    : allRecommendations)
                .take(3)
                .toList();

            final expiringItems = pantry
                .where(
                  (p) => p.expiryStatus() == ExpiryStatus.expiringSoon,
                )
                .toList();
            final expiredItems = pantry
                .where((p) => p.expiryStatus() == ExpiryStatus.expired)
                .toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${strings.t('next_up')}: ${activeMeal.label}',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat.EEEE().add_MMMd().format(DateTime.now()),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Soft3DSurface(
                      borderRadius: 16,
                      onTap: () => ref
                          .read(notificationServiceProvider)
                          .showTestNotification(),
                      child: const SizedBox(
                        width: 46,
                        height: 46,
                        child: Icon(
                          Icons.notifications_active_outlined,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _QuickToolPill(
                        icon: Icons.chat_bubble_outline_rounded,
                        label: strings.t('kitchen_assistant'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const KitchenAssistantScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickToolPill(
                        icon: Icons.calendar_month_outlined,
                        label: strings.t('weekly_planner'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const WeeklyPlannerScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickToolPill(
                        icon: Icons.photo_camera_outlined,
                        label: strings.t('photo_to_pantry'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PhotoToPantryScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickToolPill(
                        icon: Icons.auto_awesome_rounded,
                        label: strings.t('recipe_generator'),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: AppTheme.canvas,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(26),
                            ),
                          ),
                          builder: (_) => const RecipeGeneratorSheet(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickToolPill(
                        icon: Icons.swap_horiz_rounded,
                        label: strings.t('substitutes_leftovers'),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                const SubstitutesLeftoversScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: MealType.values.map((meal) {
                      final selected = meal == activeMeal;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(meal.label),
                          selected: selected,
                          selectedColor: AppTheme.charcoal,
                          backgroundColor: AppTheme.surface,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : AppTheme.ink,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _selectedMealOverride = meal;
                              _hiddenDishIds.clear();
                            });
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
                if (topThree.isEmpty)
                  Soft3DSurface(
                    padding: const EdgeInsets.all(20),
                    child: AsyncStateView(
                      icon: Icons.restaurant_menu_rounded,
                      lottieAsset: 'assets/lottie/empty_dishes.json',
                      title: 'No matching ${activeMeal.label.toLowerCase()} dishes',
                      message:
                          'Add ${activeMeal.label.toLowerCase()} recipes or check your diet/dislike settings.',
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Text(
                        strings.t('top_picks'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(width: 8),
                      if (_hiddenDishIds.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              setState(() => _hiddenDishIds.clear()),
                          child: const Text('Reset skipped'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < topThree.length; i++) ...[
                    _RecommendationCard(
                      recommendation: topThree[i],
                      isTopPick: i == 0,
                      cookLabel: strings.t('cook_this'),
                      swapLabel: strings.t('swap'),
                      skipLabel: strings.t('skip'),
                      onCook: () => _openCookingMode(topThree[i], activeMeal),
                      onSwap: allRecommendations.length > 1
                          ? () => _swapDish(
                                topThree[i].dish.id,
                                activeMeal,
                                allRecommendations.length,
                              )
                          : null,
                      onSkip: () => _skipDish(topThree[i].dish.id, activeMeal),
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
                const SizedBox(height: 8),
                Text(strings.t('expiring_soon'), style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                if (expiringItems.isEmpty && expiredItems.isEmpty)
                  Soft3DSurface(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.herbTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.verified_outlined,
                            color: AppTheme.herb,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            pantry.isEmpty
                                ? 'Add groceries in Pantry to watch expiry dates here.'
                                : 'Nothing expiring in the next 3 days.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  ...expiringItems.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ExpiringItemTile(
                        item: item,
                        isExpired: false,
                        onEdit: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: AppTheme.canvas,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                          builder: (_) => PantryItemSheet(existing: item),
                        ),
                      ),
                    ),
                  ),
                  ...expiredItems.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ExpiringItemTile(
                        item: item,
                        isExpired: true,
                        onUsed: () async {
                          final user = ref.read(authStateProvider).value;
                          if (user == null) return;
                          await ref
                              .read(kitchenRepositoryProvider)
                              .recordPantryOutcome(
                                uid: user.uid,
                                item: item,
                                outcome: WasteOutcome.used,
                              );
                        },
                        onDiscarded: () async {
                          final user = ref.read(authStateProvider).value;
                          if (user == null) return;
                          await ref
                              .read(kitchenRepositoryProvider)
                              .recordPantryOutcome(
                                uid: user.uid,
                                item: item,
                                outcome: WasteOutcome.discarded,
                              );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QuickToolPill extends StatelessWidget {
  const _QuickToolPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Soft3DSurface(
      borderRadius: 16,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: AppTheme.coral),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.isTopPick,
    required this.cookLabel,
    required this.swapLabel,
    required this.skipLabel,
    required this.onCook,
    required this.onSkip,
    this.onSwap,
  });

  final DishRecommendation recommendation;
  final bool isTopPick;
  final String cookLabel;
  final String swapLabel;
  final String skipLabel;
  final VoidCallback onCook;
  final VoidCallback onSkip;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dish = recommendation.dish;
    final missing = recommendation.missingIngredients;

    return Tilting3DCard(
      onTap: onCook,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Hero(
                  tag: 'cook_hero_${dish.id}',
                  child: DishPhoto(
                    dish: dish,
                    width: 56,
                    height: 56,
                    borderRadius: 14,
                    fallbackBackgroundColor:
                        isTopPick ? AppTheme.coral : AppTheme.coralTint,
                    fallbackIconColor:
                        isTopPick ? Colors.white : AppTheme.coral,
                    fallbackIconSize: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dish.name, style: theme.textTheme.titleMedium),
                      Text(
                        '${dish.cookMinutes} min — ${recommendation.availableRequiredCount}/${recommendation.totalRequiredCount} required in pantry',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.stonePill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${recommendation.score.round()} pts',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (recommendation.expiringMatches.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.coralTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      size: 15,
                      color: AppTheme.coral,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Uses expiring: ${recommendation.expiringMatches.join(', ')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Missing: ${missing.map((m) => m.optional ? '${m.name} (opt)' : m.name).join(', ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.mutedInk,
                ),
              ),
            ],
            if (dish.prepAheadHours > 0) ...[
              const SizedBox(height: 6),
              Text(
                'Prep ahead: ${dish.prepAheadHours}h before meal',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.herb,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: onCook,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    child: Text(cookLabel),
                  ),
                ),
                if (onSwap != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: onSwap,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: Text(swapLabel),
                  ),
                ],
                const SizedBox(width: 6),
                TextButton(
                  onPressed: onSkip,
                  child: Text(skipLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiringItemTile extends StatelessWidget {
  const _ExpiringItemTile({
    required this.item,
    required this.isExpired,
    this.onEdit,
    this.onUsed,
    this.onDiscarded,
  });

  final PantryItem item;
  final bool isExpired;
  final VoidCallback? onEdit;
  final VoidCallback? onUsed;
  final VoidCallback? onDiscarded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = item.daysUntilExpiry();
    final fg = isExpired ? AppTheme.tomato : AppTheme.coral;
    final bg = isExpired ? AppTheme.tomatoTint : AppTheme.coralTint;

    final label = switch (days) {
      < 0 => 'Expired ${days.abs()}d ago',
      0 => 'Expires today',
      1 => 'Expires tomorrow',
      _ => 'Expires in ${days}d',
    };

    return Soft3DSurface(
      onTap: onEdit,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isExpired ? Icons.warning_amber_rounded : Icons.schedule_rounded,
              color: fg,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: theme.textTheme.titleMedium),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: fg),
                ),
              ],
            ),
          ),
          if (isExpired) ...[
            TextButton(
              onPressed: onUsed,
              child: const Text('Used'),
            ),
            TextButton(
              onPressed: onDiscarded,
              style: TextButton.styleFrom(foregroundColor: AppTheme.tomato),
              child: const Text('Discarded'),
            ),
          ],
        ],
      ),
    );
  }
}
