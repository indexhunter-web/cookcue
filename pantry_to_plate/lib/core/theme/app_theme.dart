import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens and Material 3 theme inspired by the warm-stone, charcoal,
/// and coral-tangerine food-app aesthetic.
class AppTheme {
  static const Color canvas = Color(0xFFF3F0EA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color stonePill = Color(0xFFE7E2D8);
  static const Color charcoal = Color(0xFF1E1E1E);
  static const Color ink = Color(0xFF1C1C1C);
  static const Color mutedInk = Color(0xFF6F6C66);
  static const Color outline = Color(0xFFEAE6DE);

  static const Color coral = Color(0xFFF98E55);
  static const Color coralTint = Color(0xFFFFEFE6);
  static const Color herb = Color(0xFF2E7D4B);
  static const Color herbTint = Color(0xFFE7F4EC);
  static const Color tomato = Color(0xFFD94336);
  static const Color tomatoTint = Color(0xFFFCECEB);

  static ThemeData light() {
    final bodyFont = GoogleFonts.plusJakartaSans();
    final baseText = ThemeData.light().textTheme.apply(
          fontFamily: bodyFont.fontFamily,
          bodyColor: ink,
          displayColor: ink,
        );

    final colorScheme = ColorScheme.fromSeed(
      seedColor: coral,
      brightness: Brightness.light,
      surface: surface,
      primary: charcoal,
      onPrimary: Colors.white,
      secondary: coral,
      error: tomato,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvas,
      textTheme: baseText.copyWith(
        headlineLarge: baseText.headlineLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 30,
          height: 1.12,
          letterSpacing: -0.6,
        ),
        headlineMedium: baseText.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 24,
          height: 1.18,
          letterSpacing: -0.4,
        ),
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 20,
          height: 1.22,
          letterSpacing: -0.2,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 18,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 15.5,
        ),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
        bodySmall: baseText.bodySmall?.copyWith(
          fontSize: 12.5,
          color: mutedInk,
          height: 1.4,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 17,
          color: ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: coral, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: tomato),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: charcoal,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w600,
            fontSize: 15.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: surface,
          minimumSize: const Size(0, 52),
          side: const BorderSide(color: outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: outline,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
