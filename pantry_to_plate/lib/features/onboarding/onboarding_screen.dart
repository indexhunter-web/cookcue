import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/dish.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/utils/starter_dishes.dart';
import '../../core/widgets/ingredient_autocomplete_field.dart';
import '../dishes/dish_editor_screen.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  DietType _diet = DietType.veg;
  SpiceLevel _spiceLevel = SpiceLevel.medium;
  final List<String> _dislikes = [];
  final _dislikeController = TextEditingController();

  TimeOfDay _breakfastTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _lunchTime = const TimeOfDay(hour: 13, minute: 0);
  TimeOfDay _dinnerTime = const TimeOfDay(hour: 20, minute: 0);
  int _leadMinutes = 45;

  final Set<String> _selectedStarterIds = {};
  final List<Dish> _customDishes = [];
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _preselectStarters();
  }

  @override
  void dispose() {
    _dislikeController.dispose();
    super.dispose();
  }

  void _preselectStarters() {
    final available = StarterDishes.forDiet(_diet);
    _selectedStarterIds.clear();
    for (final meal in MealType.values) {
      final matches = available.where((d) => d.mealTypes.contains(meal)).take(3);
      for (final dish in matches) {
        _selectedStarterIds.add(dish.id);
      }
    }
  }

  List<Dish> get _chosenDishes {
    final starters = StarterDishes.forDiet(_diet)
        .where((d) => _selectedStarterIds.contains(d.id));
    return [...starters, ..._customDishes];
  }

  int _countForMeal(MealType meal) =>
      _chosenDishes.where((d) => d.mealTypes.contains(meal)).length;

  bool get _hasAtLeastThreePerMeal =>
      MealType.values.every((meal) => _countForMeal(meal) >= 3);

  String _formatTime(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickTime(MealType meal) async {
    final initial = switch (meal) {
      MealType.breakfast => _breakfastTime,
      MealType.lunch => _lunchTime,
      MealType.dinner => _dinnerTime,
    };
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null) return;
    setState(() {
      switch (meal) {
        case MealType.breakfast:
          _breakfastTime = picked;
        case MealType.lunch:
          _lunchTime = picked;
        case MealType.dinner:
          _dinnerTime = picked;
      }
    });
  }

  void _addDislike() {
    final raw = _dislikeController.text.trim();
    if (raw.isEmpty) return;
    final alreadyAdded =
        _dislikes.any((item) => IngredientMatcher.matches(item, raw));
    if (!alreadyAdded) {
      setState(() => _dislikes.add(raw));
    }
    _dislikeController.clear();
  }

  Future<void> _addCustomDish() async {
    final dish = await Navigator.of(context).push<Dish>(
      MaterialPageRoute(
        builder: (_) => const DishEditorScreen(saveDirectly: false),
      ),
    );
    if (dish != null) {
      setState(() {
        _customDishes.add(
          dish.copyWith(id: 'custom_${DateTime.now().microsecondsSinceEpoch}'),
        );
      });
    }
  }

  Future<void> _finishOnboarding() async {
    if (!_hasAtLeastThreePerMeal) {
      setState(() {
        _error = 'Pick at least 3 dishes each for breakfast, lunch, and dinner.';
      });
      return;
    }

    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final repo = ref.read(kitchenRepositoryProvider);
      final profile = UserProfile(
        diet: _diet,
        spiceLevel: _spiceLevel,
        dislikes: _dislikes,
        mealTimes: MealTimes(
          breakfast: _formatTime(_breakfastTime),
          lunch: _formatTime(_lunchTime),
          dinner: _formatTime(_dinnerTime),
        ),
        leadMinutes: _leadMinutes,
        onboardingComplete: true,
      );

      await repo.addStarterDishes(user.uid, _chosenDishes);
      await repo.saveProfile(user.uid, profile);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not save your preferences: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stepTitles = [
      'Your food preferences',
      'Meal times & reminders',
      'Your usual dishes',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(stepTitles[_step]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${_step + 1} of 3',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_step + 1) / 3,
            minHeight: 3,
            backgroundColor: AppTheme.outline,
            color: AppTheme.coral,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: switch (_step) {
                0 => _buildPreferencesStep(theme),
                1 => _buildScheduleStep(theme),
                _ => _buildDishesStep(theme),
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.tomatoTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.tomato,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.outline)),
              ),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSaving
                            ? null
                            : () => setState(() {
                                  _error = null;
                                  _step -= 1;
                                }),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _isSaving
                          ? null
                          : () {
                              if (_step < 2) {
                                setState(() {
                                  _error = null;
                                  _step += 1;
                                });
                              } else {
                                _finishOnboarding();
                              }
                            },
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_step < 2 ? 'Continue' : 'Finish setup'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreferencesStep(ThemeData theme) {
    final suggestions = ref.watch(ingredientSuggestionsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Diet', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: DietType.values.map((d) {
            final selected = _diet == d;
            return ChoiceChip(
              label: Text(d.label),
              selected: selected,
              selectedColor: AppTheme.charcoal,
              backgroundColor: AppTheme.surface,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.ink,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) {
                setState(() {
                  _diet = d;
                  _preselectStarters();
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        Text('Spice level', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: SpiceLevel.values.map((s) {
            final selected = _spiceLevel == s;
            return ChoiceChip(
              label: Text(s.label),
              selected: selected,
              selectedColor: AppTheme.coral,
              backgroundColor: AppTheme.surface,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.ink,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => setState(() => _spiceLevel = s),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        Text('Disliked ingredients', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Dishes containing these will be left out of meal suggestions.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: IngredientAutocompleteField(
                controller: _dislikeController,
                suggestions: suggestions,
                labelText: 'Add ingredient to avoid',
                hintText: 'e.g. Brinjal, Mushroom',
                onSelected: (_) => _addDislike(),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: _addDislike,
                child: const Text('Add'),
              ),
            ),
          ],
        ),
        if (_dislikes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _dislikes
                .map(
                  (item) => InputChip(
                    label: Text(item),
                    onDeleted: () => setState(() => _dislikes.remove(item)),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildScheduleStep(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('When do you usually eat?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              ListTile(
                title: const Text('Breakfast'),
                trailing: Text(
                  _breakfastTime.format(context),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppTheme.herb,
                  ),
                ),
                onTap: () => _pickTime(MealType.breakfast),
              ),
              const Divider(),
              ListTile(
                title: const Text('Lunch'),
                trailing: Text(
                  _lunchTime.format(context),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppTheme.herb,
                  ),
                ),
                onTap: () => _pickTime(MealType.lunch),
              ),
              const Divider(),
              ListTile(
                title: const Text('Dinner'),
                trailing: Text(
                  _dinnerTime.format(context),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppTheme.herb,
                  ),
                ),
                onTap: () => _pickTime(MealType.dinner),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Remind me $_leadMinutes minutes before each meal',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Default is 45 minutes so you have time to prep.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Slider(
          value: _leadMinutes.toDouble(),
          min: 15,
          max: 120,
          divisions: 7,
          label: '$_leadMinutes min',
          activeColor: AppTheme.herb,
          onChanged: (value) => setState(() => _leadMinutes = value.round()),
        ),
      ],
    );
  }

  Widget _buildDishesStep(ThemeData theme) {
    final starters = StarterDishes.forDiet(_diet);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose at least 3 usual dishes per meal',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: MealType.values.map((meal) {
            final count = _countForMeal(meal);
            final met = count >= 3;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: met ? AppTheme.herbTint : AppTheme.coralTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${meal.label}: $count / 3',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: met ? AppTheme.herb : AppTheme.coral,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _addCustomDish,
          icon: const Icon(Icons.add),
          label: const Text('Add a custom dish'),
        ),
        const SizedBox(height: 16),
        if (_customDishes.isNotEmpty) ...[
          Text('Your custom dishes', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ..._customDishes.map(
            (dish) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  title: Text(dish.name),
                  subtitle: Text(
                    dish.mealTypes.map((m) => m.label).join(', '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        setState(() => _customDishes.remove(dish)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text('Starter suggestions', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        ...starters.map((dish) {
          final selected = _selectedStarterIds.contains(dish.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: CheckboxListTile(
                value: selected,
                activeColor: AppTheme.herb,
                title: Text(dish.name),
                subtitle: Text(
                  '${dish.mealTypes.map((m) => m.label).join(', ')} — ${dish.cookMinutes} min',
                ),
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      _selectedStarterIds.add(dish.id);
                    } else {
                      _selectedStarterIds.remove(dish.id);
                    }
                  });
                },
              ),
            ),
          );
        }),
      ],
    );
  }
}
