import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/dish.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/food_image_helper.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/dish_photo.dart';
import '../../core/widgets/soft_3d_card.dart';
import '../cooking/cooking_mode_screen.dart';
import 'dish_editor_screen.dart';
import 'recipe_generator_sheet.dart';

class DishesScreen extends ConsumerStatefulWidget {
  const DishesScreen({super.key});

  @override
  ConsumerState<DishesScreen> createState() => _DishesScreenState();
}

class _DishesScreenState extends ConsumerState<DishesScreen> {
  MealType? _selectedMeal;
  String _query = '';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openEditor([Dish? dish]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DishEditorScreen(existing: dish),
      ),
    );
  }

  Future<bool> _confirmAndDeleteDish(Dish dish) async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete dish?'),
        content: Text('Remove "${dish.name}" from your usual dishes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.tomato),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return false;
    final repo = ref.read(kitchenRepositoryProvider);
    await repo.deleteDish(user.uid, dish.id);
    if (!mounted) return true;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${dish.name}".'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.upsertDish(user.uid, dish),
        ),
      ),
    );
    return true;
  }

  Future<void> _openQuickCookSheet(Dish dish) async {
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.coralTint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.local_fire_department_rounded,
                        color: AppTheme.coral,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(dish.name, style: theme.textTheme.headlineSmall),
                          Text(
                            '${dish.cookMinutes} min — ${dish.ingredients.length} ingredients',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (dish.ingredients.isNotEmpty) ...[
                  Text('Ingredients', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: dish.ingredients
                            .map(
                              (ing) => Chip(
                                label: Text(
                                  '${ing.name} (${ing.quantity} ${ing.unit})',
                                ),
                                backgroundColor: AppTheme.surface,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(this.context).push(
                      MaterialPageRoute(
                        builder: (_) => CookingModeScreen(
                          dish: dish,
                          mealType: dish.mealTypes.isNotEmpty
                              ? dish.mealTypes.first
                              : MealType.lunch,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start cooking'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dishesAsync = ref.watch(dishesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        backgroundColor: AppTheme.charcoal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add dish'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Soft3DSurface(
                      borderRadius: 18,
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search recipes...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                )
                              : null,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    borderRadius: 16,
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
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: AppTheme.coral,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    borderRadius: 16,
                    onTap: () => _openEditor(),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(Icons.add_rounded, color: AppTheme.ink),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CategoryTile(
                    label: 'All',
                    icon: Icons.apps_rounded,
                    imageAsset: FoodImageHelper.heroProduceAsset,
                    color: AppTheme.coral,
                    selected: _selectedMeal == null,
                    onTap: () => setState(() => _selectedMeal = null),
                  ),
                  _CategoryTile(
                    label: 'Breakfast',
                    icon: Icons.wb_sunny_outlined,
                    imageAsset: FoodImageHelper.breakfastAsset,
                    color: const Color(0xFFE09F3E),
                    selected: _selectedMeal == MealType.breakfast,
                    onTap: () => setState(
                      () => _selectedMeal = _selectedMeal == MealType.breakfast
                          ? null
                          : MealType.breakfast,
                    ),
                  ),
                  _CategoryTile(
                    label: 'Lunch',
                    icon: Icons.lunch_dining_outlined,
                    imageAsset: FoodImageHelper.lunchAsset,
                    color: AppTheme.herb,
                    selected: _selectedMeal == MealType.lunch,
                    onTap: () => setState(
                      () => _selectedMeal = _selectedMeal == MealType.lunch
                          ? null
                          : MealType.lunch,
                    ),
                  ),
                  _CategoryTile(
                    label: 'Dinner',
                    icon: Icons.dinner_dining_outlined,
                    imageAsset: FoodImageHelper.dinnerAsset,
                    color: AppTheme.charcoal,
                    selected: _selectedMeal == MealType.dinner,
                    onTap: () => setState(
                      () => _selectedMeal = _selectedMeal == MealType.dinner
                          ? null
                          : MealType.dinner,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: dishesAsync.when(
                loading: () =>
                    AsyncStateView.loading(message: 'Loading your dishes...'),
                error: (err, _) => AsyncStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load dishes',
                  message: err.toString(),
                  isError: true,
                  actionLabel: 'Retry',
                  onAction: () => ref.invalidate(dishesProvider),
                ),
                data: (dishes) {
                  if (dishes.isEmpty) {
                    return AsyncStateView(
                      icon: Icons.restaurant_menu_rounded,
                      lottieAsset: 'assets/lottie/empty_dishes.json',
                      title: 'No dishes yet',
                      message:
                          'Add your usual breakfast, lunch, and dinner recipes so CookCue can recommend what to cook.',
                      actionLabel: 'Add first dish',
                      onAction: () => _openEditor(),
                    );
                  }

                  final filtered = dishes.where((d) {
                    final matchesMeal =
                        _selectedMeal == null || d.mealTypes.contains(_selectedMeal);
                    final matchesQuery = _query.trim().isEmpty ||
                        d.name
                            .toLowerCase()
                            .contains(_query.trim().toLowerCase());
                    return matchesMeal && matchesQuery;
                  }).toList();

                  if (filtered.isEmpty) {
                    return AsyncStateView(
                      icon: Icons.filter_list_off_rounded,
                      lottieAsset: 'assets/lottie/empty_dishes.json',
                      title: 'No matching dishes',
                      message: 'Try clearing your filter or add a new recipe.',
                      actionLabel: 'Add dish',
                      onAction: () => _openEditor(),
                    );
                  }

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 92),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _selectedMeal == null
                                        ? 'Your Dishes'
                                        : '${_selectedMeal!.label} Dishes',
                                    style: theme.textTheme.titleLarge,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.coral,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${filtered.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Cook · Delete',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...filtered.map(
                        (dish) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Dismissible(
                            key: ValueKey('dish_${dish.id}'),
                            direction: DismissDirection.horizontal,
                            confirmDismiss: (direction) async {
                              if (direction == DismissDirection.startToEnd) {
                                Future.microtask(() {
                                  if (mounted) _openQuickCookSheet(dish);
                                });
                                return false;
                              }
                              return _confirmAndDeleteDish(dish);
                            },
                            background: Container(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.only(left: 22),
                              decoration: BoxDecoration(
                                color: AppTheme.coral,
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.local_fire_department_rounded,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Cook this',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            secondaryBackground: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 22),
                              decoration: BoxDecoration(
                                color: AppTheme.tomato,
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    'Delete',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                            child: _DishCard(
                              dish: dish,
                              theme: theme,
                              onTap: () => _openEditor(dish),
                              onDelete: () => _confirmAndDeleteDish(dish),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.imageAsset,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String imageAsset;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Soft3DSurface(
            color: selected ? AppTheme.charcoal : AppTheme.surface,
            borderRadius: 20,
            padding: const EdgeInsets.all(5),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: SizedBox(
                width: 58,
                height: 58,
                child: Image.asset(
                  imageAsset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    icon,
                    size: 28,
                    color: selected ? AppTheme.coral : color,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppTheme.ink : AppTheme.mutedInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _DishCard extends StatelessWidget {
  const _DishCard({
    required this.dish,
    required this.theme,
    required this.onTap,
    required this.onDelete,
  });

  final Dish dish;
  final ThemeData theme;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final filledBars = switch (dish.spiceLevel) {
      SpiceLevel.mild => 2,
      SpiceLevel.medium => 3,
      SpiceLevel.spicy => 5,
    };

    return Tilting3DCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Hero(
                  tag: 'dish_badge_${dish.id}',
                  child: DishPhoto(
                    dish: dish,
                    width: 52,
                    height: 52,
                    borderRadius: 12,
                    fallbackBackgroundColor: AppTheme.coralTint,
                    fallbackIconColor: AppTheme.coral,
                    fallbackIconSize: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(dish.name, style: theme.textTheme.titleMedium),
                ),
                IconButton(
                  tooltip: 'Edit dish',
                  visualDensity: VisualDensity.compact,
                  onPressed: onTap,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppTheme.mutedInk,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete dish',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppTheme.tomato,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    color: AppTheme.coral,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.schedule_rounded,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${dish.cookMinutes} min',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 12),
                Text(
                  dish.mealTypes.map((m) => m.label).join(', '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  dish.spiceLevel.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(width: 8),
                for (var i = 0; i < 5; i++)
                  Container(
                    width: 6,
                    height: 14,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: i < filledBars
                          ? AppTheme.coral
                          : AppTheme.stonePill,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                const Spacer(),
                Text(
                  '${dish.ingredients.length} items',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
