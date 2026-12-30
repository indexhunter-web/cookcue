import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dish.dart';
import '../providers/app_providers.dart';
import '../utils/food_image_helper.dart';

/// Displays a real-world photo for [dish] resolved by the Cookcue AI backend,
/// showing the local bundled category asset immediately as placeholder/fallback.
class DishPhoto extends ConsumerWidget {
  const DishPhoto({
    super.key,
    required this.dish,
    this.width,
    this.height,
    this.borderRadius = 14,
    this.fit = BoxFit.cover,
    this.fallbackBackgroundColor,
    this.fallbackIconColor,
    this.fallbackIconSize = 22,
  });

  final Dish dish;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;
  final Color? fallbackBackgroundColor;
  final Color? fallbackIconColor;
  final double fallbackIconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final aiService = ref.watch(aiServiceProvider);
    final localAsset = FoodImageHelper.assetForDish(dish);
    final dishName = dish.name.trim();

    Widget buildLocalFallback() => Image.asset(
          localAsset,
          fit: fit,
          errorBuilder: (_, _, _) => Container(
            color: fallbackBackgroundColor ?? const Color(0xFFFFEDE6),
            child: Icon(
              Icons.restaurant_rounded,
              size: fallbackIconSize,
              color: fallbackIconColor ?? const Color(0xFFE05D38),
            ),
          ),
        );

    final Widget imageWidget = (dishName.isEmpty || !aiService.isConfigured)
        ? buildLocalFallback()
        : Image.network(
            aiService.dishImageUrl(dishName),
            fit: fit,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded || frame != null) {
                return child;
              }
              return buildLocalFallback();
            },
            errorBuilder: (_, _, _) => buildLocalFallback(),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: imageWidget,
      ),
    );
  }
}
