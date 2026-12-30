import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/pantry_item.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/open_food_facts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/soft_3d_card.dart';
import 'barcode_scanner_screen.dart';
import 'pantry_item_sheet.dart';
import 'photo_to_pantry_screen.dart';

class PantryScreen extends ConsumerStatefulWidget {
  const PantryScreen({super.key});

  @override
  ConsumerState<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends ConsumerState<PantryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  ExpiryStatus? _filterStatus;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openSheet([PantryItem? item, ScannedProduct? scanned]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PantryItemSheet(existing: item, scannedProduct: scanned),
    );
  }

  Future<void> _scanBarcode() async {
    final product = await Navigator.of(context).push<ScannedProduct>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (product != null && mounted) {
      _openSheet(null, product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pantryAsync = ref.watch(pantryItemsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Soft3DSurface(
                      borderRadius: 18,
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search pantry...',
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
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    borderRadius: 16,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PhotoToPantryScreen(),
                      ),
                    ),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.photo_camera_outlined,
                        color: AppTheme.coral,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    borderRadius: 16,
                    onTap: _scanBarcode,
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.qr_code_scanner_rounded,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    borderRadius: 16,
                    onTap: () => _openSheet(),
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
              child: pantryAsync.when(
                loading: () =>
                    AsyncStateView.loading(message: 'Checking your pantry...'),
                error: (err, _) => AsyncStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load pantry',
                  message: err.toString(),
                  isError: true,
                  actionLabel: 'Retry',
                  onAction: () => ref.invalidate(pantryItemsProvider),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        _PantryGaugeCard(
                          freshCount: 0,
                          expiringCount: 0,
                          expiredCount: 0,
                          onAddTap: () => _openSheet(),
                        ),
                        const SizedBox(height: 16),
                        AsyncStateView(
                          icon: Icons.kitchen_outlined,
                          lottieAsset: 'assets/lottie/empty_pantry.json',
                          title: 'Your pantry is empty',
                          message:
                              'Tap + above to add groceries and track expiry dates.',
                          actionLabel: 'Add first item',
                          onAction: () => _openSheet(),
                        ),
                      ],
                    );
                  }

                  final freshCount = items
                      .where((i) => i.expiryStatus() == ExpiryStatus.fresh)
                      .length;
                  final expiringCount = items
                      .where(
                        (i) => i.expiryStatus() == ExpiryStatus.expiringSoon,
                      )
                      .length;
                  final expiredCount = items
                      .where((i) => i.expiryStatus() == ExpiryStatus.expired)
                      .length;

                  final filtered = items.where((item) {
                    final matchesQuery =
                        IngredientMatcher.containsIgnoreCase(item.name, _query);
                    final matchesStatus = _filterStatus == null ||
                        item.expiryStatus() == _filterStatus;
                    return matchesQuery && matchesStatus;
                  }).toList();

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      _PantryGaugeCard(
                        freshCount: freshCount,
                        expiringCount: expiringCount,
                        expiredCount: expiredCount,
                        onAddTap: () => _openSheet(),
                      ),
                      const SizedBox(height: 14),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _StatusFilterPill(
                              label: 'All (${items.length})',
                              selected: _filterStatus == null,
                              onTap: () => setState(() => _filterStatus = null),
                            ),
                            const SizedBox(width: 8),
                            ...ExpiryStatus.values.map(
                              (status) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _StatusFilterPill(
                                  label: status.label,
                                  selected: _filterStatus == status,
                                  onTap: () => setState(
                                    () => _filterStatus =
                                        _filterStatus == status ? null : status,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (filtered.isEmpty)
                        AsyncStateView(
                          icon: Icons.search_off_rounded,
                          title: 'No matching items',
                          message: 'Try clearing your search or status filter.',
                          actionLabel: 'Clear filters',
                          onAction: () {
                            _searchController.clear();
                            setState(() {
                              _query = '';
                              _filterStatus = null;
                            });
                          },
                        )
                      else
                        ...filtered.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _PantryItemTile(
                              item: item,
                              theme: theme,
                              onTap: () => _openSheet(item),
                              onDelete: () async {
                                final user = ref.read(authStateProvider).value;
                                if (user == null) return;
                                final repo = ref.read(kitchenRepositoryProvider);
                                await repo.deletePantryItem(user.uid, item.id);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Removed ${item.name}'),
                                    action: SnackBarAction(
                                      label: 'Undo',
                                      onPressed: () {
                                        repo.upsertPantryItem(user.uid, item);
                                      },
                                    ),
                                  ),
                                );
                              },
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

class _PantryGaugeCard extends StatelessWidget {
  const _PantryGaugeCard({
    required this.freshCount,
    required this.expiringCount,
    required this.expiredCount,
    required this.onAddTap,
  });

  final int freshCount;
  final int expiringCount;
  final int expiredCount;
  final VoidCallback onAddTap;

  @override
  Widget build(BuildContext context) {
    final total = freshCount + expiringCount + expiredCount;
    final theme = Theme.of(context);

    return Column(
      children: [
        SizedBox(
          height: 150,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              CustomPaint(
                size: const Size(250, 130),
                painter: _SegmentedArcPainter(
                  total: total,
                  freshCount: freshCount,
                  expiringCount: expiringCount,
                  expiredCount: expiredCount,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      size: 16,
                      color: AppTheme.coral,
                    ),
                    Text(
                      '$total items',
                      style: theme.textTheme.headlineMedium,
                    ),
                    Text(
                      expiringCount > 0
                          ? '$expiringCount expiring soon'
                          : 'All stocked & fresh',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: expiringCount > 0
                            ? AppTheme.coral
                            : AppTheme.mutedInk,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: AppTheme.stonePill,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            onTap: onAddTap,
            borderRadius: BorderRadius.circular(24),
            child: const SizedBox(
              width: double.infinity,
              height: 46,
              child: Icon(Icons.add_rounded, color: AppTheme.ink),
            ),
          ),
        ),
      ],
    );
  }
}

class _SegmentedArcPainter extends CustomPainter {
  _SegmentedArcPainter({
    required this.total,
    required this.freshCount,
    required this.expiringCount,
    required this.expiredCount,
  });

  final int total;
  final int freshCount;
  final int expiringCount;
  final int expiredCount;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 10;
    const sweepTotal = math.pi;
    const gap = 0.075;
    final segSweep = (sweepTotal - gap * (segments - 1)) / segments;

    final center = Offset(size.width / 2, size.height - 14);
    final radius = math.min(size.width * 0.42, size.height - 28);

    final activeSegments = total == 0 ? 0 : (freshCount + expiringCount + expiredCount);
    final freshSegs = total == 0 ? 0 : ((freshCount / activeSegments) * segments).round();
    final expiringSegs =
        total == 0 ? 0 : ((expiringCount / activeSegments) * segments).round();

    for (var i = 0; i < segments; i++) {
      final startAngle = math.pi + i * (segSweep + gap);
      Color color;
      if (total == 0) {
        color = AppTheme.stonePill;
      } else if (i < freshSegs) {
        color = AppTheme.herb;
      } else if (i < freshSegs + expiringSegs) {
        color = AppTheme.coral;
      } else if (expiredCount > 0) {
        color = AppTheme.tomato;
      } else {
        color = AppTheme.stonePill;
      }

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        segSweep,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentedArcPainter oldDelegate) {
    return oldDelegate.total != total ||
        oldDelegate.freshCount != freshCount ||
        oldDelegate.expiringCount != expiringCount ||
        oldDelegate.expiredCount != expiredCount;
  }
}

class _StatusFilterPill extends StatelessWidget {
  const _StatusFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.charcoal : AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppTheme.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _PantryItemTile extends StatelessWidget {
  const _PantryItemTile({
    required this.item,
    required this.theme,
    required this.onTap,
    required this.onDelete,
  });

  final PantryItem item;
  final ThemeData theme;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final status = item.expiryStatus();
    final days = item.daysUntilExpiry();
    final (Color fg, Color bg) = switch (status) {
      ExpiryStatus.fresh => (AppTheme.herb, AppTheme.herbTint),
      ExpiryStatus.expiringSoon => (AppTheme.coral, AppTheme.coralTint),
      ExpiryStatus.expired => (AppTheme.tomato, AppTheme.tomatoTint),
    };

    final qtyText = item.quantity == item.quantity.roundToDouble()
        ? item.quantity.toInt().toString()
        : item.quantity.toString();

    final expiryLabel = switch (days) {
      < 0 => 'Expired ${days.abs()}d ago',
      0 => 'Expires today',
      1 => 'Expires tomorrow',
      _ => 'Expires ${DateFormat.MMMd().format(item.expiryDate)}',
    };

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppTheme.tomatoTint,
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Icon(Icons.delete_outline, color: AppTheme.tomato),
      ),
      onDismissed: (_) => onDelete(),
      child: Soft3DSurface(
        borderRadius: 22,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.inventory_2_outlined, color: fg, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    '$qtyText ${item.unit} — $expiryLabel',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                status.label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
