import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../theme/app_theme.dart';

/// Consistent empty, loading, and error states for every list in the app.
class AsyncStateView extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.lottieAsset,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? lottieAsset;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  factory AsyncStateView.loading({String message = 'Loading your kitchen...'}) {
    return _LoadingStateView(loadingMessage: message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = isError ? AppTheme.tomato : AppTheme.coral;
    final tint = isError ? AppTheme.tomatoTint : AppTheme.coralTint;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (lottieAsset != null)
                SizedBox(
                  width: 112,
                  height: 112,
                  child: Lottie.asset(
                    lottieAsset!,
                    repeat: true,
                    frameRate: FrameRate.max,
                    errorBuilder: (_, _, _) => Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(icon, color: accent, size: 30),
                    ),
                  ),
                )
              else
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, color: accent, size: 30),
                ),
              const SizedBox(height: 14),
              Text(
                title,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 13.5),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingStateView extends AsyncStateView {
  const _LoadingStateView({required this.loadingMessage})
      : super(
          icon: Icons.hourglass_top_rounded,
          title: '',
          message: loadingMessage,
        );

  final String loadingMessage;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppTheme.coral),
            const SizedBox(height: 16),
            Text(
              loadingMessage,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
