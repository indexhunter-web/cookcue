import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../dishes/dishes_screen.dart';
import '../home/home_screen.dart';
import '../pantry/pantry_screen.dart';
import '../profile/profile_screen.dart';
import '../shopping/shopping_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // Keep local notifications in sync when profile, dishes, or pantry change.
    ref.watch(notificationSyncProvider);
    final strings = ref.watch(appStringsProvider);

    const screens = [
      HomeScreen(),
      PantryScreen(),
      DishesScreen(),
      ShoppingScreen(),
      ProfileScreen(),
    ];

    return Scaffold(
      body: screens[_index],
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppTheme.charcoal,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  icon: Icons.home_rounded,
                  label: strings.t('home'),
                  selected: _index == 0,
                  onTap: () => setState(() => _index = 0),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.kitchen_rounded,
                  label: strings.t('pantry'),
                  selected: _index == 1,
                  onTap: () => setState(() => _index = 1),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.restaurant_menu_rounded,
                  label: strings.t('dishes'),
                  selected: _index == 2,
                  highlightPill: true,
                  onTap: () => setState(() => _index = 2),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.shopping_bag_rounded,
                  label: strings.t('shopping'),
                  selected: _index == 3,
                  onTap: () => setState(() => _index = 3),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.settings_rounded,
                  label: strings.t('profile'),
                  selected: _index == 4,
                  onTap: () => setState(() => _index = 4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.highlightPill = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool highlightPill;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.coral : Colors.white.withValues(alpha: 0.72);

    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Tooltip(
          message: label,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            decoration: highlightPill
                ? BoxDecoration(
                    color: selected
                        ? AppTheme.coral
                        : AppTheme.coral.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(14),
                  )
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: highlightPill ? AppTheme.charcoal : color,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: highlightPill ? AppTheme.charcoal : color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
