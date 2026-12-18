import 'package:flutter/material.dart';

/// Brand constants are stable; UI surfaces and text resolve from the active theme.
abstract final class AppColors {
  static const ink = Color(0xff293344);
  static const cardShadow = BoxShadow(color: ink, offset: Offset(2, 3));
  static const green = Color(0xff21c45e);
  static const sky = Color(0xffadd8e3);
  static const mint = Color(0xffa9f99d);
  static const peach = Color(0xffffbdb4);
  static const gold = Color(0xffffe69b);
  static const primary = ink;
  static const primaryDark = ink;
  static const primaryContainer = sky;
  static const background = Color(0xFFFAF8F3);
  static const surface = Color(0xFFFFFFFF);
  static const text = ink;
  static const muted = Color(0xFF505D6E);
  static const border = Color(0xFF9DAAB4);
  static const vocabulary = Color(0xFF10B981);
  static const grammar = Color(0xFFF59E0B);
  static const listening = Color(0xFF3B82F6);
  static const reading = Color(0xFF00786A);
  static const writing = Color(0xFFF97316);
  static const speaking = Color(0xFFEC4899);
  static const ai = Color(0xFF155E75);

  static const light = ColorScheme.light(
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: primaryContainer,
    onPrimaryContainer: primaryDark,
    secondary: Color(0xFF156071),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFC9E9F0),
    onSecondaryContainer: Color(0xFF203B45),
    surface: surface,
    surfaceContainerLow: Color(0xffFAF8F3),
    surfaceContainer: Color(0xffF2F5F5),
    surfaceContainerHigh: Color(0xffEBF1F4),
    surfaceContainerHighest: Color(0xffE2E9EF),
    onSurface: text,
    onSurfaceVariant: muted,
    outline: Color(0xFF293344),
    outlineVariant: border,
    error: Color(0xFFB91C1C),
    onError: Colors.white,
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFF991B1B),
  );

  static const dark = ColorScheme.dark(
    primary: Color(0xFF9CE8C3),
    onPrimary: Color(0xFF112D21),
    primaryContainer: Color(0xFF22485A),
    onPrimaryContainer: Color(0xFFDBF6FF),
    secondary: Color(0xFFADD8E3),
    onSecondary: Color(0xFF162632),
    secondaryContainer: Color(0xFF314D5A),
    onSecondaryContainer: Color(0xFFE6F9FF),
    surface: Color(0xFF223244),
    surfaceContainerLow: Color(0xff14212F),
    surfaceContainer: Color(0xff203143),
    surfaceContainerHigh: Color(0xff2D4054),
    surfaceContainerHighest: Color(0xff354D60),
    onSurface: Color(0xFFFAF8F3),
    onSurfaceVariant: Color(0xFFCCD8E2),
    outline: Color(0xFFA6BECA),
    outlineVariant: Color(0xFF668397),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF6B2025),
    onErrorContainer: Color(0xFFFFDAD6),
  );

  // Keep existing deck records intact while displaying the legacy default
  // with the same accent as the current deck picker.
  static Color deckAccent(int value) =>
      value == 0xff6d28d9 ? const Color(0xff136276) : Color(value);

  static ColorScheme of(BuildContext context) => Theme.of(context).colorScheme;
  static Color backgroundOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;
}
