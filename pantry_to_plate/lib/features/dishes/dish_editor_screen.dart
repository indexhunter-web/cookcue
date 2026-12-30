import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/dish.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/dish_photo.dart';
import '../../core/widgets/ingredient_autocomplete_field.dart';

class DishEditorScreen extends ConsumerStatefulWidget {
  const DishEditorScreen({
    super.key,
    this.existing,
    this.saveDirectly = true,
  });

  final Dish? existing;
  final bool saveDirectly;

  @override
  ConsumerState<DishEditorScreen> createState() => _DishEditorScreenState();
}

class _DishEditorScreenState extends ConsumerState<DishEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cookMinutesController;
  late final TextEditingController _prepAheadController;
  late final TextEditingController _stepsController;

  late Set<MealType> _mealTypes;
  late DietType _diet;
  late SpiceLevel _spiceLevel;
  late List<DishIngredient> _ingredients;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final d = widget.existing;
    _nameController = TextEditingController(text: d?.name ?? '');
    _cookMinutesController = TextEditingController(
      text: (d?.cookMinutes ?? 20).toString(),
    );
    _prepAheadController = TextEditingController(
      text: (d?.prepAheadHours ?? 0).toString(),
    );
    _stepsController = TextEditingController(
      text: d?.steps.join('\n') ?? '',
    );
    _mealTypes = d != null && d.mealTypes.isNotEmpty
        ? d.mealTypes.toSet()
        : {MealType.lunch};
    _diet = d?.diet ?? DietType.veg;
    _spiceLevel = d?.spiceLevel ?? SpiceLevel.medium;
    _ingredients = List<DishIngredient>.from(d?.ingredients ?? const []);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cookMinutesController.dispose();
    _prepAheadController.dispose();
    _stepsController.dispose();
    super.dispose();
  }

  Future<void> _addOrEditIngredient({int? index}) async {
    final existing = index != null ? _ingredients[index] : null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final qtyCtrl = TextEditingController(
      text: existing != null ? existing.quantity.toString() : '1',
    );
    var unit = existing?.unit ?? 'pcs';
    if (!IngredientMatcher.commonUnits.contains(unit)) unit = 'pcs';
    var optional = existing?.optional ?? false;
    final formKey = GlobalKey<FormState>();
    final suggestions = ref.read(ingredientSuggestionsProvider);

    final result = await showDialog<DishIngredient>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add ingredient' : 'Edit ingredient'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IngredientAutocompleteField(
                    controller: nameCtrl,
                    suggestions: suggestions,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter ingredient'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: qtyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Qty'),
                          validator: (v) {
                            final n = double.tryParse((v ?? '').trim());
                            return (n == null || n <= 0) ? '> 0' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: unit,
                          decoration: const InputDecoration(labelText: 'Unit'),
                          items: IngredientMatcher.commonUnits
                              .map(
                                (u) => DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => unit = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Optional ingredient'),
                    value: optional,
                    onChanged: (v) =>
                        setDialogState(() => optional = v ?? false),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.of(context).pop(
                  DishIngredient(
                    name: nameCtrl.text.trim(),
                    quantity: double.parse(qtyCtrl.text.trim()),
                    unit: unit,
                    optional: optional,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      setState(() {
        if (index != null) {
          _ingredients[index] = result;
        } else {
          _ingredients.add(result);
        }
      });
    }
  }

  Future<void> _saveDish() async {
    if (!_formKey.currentState!.validate()) return;
    if (_mealTypes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one meal type.')),
      );
      return;
    }
    if (_ingredients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one ingredient.')),
      );
      return;
    }

    final steps = _stepsController.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final dish = Dish(
      id: widget.existing?.id ?? '',
      name: _nameController.text.trim(),
      mealTypes: _mealTypes.toList(),
      diet: _diet,
      spiceLevel: _spiceLevel,
      cookMinutes: int.tryParse(_cookMinutesController.text.trim()) ?? 20,
      ingredients: _ingredients,
      steps: steps,
      prepAheadHours: int.tryParse(_prepAheadController.text.trim()) ?? 0,
      lastCooked: widget.existing?.lastCooked,
      timesChosen: widget.existing?.timesChosen ?? 0,
    );

    if (!widget.saveDirectly) {
      Navigator.of(context).pop(dish);
      return;
    }

    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      await ref.read(kitchenRepositoryProvider).upsertDish(user.uid, dish);
      if (mounted) Navigator.of(context).pop(dish);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEdit = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isEdit) ...[
              Hero(
                tag: 'dish_badge_${widget.existing!.id}',
                child: DishPhoto(
                  dish: widget.existing!,
                  width: 34,
                  height: 34,
                  borderRadius: 9,
                  fallbackBackgroundColor: AppTheme.coralTint,
                  fallbackIconColor: AppTheme.coral,
                  fallbackIconSize: 16,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(isEdit ? 'Edit dish' : 'New dish'),
          ],
        ),
        actions: [
          if (isEdit && widget.saveDirectly)
            IconButton(
              tooltip: 'Delete dish',
              icon: const Icon(Icons.delete_outline, color: AppTheme.tomato),
              onPressed: () async {
                final user = ref.read(authStateProvider).value;
                if (user == null) return;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Delete dish?'),
                    content: Text(
                      'Remove "${widget.existing!.name}" from your usual dishes?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.tomato,
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) return;
                await ref
                    .read(kitchenRepositoryProvider)
                    .deleteDish(user.uid, widget.existing!.id);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Dish name',
                hintText: 'e.g. Masala Dosa, Paneer Bhurji',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a dish name' : null,
            ),
            const SizedBox(height: 18),
            Text('Meal types', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: MealType.values.map((meal) {
                final selected = _mealTypes.contains(meal);
                return FilterChip(
                  label: Text(meal.label),
                  selected: selected,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _mealTypes.add(meal);
                      } else {
                        _mealTypes.remove(meal);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Text('Diet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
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
                  onSelected: (_) => setState(() => _diet = d),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Text('Spice level', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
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
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _cookMinutesController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cook time (min)',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _prepAheadController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Prep ahead (hrs)',
                      hintText: '0 if none',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Ingredients', style: theme.textTheme.titleMedium),
                TextButton.icon(
                  onPressed: () => _addOrEditIngredient(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            if (_ingredients.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No ingredients added yet.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _ingredients.length; i++) ...[
                      if (i > 0) const Divider(),
                      ListTile(
                        title: Text(_ingredients[i].name),
                        subtitle: Text(
                          '${_ingredients[i].quantity} ${_ingredients[i].unit}${_ingredients[i].optional ? ' (optional)' : ''}',
                        ),
                        onTap: () => _addOrEditIngredient(index: i),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setState(() => _ingredients.removeAt(i)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _stepsController,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Cooking steps (one step per line)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _saveDish,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(isEdit ? 'Save dish' : 'Add dish'),
            ),
          ],
        ),
      ),
    );
  }
}
