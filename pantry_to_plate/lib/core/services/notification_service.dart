import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/dish.dart';
import '../models/pantry_item.dart';
import '../models/user_profile.dart';
import '../utils/recommendation_engine.dart';

class ScheduledCue {
  const ScheduledCue({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
  });

  final int id;
  final String title;
  final String body;
  final DateTime when;
}

class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'cookcue_reminders',
    'CookCue Meal & Expiry Reminders',
    description: 'Reminders before meals, prep-ahead soaking, and expiring food.',
    importance: Importance.high,
  );

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(_channel);
      await android?.requestNotificationsPermission();
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init skipped: $e');
    }
  }

  /// Computes all upcoming meal, prep-ahead, and expiry notifications.
  /// Pure calculation so it can be unit-tested deterministically.
  static List<ScheduledCue> buildSchedule({
    required UserProfile profile,
    required List<Dish> dishes,
    required List<PantryItem> pantryItems,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final cues = <ScheduledCue>[];
    var nextId = 100;

    final mealMap = <MealType, String>{
      MealType.breakfast: profile.mealTimes.breakfast,
      MealType.lunch: profile.mealTimes.lunch,
      MealType.dinner: profile.mealTimes.dinner,
    };

    for (final entry in mealMap.entries) {
      final meal = entry.key;
      final parts = entry.value.split(':');
      final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 8;
      final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;

      var mealTime = DateTime(
        reference.year,
        reference.month,
        reference.day,
        hour,
        minute,
      );
      var remindAt = mealTime.subtract(Duration(minutes: profile.leadMinutes));
      if (!remindAt.isAfter(reference)) {
        mealTime = mealTime.add(const Duration(days: 1));
        remindAt = mealTime.subtract(Duration(minutes: profile.leadMinutes));
      }

      final topDishes = RecommendationEngine.recommend(
        mealType: meal,
        profile: profile,
        dishes: dishes,
        pantryItems: pantryItems,
        now: reference,
      );
      final topSuggestion = topDishes.isNotEmpty ? topDishes.first.dish : null;

      cues.add(
        ScheduledCue(
          id: nextId++,
          title: '${meal.label} in ${profile.leadMinutes} min',
          body: topSuggestion != null
              ? 'CookCue suggests ${topSuggestion.name}. Tap to review ingredients.'
              : 'Open CookCue to pick your ${meal.label.toLowerCase()}.',
          when: remindAt,
        ),
      );

      // Prep-ahead reminders (soaking, fermenting) for dishes matching this meal.
      for (final rec in topDishes.take(3)) {
        if (rec.dish.prepAheadHours <= 0) continue;
        var prepTime =
            mealTime.subtract(Duration(hours: rec.dish.prepAheadHours));
        if (!prepTime.isAfter(reference)) {
          prepTime = prepTime.add(const Duration(days: 1));
        }
        cues.add(
          ScheduledCue(
            id: nextId++,
            title: 'Prep ahead for ${rec.dish.name}',
            body:
                'Start soaking/prepping ${rec.dish.prepAheadHours}h before ${meal.label.toLowerCase()}.',
            when: prepTime,
          ),
        );
      }
    }

    // Expiry reminders for items expiring within 3 days.
    final expiring = pantryItems
        .where((p) => p.expiryStatus(now: reference) == ExpiryStatus.expiringSoon)
        .toList();
    if (expiring.isNotEmpty) {
      var morning = DateTime(
        reference.year,
        reference.month,
        reference.day,
        9,
        0,
      );
      if (!morning.isAfter(reference)) {
        morning = morning.add(const Duration(days: 1));
      }
      final names = expiring.take(3).map((e) => e.name).join(', ');
      final extra = expiring.length > 3 ? ' +${expiring.length - 3} more' : '';
      cues.add(
        ScheduledCue(
          id: nextId++,
          title: '${expiring.length} pantry item(s) expiring soon',
          body: 'Use soon: $names$extra',
          when: morning,
        ),
      );
    }

    return cues;
  }

  Future<void> rescheduleAll({
    required UserProfile profile,
    required List<Dish> dishes,
    required List<PantryItem> pantryItems,
  }) async {
    await initialize();
    if (!_initialized) return;

    try {
      await _plugin.cancelAll();
      final cues = buildSchedule(
        profile: profile,
        dishes: dishes,
        pantryItems: pantryItems,
      );

      for (final cue in cues) {
        final tzTime = tz.TZDateTime.from(cue.when, tz.local);
        await _plugin.zonedSchedule(
          id: cue.id,
          title: cue.title,
          body: cue.body,
          scheduledDate: tzTime,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Failed to schedule notifications: $e');
    }
  }

  Future<void> showTestNotification() async {
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.show(
        id: 999,
        title: 'CookCue meal reminder',
        body: 'Everything is ready — reminders will fire before each meal!',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Test notification skipped: $e');
    }
  }
}
