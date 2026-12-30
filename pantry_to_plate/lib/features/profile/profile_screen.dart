import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/waste_record.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/ingredient_autocomplete_field.dart';
import '../../core/widgets/soft_3d_card.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  DateTime _reportMonth = DateTime(DateTime.now().year, DateTime.now().month);
  final _dislikeController = TextEditingController();
  final _backendUrlController = TextEditingController();
  bool _backendLoaded = false;
  bool? _backendHealthy;
  bool _checkingBackend = false;

  @override
  void dispose() {
    _dislikeController.dispose();
    _backendUrlController.dispose();
    super.dispose();
  }

  Future<void> _checkBackend() async {
    setState(() => _checkingBackend = true);
    final healthy = await ref.read(aiServiceProvider).checkHealth();
    if (mounted) {
      setState(() {
        _backendHealthy = healthy;
        _checkingBackend = false;
      });
    }
  }

  TimeOfDay _parseTime(String hhMm) {
    final parts = hhMm.split(':');
    final h = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 8;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _updateProfile(UserProfile updated) async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    await ref.read(kitchenRepositoryProvider).saveProfile(user.uid, updated);
  }

  Future<void> _pickMealTime(UserProfile profile, MealType meal) async {
    final currentStr = switch (meal) {
      MealType.breakfast => profile.mealTimes.breakfast,
      MealType.lunch => profile.mealTimes.lunch,
      MealType.dinner => profile.mealTimes.dinner,
    };
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(currentStr),
    );
    if (picked == null) return;
    final formatted = _formatTime(picked);
    final updatedTimes = switch (meal) {
      MealType.breakfast => profile.mealTimes.copyWith(breakfast: formatted),
      MealType.lunch => profile.mealTimes.copyWith(lunch: formatted),
      MealType.dinner => profile.mealTimes.copyWith(dinner: formatted),
    };
    await _updateProfile(profile.copyWith(mealTimes: updatedTimes));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final profileAsync = ref.watch(userProfileProvider);
    final wasteAsync = ref.watch(wasteProvider);
    final suggestions = ref.watch(ingredientSuggestionsProvider);
    final backendUrl = ref.watch(backendUrlProvider);
    final strings = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

    if (!_backendLoaded && backendUrl.isNotEmpty) {
      _backendUrlController.text = backendUrl;
      _backendLoaded = true;
    }

    return Scaffold(
      body: SafeArea(
        child: profileAsync.when(
          loading: () => AsyncStateView.loading(message: 'Loading profile...'),
          error: (err, _) => AsyncStateView(
            icon: Icons.error_outline_rounded,
            title: 'Could not load profile',
            message: err.toString(),
            isError: true,
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(userProfileProvider),
          ),
          data: (profile) {
            if (profile == null) {
              return AsyncStateView.loading(message: 'Loading preferences...');
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text(
                  strings.t('profile_settings'),
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 14),
                if (user != null)
                  Soft3DSurface(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppTheme.coralTint,
                          child: Icon(
                            Icons.person_outline,
                            color: AppTheme.coral,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName ?? user.email,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(user.email, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sign out',
                          onPressed: () =>
                              ref.read(authRepositoryProvider).signOut(),
                          icon: const Icon(Icons.logout_rounded),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                Text(strings.t('language'), style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                Soft3DSurface(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: AppLanguage.values.map((lang) {
                      final selected = strings.lang == lang;
                      return ChoiceChip(
                        label: Text(lang.label),
                        selected: selected,
                        selectedColor: AppTheme.charcoal,
                        backgroundColor: AppTheme.canvas,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : AppTheme.ink,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) async {
                          await _updateProfile(
                            profile.copyWith(language: lang.code),
                          );
                          await ref
                              .read(appLanguageProvider.notifier)
                              .setLanguage(lang);
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 18),
                Text(strings.t('ai_setup'), style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                Soft3DSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _backendHealthy == true
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_queue_rounded,
                            size: 18,
                            color: _backendHealthy == true
                                ? AppTheme.herb
                                : (_backendHealthy == false
                                    ? AppTheme.coral
                                    : AppTheme.mutedInk),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _backendHealthy == true
                                  ? 'Connected to Cookcue AI backend'
                                  : (_backendHealthy == false
                                      ? 'Backend unreachable at current URL'
                                      : 'AI runs securely via your Cookcue backend server'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: _backendHealthy == true
                                    ? AppTheme.herb
                                    : (_backendHealthy == false
                                        ? AppTheme.coral
                                        : AppTheme.mutedInk),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _backendUrlController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Backend server URL',
                          hintText: 'https://cookcue.onrender.com',
                          fillColor: AppTheme.canvas,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                await ref
                                    .read(backendUrlProvider.notifier)
                                    .setUrl(_backendUrlController.text);
                                await _checkBackend();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Saved backend server URL.'),
                                  ),
                                );
                              },
                              child: const Text('Save server URL'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            onPressed: _checkingBackend ? null : _checkBackend,
                            child: Text(_checkingBackend ? 'Checking...' : 'Test'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text('Preferences', style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                Soft3DSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Diet', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: DietType.values.map((d) {
                          final selected = profile.diet == d;
                          return ChoiceChip(
                            label: Text(d.label),
                            selected: selected,
                            selectedColor: AppTheme.charcoal,
                            backgroundColor: AppTheme.canvas,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : AppTheme.ink,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) =>
                                _updateProfile(profile.copyWith(diet: d)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Text('Spice level', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: SpiceLevel.values.map((s) {
                          final selected = profile.spiceLevel == s;
                          return ChoiceChip(
                            label: Text(s.label),
                            selected: selected,
                            selectedColor: AppTheme.coral,
                            backgroundColor: AppTheme.canvas,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : AppTheme.ink,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) =>
                                _updateProfile(profile.copyWith(spiceLevel: s)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Text('Dislikes', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: IngredientAutocompleteField(
                              controller: _dislikeController,
                              suggestions: suggestions,
                              labelText: 'Avoid ingredient',
                              hintText: 'e.g. Mushroom',
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () {
                              final raw = _dislikeController.text.trim();
                              if (raw.isEmpty) return;
                              final exists = profile.dislikes.any(
                                (d) => IngredientMatcher.matches(d, raw),
                              );
                              if (!exists) {
                                _updateProfile(
                                  profile.copyWith(
                                    dislikes: [...profile.dislikes, raw],
                                  ),
                                );
                              }
                              _dislikeController.clear();
                            },
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                      if (profile.dislikes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: profile.dislikes
                              .map(
                                (d) => InputChip(
                                  label: Text(d),
                                  onDeleted: () => _updateProfile(
                                    profile.copyWith(
                                      dislikes: profile.dislikes
                                          .where((x) => x != d)
                                          .toList(),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text('Meal times & reminders', style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                Soft3DSurface(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      ListTile(
                        title: const Text('Breakfast'),
                        trailing: Text(
                          _parseTime(profile.mealTimes.breakfast)
                              .format(context),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.coral,
                          ),
                        ),
                        onTap: () => _pickMealTime(profile, MealType.breakfast),
                      ),
                      const Divider(),
                      ListTile(
                        title: const Text('Lunch'),
                        trailing: Text(
                          _parseTime(profile.mealTimes.lunch).format(context),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.coral,
                          ),
                        ),
                        onTap: () => _pickMealTime(profile, MealType.lunch),
                      ),
                      const Divider(),
                      ListTile(
                        title: const Text('Dinner'),
                        trailing: Text(
                          _parseTime(profile.mealTimes.dinner).format(context),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.coral,
                          ),
                        ),
                        onTap: () => _pickMealTime(profile, MealType.dinner),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lead time: ${profile.leadMinutes} min before meal',
                              style: theme.textTheme.titleMedium,
                            ),
                            Slider(
                              value: profile.leadMinutes.toDouble(),
                              min: 15,
                              max: 120,
                              divisions: 7,
                              activeColor: AppTheme.coral,
                              onChanged: (val) => _updateProfile(
                                profile.copyWith(leadMinutes: val.round()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Monthly waste report',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _reportMonth = DateTime(
                          _reportMonth.year,
                          _reportMonth.month - 1,
                        );
                      }),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      DateFormat.yMMM().format(_reportMonth),
                      style: theme.textTheme.titleMedium,
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _reportMonth = DateTime(
                          _reportMonth.year,
                          _reportMonth.month + 1,
                        );
                      }),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                wasteAsync.when(
                  loading: () =>
                      AsyncStateView.loading(message: 'Loading waste report...'),
                  error: (err, _) => AsyncStateView(
                    icon: Icons.error_outline_rounded,
                    title: 'Could not load report',
                    message: err.toString(),
                    isError: true,
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(wasteProvider),
                  ),
                  data: (records) {
                    final monthly = records.where(
                      (r) =>
                          r.date.year == _reportMonth.year &&
                          r.date.month == _reportMonth.month,
                    ).toList();

                    if (monthly.isEmpty) {
                      return Soft3DSurface(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'No used or discarded items logged in ${DateFormat.yMMM().format(_reportMonth)}.',
                          style: theme.textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    final usedCount = monthly
                        .where((r) => r.outcome == WasteOutcome.used)
                        .length;
                    final discardedCount = monthly
                        .where((r) => r.outcome == WasteOutcome.discarded)
                        .length;
                    final total = usedCount + discardedCount;
                    final savedPct =
                        total == 0 ? 100 : ((usedCount / total) * 100).round();

                    return Soft3DSurface(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$savedPct% used before spoilage',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                '$usedCount used / $discardedCount wasted',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: total == 0 ? 1.0 : usedCount / total,
                              minHeight: 10,
                              backgroundColor: AppTheme.tomatoTint,
                              color: AppTheme.herb,
                            ),
                          ),
                          const SizedBox(height: 14),
                          ...monthly.take(8).map(
                                (r) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Icon(
                                        r.outcome == WasteOutcome.used
                                            ? Icons.check_circle_outline
                                            : Icons.delete_outline,
                                        size: 18,
                                        color: r.outcome == WasteOutcome.used
                                            ? AppTheme.herb
                                            : AppTheme.tomato,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(r.itemName)),
                                      Text(
                                        DateFormat.MMMd().format(r.date),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
