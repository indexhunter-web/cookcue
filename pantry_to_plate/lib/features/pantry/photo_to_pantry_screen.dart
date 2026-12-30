import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/pantry_item.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/ai_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/soft_3d_card.dart';

class PhotoToPantryScreen extends ConsumerStatefulWidget {
  const PhotoToPantryScreen({super.key});

  @override
  ConsumerState<PhotoToPantryScreen> createState() =>
      _PhotoToPantryScreenState();
}

class _PhotoToPantryScreenState extends ConsumerState<PhotoToPantryScreen> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _previewBytes;
  List<ExtractedGroceryItem> _items = [];
  bool _analyzing = false;
  bool _saving = false;
  String? _error;

  Future<void> _pickAndExtract(ImageSource source) async {
    setState(() {
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _previewBytes = bytes;
        _analyzing = true;
        _items = [];
      });

      final lang = ref.read(appStringsProvider).lang.aiLanguageName;
      final extracted = await ref
          .read(aiServiceProvider)
          .extractItemsFromPhoto(imageBytes: bytes, languageName: lang);

      if (!mounted) return;
      setState(() {
        _items = extracted;
        _analyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _saveSelected() async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final selected = _items.where((i) => i.selected).toList();
    if (selected.isEmpty) return;

    setState(() => _saving = true);
    try {
      final repo = ref.read(kitchenRepositoryProvider);
      final now = DateTime.now();
      for (final item in selected) {
        await repo.upsertPantryItem(
          user.uid,
          PantryItem(
            id: '',
            name: item.name,
            quantity: item.quantity,
            unit: item.unit,
            expiryDate: now.add(Duration(days: item.estimatedDaysToExpiry)),
            addedAt: now,
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added ${selected.length} item(s) to pantry.'),
        ),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedCount = _items.where((i) => i.selected).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Photo to pantry')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
        children: [
          Soft3DSurface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Snap your groceries or receipt',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'CookCue AI extracts each item, quantity, and estimated shelf life for you to confirm.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _analyzing
                            ? null
                            : () => _pickAndExtract(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _analyzing
                            ? null
                            : () => _pickAndExtract(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_previewBytes != null) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.memory(
                _previewBytes!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ],
          if (_analyzing) ...[
            const SizedBox(height: 24),
            const Center(
              child: CircularProgressIndicator(color: AppTheme.coral),
            ),
            const SizedBox(height: 10),
            Text(
              'Reading items from photo...',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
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
          if (_items.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Confirm extracted items', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            ...List.generate(_items.length, (i) {
              final item = _items[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Soft3DSurface(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: CheckboxListTile(
                    value: item.selected,
                    activeColor: AppTheme.herb,
                    title: Text(item.name, style: theme.textTheme.titleMedium),
                    subtitle: Text(
                      '${item.quantity} ${item.unit} — est. ${item.estimatedDaysToExpiry}d shelf life',
                      style: theme.textTheme.bodySmall,
                    ),
                    onChanged: (checked) {
                      setState(() {
                        _items[i] = item.copyWith(selected: checked ?? false);
                      });
                    },
                  ),
                ),
              );
            }),
          ],
        ],
      ),
      bottomNavigationBar: _items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: FilledButton(
                  onPressed:
                      (_saving || selectedCount == 0) ? null : _saveSelected,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text('Add $selectedCount item(s) to pantry'),
                ),
              ),
            ),
    );
  }
}
