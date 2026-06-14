import 'package:flutter/material.dart';

/// Breathe app design system colors.
/// Matches the brand frame specification.
abstract final class AppColors {
  // Primary palette
  static const Color primary = Color(0xFF1C6D25);
  static const Color primaryDim = Color(0xFF096119);
  static const Color primaryContainer = Color(0xFF9DF197);
  static const Color onPrimary = Color(0xFFEAFFE2);
  static const Color onPrimaryContainer = Color(0xFF005C15);

  // Surface palette
  static const Color surface = Color(0xFFF8FAFB);
  static const Color surfaceBright = Color(0xFFF8FAFB);
  static const Color surfaceContainer = Color(0xFFEAEFF0);
  static const Color surfaceContainerLow = Color(0xFFF0F4F6);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerHigh = Color(0xFFE3E9EB);
  static const Color surfaceVariant = Color(0xFFDCE4E6);
  static const Color surfaceDim = Color(0xFFD4DBDE);

  // On-surface (text) palette
  static const Color onSurface = Color(0xFF2C3436);
  static const Color onSurfaceVariant = Color(0xFF596063);
  static const Color outline = Color(0xFF747C7E);
  static const Color outlineVariant = Color(0xFFACB3B6);

  // Background
  static const Color background = Color(0xFFF8FAFB);
  static const Color onBackground = Color(0xFF2C3436);

  // Secondary / accent (for decorative elements)
  static const Color secondary = Color(0xFF00649B);
  static const Color secondaryContainer = Color(0xFFCEE5FF);
  static const Color tertiary = Color(0xFF4B626E);
  static const Color tertiaryContainer = Color(0xFFCDE6F4);

  // Error
  static const Color error = Color(0xFFA83836);
  static const Color errorContainer = Color(0xFFFA746F);
  static const Color onError = Color(0xFFFFF7F6);
  static const Color onErrorContainer = Color(0xFF6E0A12);
}
