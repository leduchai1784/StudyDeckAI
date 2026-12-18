import 'package:flutter/material.dart';
import 'app_colors.dart';

abstract final class AppTypography {
  static const fontFamily = 'BeVietnamPro';
  static final light = forScheme(AppColors.light);
  static final dark = forScheme(AppColors.dark);

  static TextTheme forScheme(ColorScheme colors) {
    TextStyle text(double size, FontWeight weight, {bool muted = false}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          height: 1.5,
          color: muted ? colors.onSurfaceVariant : colors.onSurface,
        );
    return TextTheme(
      displayLarge:
          text(36, FontWeight.w700).copyWith(height: 1.2, letterSpacing: -1),
      displayMedium:
          text(32, FontWeight.w700).copyWith(height: 1.25, letterSpacing: -.8),
      displaySmall:
          text(30, FontWeight.w700).copyWith(height: 1.2, letterSpacing: -.8),
      headlineLarge: text(28, FontWeight.w700),
      headlineMedium:
          text(28, FontWeight.w700).copyWith(height: 1.2, letterSpacing: -.8),
      headlineSmall: text(22, FontWeight.w700),
      titleLarge: text(20, FontWeight.w700),
      titleMedium: text(16, FontWeight.w700),
      titleSmall: text(15, FontWeight.w700).copyWith(height: 1.25),
      bodyLarge: text(16, FontWeight.w400),
      bodyMedium: text(14, FontWeight.w400, muted: true),
      bodySmall: text(12, FontWeight.w400, muted: true),
      labelLarge: text(14, FontWeight.w700),
      labelMedium: text(12, FontWeight.w700),
      labelSmall: text(12, FontWeight.w500, muted: true),
    );
  }
}
