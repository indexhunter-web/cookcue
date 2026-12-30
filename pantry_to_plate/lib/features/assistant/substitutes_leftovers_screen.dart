import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/dish.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/soft_3d_card.dart';

class SubstitutesLeftoversScreen extends ConsumerStatefulWidget {
  const SubstitutesLeftoversScreen({super.key});

  @override
  ConsumerState<SubstitutesLeftoversScreen> createState() =>
      _SubstitutesLeftoversScreenState();
}

class _SubstitutesLeftoversScreenState
    extends ConsumerState<SubstitutesLeftoversScreen> {
  int _mode = 0; // 0 = Substitutes, 1 = Leftovers
  Dish? _selectedDish;
  final _missingCtrl = TextEditingController();
  final _leftoverCtrl = TextEditingController();

  bool _loading = false;
  String? _result;
  String? _error;

  @override
  void dispose() {
    _missingCtrl.dispose();
    _leftoverCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final profile = ref.read(userProfileProvider).value;
    if (profile == null) return;
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    final lang = ref.read(appStringsProvider).lang.aiLanguageName;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final missing = _missingCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      final output = await ref
          .read(aiServiceProvider)
          .suggestSubstitutesOrLeftovers(
            profile: profile,
            pantry: pantry,
            targetDish: _mode == 0 ? _selectedDish : null,
            missingIngredients: _mode == 0 ? missing : const [],
            leftoverDescription: _mode == 1 ? _leftoverCtrl.text : null,
            languageName: lang,
          );
      if (mounted) {
        setState(() {
          _result = output;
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

  @override
  Widget build(BuildContext context) {
    final dishes = ref.watch(dishesProvider).value ?? const [];
    final theme = Theme.of(context);
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(strings.t('substitutes_leftovers'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Ingredient substitutes'),
                selected: _mode == 0,
                selectedColor: AppTheme.charcoal,
                backgroundColor: AppTheme.surface,
                labelStyle: TextStyle(
                  color: _mode == 0 ? Colors.white : AppTheme.ink,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() {
                  _mode = 0;
                  _result = null;
                }),
              ),
              ChoiceChip(
                label: const Text('Leftover makeover'),
                selected: _mode == 1,
                selectedColor: AppTheme.coral,
                backgroundColor: AppTheme.surface,
                labelStyle: TextStyle(
                  color: _mode == 1 ? Colors.white : AppTheme.ink,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() {
                  _mode = 1;
                  _result = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Soft3DSurface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode == 0) ...[
                  DropdownButtonFormField<Dish>(
                    initialValue: _selectedDish,
                    decoration: const InputDecoration(
                      labelText: 'Select dish (optional)',
                      fillColor: AppTheme.canvas,
                    ),
                    items: dishes
                        .map(
                          (d) => DropdownMenuItem(value: d, child: Text(d.name)),
                        )
                        .toList(),
                    onChanged: (d) => setState(() => _selectedDish = d),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _missingCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Missing ingredients',
                      hintText: 'e.g. Curd, Lemon, Paneer',
                      fillColor: AppTheme.canvas,
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: _leftoverCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'What leftovers do you have?',
                      hintText: 'e.g. 2 cups cooked rice, half bowl dal',
                      fillColor: AppTheme.canvas,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: Text(
                    _loading
                        ? 'Thinking...'
                        : (_mode == 0
                            ? 'Find substitutes'
                            : 'Create leftover dish'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Soft3DSurface(
              color: AppTheme.tomatoTint,
              padding: const EdgeInsets.all(14),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.tomato,
                ),
              ),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 16),
            Soft3DSurface(
              padding: const EdgeInsets.all(16),
              child: Text(_result!, style: theme.textTheme.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }
}
