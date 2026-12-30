import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/shopping_item.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/ingredient_autocomplete_field.dart';
import '../../core/widgets/soft_3d_card.dart';

class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  Future<void> _openItemDialog([ShoppingItem? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final qtyCtrl = TextEditingController(
      text: existing != null ? existing.quantity.toString() : '1',
    );
    var unit = existing?.unit ?? 'pcs';
    if (!IngredientMatcher.commonUnits.contains(unit)) unit = 'pcs';
    final formKey = GlobalKey<FormState>();
    final suggestions = ref.read(ingredientSuggestionsProvider);

    final saved = await showDialog<ShoppingItem>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add to shopping list' : 'Edit item'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IngredientAutocompleteField(
                    controller: nameCtrl,
                    suggestions: suggestions,
                    labelText: 'Item name',
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter item name'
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
                                (u) => DropdownMenuItem(
                                  value: u,
                                  child: Text(u),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => unit = v);
                          },
                        ),
                      ),
                    ],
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
                  ShoppingItem(
                    id: existing?.id ?? '',
                    name: nameCtrl.text.trim(),
                    quantity: double.parse(qtyCtrl.text.trim()),
                    unit: unit,
                    done: existing?.done ?? false,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    await ref.read(kitchenRepositoryProvider).upsertShoppingItem(user.uid, saved);
  }

  Future<void> _onToggleDone(ShoppingItem item, bool checked) async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final repo = ref.read(kitchenRepositoryProvider);

    await repo.upsertShoppingItem(user.uid, item.copyWith(done: checked));
    if (!checked || !mounted) return;

    // Offer to add ticked item directly into the pantry.
    var expiryDate = DateTime.now().add(const Duration(days: 7));
    final addToPantry = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Add ${item.name} to pantry?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Move ${item.quantity} ${item.unit} of ${item.name} into your pantry and track its expiry date.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: expiryDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (picked != null) {
                    setDialogState(() => expiryDate = picked);
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Expiry date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  child: Text(DateFormat.yMMMd().format(expiryDate)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep checked'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Add to pantry'),
            ),
          ],
        ),
      ),
    );

    if (addToPantry == true) {
      await repo.moveShoppingItemToPantry(
        uid: user.uid,
        item: item,
        expiryDate: expiryDate,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added ${item.name} to pantry.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shoppingAsync = ref.watch(shoppingItemsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Shopping list',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  Soft3DSurface(
                    borderRadius: 16,
                    onTap: () => _openItemDialog(),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(Icons.add_rounded, color: AppTheme.ink),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: shoppingAsync.when(
                loading: () => AsyncStateView.loading(
                  message: 'Loading shopping list...',
                ),
                error: (err, _) => AsyncStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load shopping list',
                  message: err.toString(),
                  isError: true,
                  actionLabel: 'Retry',
                  onAction: () => ref.invalidate(shoppingItemsProvider),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return AsyncStateView(
                      icon: Icons.shopping_bag_outlined,
                      lottieAsset: 'assets/lottie/empty_shopping.json',
                      title: 'Nothing to buy yet',
                      message:
                          'Add items manually, or cook a dish — groceries reaching zero appear here automatically.',
                      actionLabel: 'Add item',
                      onAction: () => _openItemDialog(),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final qtyText = item.quantity == item.quantity.roundToDouble()
                          ? item.quantity.toInt().toString()
                          : item.quantity.toString();

                      return Dismissible(
                        key: ValueKey('shop_${item.id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: AppTheme.tomatoTint,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: const Icon(
                            Icons.delete_outline,
                            color: AppTheme.tomato,
                          ),
                        ),
                        onDismissed: (_) async {
                          final user = ref.read(authStateProvider).value;
                          if (user == null) return;
                          await ref
                              .read(kitchenRepositoryProvider)
                              .deleteShoppingItem(user.uid, item.id);
                        },
                        child: Soft3DSurface(
                          onTap: () => _openItemDialog(item),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: CheckboxListTile(
                            value: item.done,
                            activeColor: AppTheme.herb,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              item.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                decoration: item.done
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: item.done
                                    ? AppTheme.mutedInk
                                    : AppTheme.ink,
                              ),
                            ),
                            subtitle: Text(
                              '$qtyText ${item.unit}',
                              style: theme.textTheme.bodySmall,
                            ),
                            secondary: IconButton(
                              tooltip: 'Move to pantry',
                              icon: const Icon(
                                Icons.kitchen_outlined,
                                color: AppTheme.coral,
                              ),
                              onPressed: () => _onToggleDone(item, true),
                            ),
                            onChanged: (checked) =>
                                _onToggleDone(item, checked ?? false),
                          ),
                        ),
                      );
                    },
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
