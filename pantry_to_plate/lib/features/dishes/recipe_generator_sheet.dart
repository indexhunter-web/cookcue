import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/dish.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/dish_photo.dart';
import '../../core/widgets/soft_3d_card.dart';

class RecipeGeneratorSheet extends ConsumerStatefulWidget {
  const RecipeGeneratorSheet({super.key});

  @override
  ConsumerState<RecipeGeneratorSheet> createState() =>
      _RecipeGeneratorSheetState();
}

class _RecipeGeneratorSheetState extends ConsumerState<RecipeGeneratorSheet> {
  MealType _mealType = MealType.dinner;
  final _hintController = TextEditingController();
  Dish? _generated;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _hintController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final profile = ref.read(userProfileProvider).value;
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    if (profile == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final lang = ref.read(appStringsProvider).lang.aiLanguageName;
      final dish = await ref.read(aiServiceProvider).generateRecipe(
            profile: profile,
            pantry: pantry,
            mealType: _mealType,
            promptHint: _hintController.text,
            languageName: lang,
          );
      if (mounted) {
        setState(() {
          _generated = dish;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveDish() async {
    final dish = _generated;
    final user = ref.read(authStateProvider).value;
    if (dish == null || user == null) return;

    await ref.read(kitchenRepositoryProvider).upsertDish(user.uid, dish);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved "${dish.name}" to your dishes!')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: AppTheme.coral),
                  const SizedBox(width: 8),
                  Text('Recipe Generator', style: theme.textTheme.headlineSmall),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Creates a recipe from what is in your pantry, following your diet and dislikes.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: MealType.values.map((m) {
                  final selected = _mealType == m;
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: selected,
                    selectedColor: AppTheme.charcoal,
                    backgroundColor: AppTheme.surface,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppTheme.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _mealType = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _hintController,
                decoration: const InputDecoration(
                  labelText: 'Optional craving or constraint',
                  hintText: 'e.g. high protein, under 15 mins, one-pot',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _loading ? null : _generate,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(_loading ? 'Generating...' : 'Generate recipe'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Soft3DSurface(
                  color: AppTheme.tomatoTint,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.tomato,
                    ),
                  ),
                ),
              ],
              if (_generated != null) ...[
                const SizedBox(height: 16),
                Soft3DSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DishPhoto(
                        dish: _generated!,
                        width: double.infinity,
                        height: 150,
                        borderRadius: 14,
                      ),
                      const SizedBox(height: 12),
                      Text(_generated!.name, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        '${_generated!.cookMinutes} min — ${_generated!.ingredients.length} ingredients',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      ..._generated!.ingredients.map(
                        (ing) => Text(
                          '• ${ing.name}: ${ing.quantity} ${ing.unit}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (_generated!.steps.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ...List.generate(
                          _generated!.steps.length,
                          (i) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${i + 1}. ${_generated!.steps[i]}',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _saveDish,
                        child: const Text('Save to My Dishes'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
