import 'package:flutter/material.dart';

/// Material 3 color palette for Letter Rush.
///
/// All foreground/background pairs are chosen to meet or exceed WCAG AA
/// contrast (4.5:1 for normal text, 3:1 for large text/icons).
abstract final class AppColors {
  // Light scheme
  static const Color lightPrimary = Color(0xFF3344B8);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFDEE2FF);
  static const Color lightOnPrimaryContainer = Color(0xFF0A165E);

  static const Color lightSecondary = Color(0xFFB84314);
  static const Color lightOnSecondary = Color(0xFFFFFFFF);
  static const Color lightSecondaryContainer = Color(0xFFFFDBD0);
  static const Color lightOnSecondaryContainer = Color(0xFF3B1002);

  static const Color lightTertiary = Color(0xFF0C6B58);
  static const Color lightOnTertiary = Color(0xFFFFFFFF);
  static const Color lightTertiaryContainer = Color(0xFFA2F2DC);
  static const Color lightOnTertiaryContainer = Color(0xFF002019);

  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
  static const Color lightErrorContainer = Color(0xFFFFDAD6);
  static const Color lightOnErrorContainer = Color(0xFF410002);

  static const Color lightSurface = Color(0xFFFAF9FD);
  static const Color lightSurfaceContainer = Color(0xFFF0EFF7);
  static const Color lightSurfaceContainerHigh = Color(0xFFE7E6F0);
  static const Color lightOnSurface = Color(0xFF1A1B23);
  static const Color lightOnSurfaceVariant = Color(0xFF454654);
  static const Color lightOutline = Color(0xFF757686);

  // Dark scheme
  static const Color darkPrimary = Color(0xFFBAC3FF);
  static const Color darkOnPrimary = Color(0xFF15247B);
  static const Color darkPrimaryContainer = Color(0xFF28379A);
  static const Color darkOnPrimaryContainer = Color(0xFFDEE2FF);

  static const Color darkSecondary = Color(0xFFFFB59A);
  static const Color darkOnSecondary = Color(0xFF5F1D04);
  static const Color darkSecondaryContainer = Color(0xFF832E0B);
  static const Color darkOnSecondaryContainer = Color(0xFFFFDBD0);

  static const Color darkTertiary = Color(0xFF86D6C0);
  static const Color darkOnTertiary = Color(0xFF00382C);
  static const Color darkTertiaryContainer = Color(0xFF005141);
  static const Color darkOnTertiaryContainer = Color(0xFFA2F2DC);

  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkOnError = Color(0xFF690005);
  static const Color darkErrorContainer = Color(0xFF93000A);
  static const Color darkOnErrorContainer = Color(0xFFFFDAD6);

  static const Color darkSurface = Color(0xFF12131A);
  static const Color darkSurfaceContainer = Color(0xFF1C1D26);
  static const Color darkSurfaceContainerHigh = Color(0xFF262733);
  static const Color darkOnSurface = Color(0xFFE4E4EE);
  static const Color darkOnSurfaceVariant = Color(0xFFC5C6D6);
  static const Color darkOutline = Color(0xFF8F90A0);

  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: lightPrimary,
    onPrimary: lightOnPrimary,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: lightSecondary,
    onSecondary: lightOnSecondary,
    secondaryContainer: lightSecondaryContainer,
    onSecondaryContainer: lightOnSecondaryContainer,
    tertiary: lightTertiary,
    onTertiary: lightOnTertiary,
    tertiaryContainer: lightTertiaryContainer,
    onTertiaryContainer: lightOnTertiaryContainer,
    error: lightError,
    onError: lightOnError,
    errorContainer: lightErrorContainer,
    onErrorContainer: lightOnErrorContainer,
    surface: lightSurface,
    onSurface: lightOnSurface,
    onSurfaceVariant: lightOnSurfaceVariant,
    outline: lightOutline,
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF5F4FA),
    surfaceContainer: lightSurfaceContainer,
    surfaceContainerHigh: lightSurfaceContainerHigh,
    surfaceContainerHighest: Color(0xFFE0DFEB),
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: darkPrimary,
    onPrimary: darkOnPrimary,
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: darkSecondary,
    onSecondary: darkOnSecondary,
    secondaryContainer: darkSecondaryContainer,
    onSecondaryContainer: darkOnSecondaryContainer,
    tertiary: darkTertiary,
    onTertiary: darkOnTertiary,
    tertiaryContainer: darkTertiaryContainer,
    onTertiaryContainer: darkOnTertiaryContainer,
    error: darkError,
    onError: darkOnError,
    errorContainer: darkErrorContainer,
    onErrorContainer: darkOnErrorContainer,
    surface: darkSurface,
    onSurface: darkOnSurface,
    onSurfaceVariant: darkOnSurfaceVariant,
    outline: darkOutline,
    surfaceContainerLowest: Color(0xFF0D0E14),
    surfaceContainerLow: Color(0xFF171820),
    surfaceContainer: darkSurfaceContainer,
    surfaceContainerHigh: darkSurfaceContainerHigh,
    surfaceContainerHighest: Color(0xFF313240),
  );
}
