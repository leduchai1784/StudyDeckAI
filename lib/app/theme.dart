import 'package:flutter/material.dart';
import 'design_system/app_colors.dart';
import 'design_system/app_typography.dart';
import 'design_system/app_radius.dart';
import 'design_system/app_icons.dart';
export 'design_system/app_colors.dart';
export 'design_system/app_typography.dart';
export 'design_system/app_spacing.dart';
export 'design_system/app_radius.dart';
export 'design_system/app_icons.dart';

class AppTheme {
  // ============================================================
  // StudyDeck Design System Core Tokens (design-system.md)
  // ============================================================
  static const Color primary =
      AppColors.primary; // Indigo — CTA chính, active state
  static const Color primaryDark = AppColors.primaryDark;
  static const Color primaryContainer = AppColors.primaryContainer;
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryContainer = primary;

  static const Color secondary = Color(0xFF525D83);
  static const Color secondaryContainer = Color(0xFFC8D3FF);
  static const Color onSecondaryContainer = Color(0xFF4F5A80);

  static const Color tertiary = Color(0xFF684000);
  static const Color tertiaryFixedDim = Color(0xFFFFB95F);
  static const Color tertiaryContainer = Color(0xFF885500);

  static const Color background = AppColors.background; // Nền màn hình mặc định
  static const Color surface = Color(0xFFFFFFFF); // Nền card, surface (#FFFFFF)
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF6F2FF);
  static const Color surfaceContainer = Color(0xFFEFEBFF);
  static const Color surfaceContainerHigh = Color(0xFFE9E5FF);
  static const Color surfaceContainerHighest = Color(0xFFE3DFFF);

  static const Color onSurface = AppColors.text;
  static const Color onSurfaceVariant = Color(0xFF6B7280);
  static const Color outline = Color(0xFF9AA0AE);
  static const Color outlineVariant = Color(0xFFE2E2EA);
  static const Color error = Color(0xFFB91C1C);

  // ============================================================
  // StudyDeck Brand Palette (Theo bảng màu chuẩn thiết kế)
  // ============================================================
  static const Color brandPrimary =
      primary; // Nút chính và thanh điều hướng; giữ nguyên logo asset
  static const Color brandPrimaryLight =
      Color(0xFFC7D2FE); // Nền avatar, hover state
  static const Color brandAccent =
      Color(0xFFF59E0B); // Amber — streak, nhắc nhở, huy hiệu AI
  static const Color brandAccentLight =
      Color(0xFFFAEEDA); // Nền pill streak, chip nhắc nhở
  static const Color brandSuccess =
      Color(0xFF10B981); // Đáp án đúng, hoàn thành nhiệm vụ
  static const Color brandError = error; // Đáp án sai, cảnh báo
  static const Color brandTextPrimary =
      onSurface; // Tiêu đề, văn bản quan trọng
  static const Color brandTextSecondary =
      Color(0xFF6B7280); // Mô tả phụ, placeholder
  static const Color brandTextMuted =
      Color(0xFF6B7280); // Caption, timestamp, icon inactive
  static const Color brandBackground = background; // Nền màn hình mặc định
  static const Color brandSurface = Color(0xFFFFFFFF); // Nền card mặc định
  static const Color brandBorder = Color(0xFFE2E2EA); // Viền card 1px mặc định

  // 4 Pastel Tints (design-system.md section 1.2)
  static const Color tintIndigoBg = Color(0xFFEAF2FE);
  static const Color tintIndigoText = Color(0xFF2563EB);
  static const Color tintGreenBg = Color(0xFFE9F7EF);
  static const Color tintGreenText = Color(0xFF166534);
  static const Color tintAmberBg = Color(0xFFFDF1DD);
  static const Color tintAmberText = Color(0xFF92400E);
  static const Color tintPurpleBg = Color(0xFFF3EAFB);
  static const Color tintPurpleText = Color(0xFF7C3AED);
  static const Color chipIndigoBg = primaryContainer;
  static const Color chipIndigoText = primary;

  // Accessible answer/status roles reuse the existing semantic palette.
  static const Color success = tintGreenText;
  static const Color successContainer = tintGreenBg;
  static const Color errorContainer = Color(0xFFFEE2E2);

  // Standard Border Radius Tokens (design-system.md section 3)
  static const double radiusXs = 6.0; // Badge nhỏ, tag
  static const double radiusSm = 8.0; // Nút bấm, icon-chip nhỏ
  static const double radiusMd = 12.0; // Card nội dung, icon-chip lớn
  static const double radiusLg = 14.0; // Card nổi bật, thẻ pastel
  static const double radiusXl = 20.0; // Khung ngoài cùng, modal lớn
  static const double radiusFull = 999.0; // Pill/badge tròn hoàn toàn

  /// Phonetic / IPA text style ensuring complete support for IPA Extension characters
  /// (e.g. /jʌŋ/, /əˈdʒʌst/, /æ/, /θ/, /ʃ/, /ʒ/, etc.) without missing-glyph tofu boxes.
  static TextStyle ipaStyle({
    BuildContext? context,
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: 'BeVietnamPro',
      fontFamilyFallback: const ['Noto Sans', 'Roboto', 'sans-serif'],
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ??
          (context == null
              ? onSurfaceVariant
              : AppColors.of(context).onSurfaceVariant),
      letterSpacing: letterSpacing ?? 0.5,
    );
  }

  static final TextTheme textTheme = AppTypography.light;

  static ThemeData get lightTheme => _build(AppColors.light);
  static ThemeData get darkTheme => _build(AppColors.dark);

  static ThemeData _build(ColorScheme scheme) {
    final primary = scheme.primary;
    final onPrimary = scheme.onPrimary;
    final primaryContainer = scheme.primaryContainer;
    final surface = scheme.surface;
    final onSurface = scheme.onSurface;
    final onSurfaceVariant = scheme.onSurfaceVariant;
    final outlineVariant = scheme.outlineVariant;
    final brandBorder = scheme.outlineVariant;
    final background = scheme.brightness == Brightness.dark
        ? const Color(0xFF101223)
        : AppColors.background;
    final base = ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        brightness: scheme.brightness,
        fontFamily: 'BeVietnamPro',
        scaffoldBackgroundColor: background);
    final type = AppTypography.forScheme(scheme);
    final buttonShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button));
    final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
          Size(AppDimensions.touchTarget, AppDimensions.buttonMinHeight)),
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
      shape: WidgetStatePropertyAll(buttonShape),
      textStyle: WidgetStatePropertyAll(type.labelLarge),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return base.copyWith(
      textTheme: type,
      visualDensity: VisualDensity.standard,
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: buttonStyle.copyWith(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? outlineVariant : primary),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? onSurfaceVariant
                : onPrimary),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(
          style: buttonStyle.copyWith(
              minimumSize: const WidgetStatePropertyAll(
                  Size.square(AppDimensions.touchTarget)))),
      iconButtonTheme: const IconButtonThemeData(
          style: ButtonStyle(
        minimumSize:
            WidgetStatePropertyAll(Size.square(AppDimensions.touchTarget)),
        iconSize: WidgetStatePropertyAll(AppDimensions.iconMedium),
        tapTargetSize: MaterialTapTargetSize.padded,
      )),
      cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              side: BorderSide(color: brandBorder))),
      inputDecorationTheme: InputDecorationTheme(
          constraints:
              const BoxConstraints(minHeight: AppDimensions.inputMinHeight),
          filled: true,
          fillColor: surface,
          contentPadding: const EdgeInsets.all(16),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide: BorderSide(color: brandBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide: BorderSide(color: primary, width: 2))),
      dialogTheme: DialogThemeData(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.hero))),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: surface,
          shape: const RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(AppRadius.hero))),
          clipBehavior: Clip.antiAlias),
      chipTheme: base.chipTheme.copyWith(
          labelStyle: type.labelMedium,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.small))),
      appBarTheme: AppBarTheme(
          backgroundColor: background,
          foregroundColor: onSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: type.titleLarge),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surface,
          indicatorColor: primaryContainer,
          elevation: 0,
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? primary
                  : onSurfaceVariant,
              size: AppDimensions.iconMedium)),
          labelTextStyle: WidgetStateProperty.resolveWith((states) =>
              type.labelMedium!.copyWith(
                  color: states.contains(WidgetState.selected)
                      ? primary
                      : onSurfaceVariant)),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow),
      listTileTheme:
          ListTileThemeData(minVerticalPadding: 12, iconColor: primary),
      dividerTheme: DividerThemeData(color: brandBorder, thickness: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.input))),
      actionIconTheme: ActionIconThemeData(
          backButtonIconBuilder: (_) =>
              const Icon(AppIcons.back, size: AppDimensions.navigationIcon)),
    );
  }
}

/// Logical-pixel component geometry; never multiply these by devicePixelRatio.
abstract final class AppDimensions {
  static const double iconExtraSmall = 16,
      iconSmall = 20,
      iconMedium = 24,
      iconLarge = 28,
      iconExtraLarge = 32;
  static const double navigationIcon = iconLarge;
  static const double iconContainerSmall = 32,
      iconContainerMedium = 40,
      iconContainerLarge = 48,
      iconContainerExtraLarge = 56;
  static const double avatarSmall = 32,
      avatarMedium = 40,
      avatarLarge = 48,
      avatarProfile = 80;
  static const double logo = 32, welcomeLogo = 48;
  static const double touchTarget = 48,
      buttonMinHeight = 52,
      inputMinHeight = 52;
  static const double navigationMinHeight = 80, cardPadding = 16, gridGap = 16;
}

/// Semantic category accents. Foregrounds meet 4.5:1 on their paired tint.
enum LearningArea {
  vocabulary,
  grammar,
  listening,
  reading,
  writing,
  speaking,
  ai;

  Color foregroundFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
          ? foreground
          : switch (this) {
              vocabulary => const Color(0xFF6EE7B7),
              grammar => const Color(0xFFFCD34D),
              listening => const Color(0xFF93C5FD),
              reading => const Color(0xFFC4B5FD),
              writing => const Color(0xFFFDBA74),
              speaking => const Color(0xFFF9A8D4),
              ai => AppColors.of(context).primary,
            };

  Color backgroundFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
          ? background
          : switch (this) {
              vocabulary => const Color(0xFF12382D),
              grammar => const Color(0xFF3B301B),
              listening => const Color(0xFF1A304A),
              reading => const Color(0xFF302443),
              writing => const Color(0xFF402A1C),
              speaking => const Color(0xFF402139),
              ai => AppColors.of(context).primaryContainer,
            };

  Color get foreground => switch (this) {
        vocabulary => AppTheme.tintGreenText,
        grammar => AppTheme.tintAmberText,
        listening => AppTheme.tintIndigoText,
        reading => AppTheme.tintPurpleText,
        writing => const Color(0xFF9A3412),
        speaking => const Color(0xFF9D174D),
        ai => AppTheme.primary,
      };
  Color get background => switch (this) {
        vocabulary => AppTheme.tintGreenBg,
        grammar => AppTheme.tintAmberBg,
        listening => AppTheme.tintIndigoBg,
        reading => AppTheme.tintPurpleBg,
        writing => const Color(0xFFFFF7ED),
        speaking => const Color(0xFFFCE7F3),
        ai => AppTheme.primaryContainer,
      };
}
