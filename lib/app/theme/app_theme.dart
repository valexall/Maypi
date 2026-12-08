import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class AppColors {
  static const brandGreen = Color(0xFF216348);
  static const deepGreen = Color(0xFF1B4936);
  static const sage = Color(0xFFD9EBD9);
  static const mint = Color(0xFFE8FAF2);
  static const yellow = Color(0xFFFFCF56);
  static const orange = Color(0xFFFF861D);
  static const warmSurface = Color(0xFFFCF4E9);
  static const text = Color(0xFF101E2D);
  static const surface = Color(0xFFF4F9F2);
  static const gpsGreen = Color(0xFF008660);
  static const gpsMint = Color(0xFF06B88B);
  static const citizenBlue = Color(0xFF2878D0);
  static const error = Color(0xFFBA1A1A);
  static const muted = Color(0xFF52616D);
  static const border = Color(0xFFD9E9DA);
}

abstract final class AppTheme {
  static final ColorScheme _scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.brandGreen,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.brandGreen,
        onPrimary: Colors.white,
        secondary: AppColors.deepGreen,
        onSecondary: Colors.white,
        tertiary: AppColors.yellow,
        onTertiary: AppColors.text,
        error: AppColors.error,
        onError: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.text,
        outline: AppColors.border,
      );

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: _scheme,
    scaffoldBackgroundColor: AppColors.surface,
    textTheme: GoogleFonts.poppinsTextTheme().apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shadowColor: AppColors.text.withValues(alpha: 0.08),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.text,
        backgroundColor: Colors.white,
        fixedSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
  );
}
