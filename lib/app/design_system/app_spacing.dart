import '../../shared/responsive/breakpoints.dart';

abstract final class AppSpacing {
  static const double s4 = 4,
      s8 = 8,
      s12 = 12,
      s16 = 16,
      s20 = 20,
      s24 = 24,
      s32 = 32,
      s40 = 40;
  static const double pageWidth = 960, readingWidth = 640;
  static double pagePadding(double width) =>
      width >= Breakpoints.mobileMax ? s24 : s20;
}

/// Compatibility name used by existing screens; one spacing implementation.
typedef AppSpace = AppSpacing;
