import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/data/firestore_repository.dart';
import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/async_state_view.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/auth/splash_intro_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var firebaseReady = false;
  try {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
    firebaseReady = true;
  } catch (_) {
    // Allows running in local preview mode when google-services.json is not yet added.
    firebaseReady = false;
  }

  runApp(
    ProviderScope(
      overrides: [
        useFirebaseProvider.overrideWithValue(firebaseReady),
        if (firebaseReady) ...[
          authRepositoryProvider.overrideWithValue(FirebaseAuthRepository()),
          kitchenRepositoryProvider.overrideWithValue(
            FirestoreKitchenRepository(),
          ),
        ],
      ],
      child: const PantryToPlateApp(),
    ),
  );
}

class PantryToPlateApp extends ConsumerWidget {
  const PantryToPlateApp({super.key, this.skipIntro = false});

  final bool skipIntro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'CookCue',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: SplashIntroGate(
        skipIntro: skipIntro,
        child: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return authState.when(
      loading: () => Scaffold(
        body: AsyncStateView.loading(message: 'Opening your kitchen...'),
      ),
      error: (err, _) => Scaffold(
        body: AsyncStateView(
          icon: Icons.error_outline_rounded,
          title: 'Sign-in error',
          message: err.toString(),
          isError: true,
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(authStateProvider),
        ),
      ),
      data: (user) {
        if (user == null) {
          return const SignInScreen();
        }
        final profileAsync = ref.watch(userProfileProvider);
        return profileAsync.when(
          loading: () => Scaffold(
            body: AsyncStateView.loading(message: 'Loading your profile...'),
          ),
          error: (err, _) => Scaffold(
            body: AsyncStateView(
              icon: Icons.error_outline_rounded,
              title: 'Could not load profile',
              message: err.toString(),
              isError: true,
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(userProfileProvider),
            ),
          ),
          data: (profile) {
            if (profile == null || !profile.onboardingComplete) {
              return const OnboardingScreen();
            }
            return const AppShell();
          },
        );
      },
    );
  }
}
