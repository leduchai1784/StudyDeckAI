import 'package:flutter/material.dart';

/// Brand constants are stable; UI surfaces and text resolve from the active theme.
abstract final class AppColors {
  static const primary = Color(0xFF5145E5);
  static const primaryDark = Color(0xFF3730A3);
  static const primaryContainer = Color(0xFFEEEBFF);
  static const background = Color(0xFFF8F9FC);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF191936);
  static const muted = Color(0xFF6B7280);
  static const border = Color(0xFFE2E2EA);
  static const vocabulary = Color(0xFF10B981);
  static const grammar = Color(0xFFF59E0B);
  static const listening = Color(0xFF3B82F6);
  static const reading = Color(0xFF8B5CF6);
  static const writing = Color(0xFFF97316);
  static const speaking = Color(0xFFEC4899);
  static const ai = Color(0xFF6366F1);

  static const light = ColorScheme.light(
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: primaryContainer,
    onPrimaryContainer: primaryDark,
    secondary: Color(0xFF525D83),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFC8D3FF),
    onSecondaryContainer: Color(0xFF373D63),
    surface: surface,
    onSurface: text,
    onSurfaceVariant: muted,
    outline: Color(0xFF9AA0AE),
    outlineVariant: border,
    error: Color(0xFFB91C1C),
    onError: Colors.white,
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFF991B1B),
  );

  static const dark = ColorScheme.dark(
    primary: Color(0xFFB8B0FF),
    onPrimary: Color(0xFF20185C),
    primaryContainer: Color(0xFF302858),
    onPrimaryContainer: Color(0xFFE5DFFF),
    secondary: Color(0xFFBDC6EC),
    onSecondary: Color(0xFF262E4A),
    secondaryContainer: Color(0xFF343E60),
    onSecondaryContainer: Color(0xFFE0E6FF),
    surface: Color(0xFF1A1D30),
    onSurface: Color(0xFFF1F0FA),
    onSurfaceVariant: Color(0xFFB5B9CC),
    outline: Color(0xFF858AA2),
    outlineVariant: Color(0xFF3A3E55),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF6B2025),
    onErrorContainer: Color(0xFFFFDAD6),
  );

  static ColorScheme of(BuildContext context) => Theme.of(context).colorScheme;
  static Color backgroundOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;
}
