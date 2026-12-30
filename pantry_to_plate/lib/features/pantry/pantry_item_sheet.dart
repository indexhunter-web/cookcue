import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/pantry_item.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/open_food_facts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/ingredient_autocomplete_field.dart';
import 'barcode_scanner_screen.dart';

class PantryItemSheet extends ConsumerStatefulWidget {
  const PantryItemSheet({super.key, this.existing, this.scannedProduct});

  final PantryItem? existing;
  final ScannedProduct? scannedProduct;

  @override
  ConsumerState<PantryItemSheet> createState() => _PantryItemSheetState();
}

class _PantryItemSheetState extends ConsumerState<PantryItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _qtyController;
  late String _unit;
  late DateTime _expiryDate;
  bool _saving = false;
  bool _estimating = false;
  String? _estimateReason;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final scanned = widget.scannedProduct;
    _nameController = TextEditingController(
      text: existing?.name ?? scanned?.name ?? '',
    );
    _qtyController = TextEditingController(
      text: existing != null
          ? _formatQty(existing.quantity)
          : (scanned != null ? _formatQty(scanned.quantity) : '1'),
    );
    _unit = existing?.unit ?? scanned?.unit ?? 'pcs';
    if (!IngredientMatcher.commonUnits.contains(_unit)) {
      _unit = 'pcs';
    }
    _expiryDate =
        existing?.expiryDate ?? DateTime.now().add(const Duration(days: 5));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  String _formatQty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toString();

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) {
      setState(() {
        _expiryDate = picked;
        _estimateReason = null;
      });
    }
  }

  Future<void> _estimateExpiry() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an item name first.')),
      );
      return;
    }
    setState(() => _estimating = true);
    try {
      final lang = ref.read(appStringsProvider).lang.aiLanguageName;
      final est = await ref
          .read(aiServiceProvider)
          .estimateExpiry(itemName: name, languageName: lang);
      if (mounted) {
        setState(() {
          _expiryDate = DateTime.now().add(Duration(days: est.days));
          _estimateReason = '${est.days} days: ${est.reason}';
        });
      }
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final qty = double.parse(_qtyController.text.trim());
      final item = PantryItem(
        id: widget.existing?.id ?? '',
        name: _nameController.text.trim(),
        quantity: qty,
        unit: _unit,
        expiryDate: _expiryDate,
        addedAt: widget.existing?.addedAt ?? DateTime.now(),
      );
      await ref
          .read(kitchenRepositoryProvider)
          .upsertPantryItem(user.uid, item);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = ref.watch(ingredientSuggestionsProvider);
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit ? 'Edit grocery item' : 'Add to pantry',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (!isEdit)
                  IconButton(
                    tooltip: 'Scan barcode',
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    onPressed: () async {
                      final product = await Navigator.of(context)
                          .push<ScannedProduct>(
                        MaterialPageRoute(
                          builder: (_) => const BarcodeScannerScreen(),
                        ),
                      );
                      if (product != null && mounted) {
                        setState(() {
                          _nameController.text = product.name;
                          _qtyController.text = _formatQty(product.quantity);
                          if (IngredientMatcher.commonUnits
                              .contains(product.unit)) {
                            _unit = product.unit;
                          }
                        });
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            IngredientAutocompleteField(
              controller: _nameController,
              suggestions: suggestions,
              labelText: 'Item name',
              hintText: 'e.g. Milk, Tomatoes, Paneer',
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter an item name' : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _qtyController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Quantity'),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'Enter > 0';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: IngredientMatcher.commonUnits
                        .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _unit = value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Expiry date',
                        suffixIcon:
                            Icon(Icons.calendar_today_outlined, size: 18),
                      ),
                      child: Text(DateFormat.yMMMd().format(_expiryDate)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _estimating ? null : _estimateExpiry,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: Text(_estimating ? '...' : 'Estimate'),
                ),
              ],
            ),
            if (_estimateReason != null) ...[
              const SizedBox(height: 6),
              Text(
                _estimateReason!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.herb,
                    ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(isEdit ? 'Save changes' : 'Add item'),
            ),
            if (isEdit) ...[
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppTheme.tomato),
                onPressed: _saving
                    ? null
                    : () async {
                        final user = ref.read(authStateProvider).value;
                        if (user == null) return;
                        await ref
                            .read(kitchenRepositoryProvider)
                            .deletePantryItem(user.uid, widget.existing!.id);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                child: const Text('Remove from pantry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
