import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';

class MobileScaffold extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  static const _destinations = <NavigationDestination>[
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: 'Trang chủ',
    ),
    NavigationDestination(
      icon: Icon(Icons.menu_book_outlined),
      selectedIcon: Icon(Icons.menu_book),
      label: 'Học tập',
    ),
    NavigationDestination(
      icon: Icon(Icons.psychology_outlined,
          size: AppDimensions.iconMedium),
      selectedIcon:
          Icon(Icons.psychology, size: AppDimensions.iconMedium),
      label: 'AI',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: 'Cá nhân',
    ),
  ];

  const MobileScaffold({
    super.key,
    required this.navigationShell,
  });

  void _onItemTapped(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == 0 || index == navigationShell.currentIndex,
    );
  }

  // Flutter's Material NavigationBar caps label scaling at 1.3, but its
  // default padding only reserves vertical space. At 320dp the full
  // Vietnamese Home label consumes the entire 80dp destination. Fit only
  // the navigation labels (not the user's content text or touch targets).
  WidgetStateProperty<TextStyle?>? _fittedLabels(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.labelMedium!;
    final fontSize = base.fontSize!;
    final safeWidth = MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final availableWidth = safeWidth / _destinations.length - 8;
    if (availableWidth <= 1) return null;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      maxLines: 1,
    );
    var widest = 0.0;
    for (final destination in _destinations) {
      painter.text = TextSpan(text: destination.label, style: base);
      painter.layout();
      if (painter.width > widest) widest = painter.width;
    }
    painter.dispose();
    if (widest <= availableWidth) return null;
    // Leave a little room for paragraph rounding. The visible label is
    // still larger than its 100% size on supported 320dp layouts.
    final fittedSize = fontSize * (availableWidth - 1) / widest;
    final labelTheme = NavigationBarTheme.of(context).labelTextStyle;
    return WidgetStateProperty.resolveWith((states) =>
        (labelTheme?.resolve(states) ?? base).copyWith(fontSize: fittedSize));
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return BackButtonListener(
      onBackButtonPressed: () async {
        // Handle root tabs before the router replays an older branch location.
        // A detail route still delegates to its own Navigator/back handler.
        final path = GoRouter.of(context)
            .routerDelegate
            .currentConfiguration
            .last
            .matchedLocation;
        if (navigationShell.currentIndex != 0 &&
            const {'/learning', '/ai', '/profile'}.contains(path)) {
          navigationShell.goBranch(0, initialLocation: true);
          return true;
        }
        return false;
      },
      child: PopScope(
          canPop: navigationShell.currentIndex == 0,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && navigationShell.currentIndex != 0) {
              navigationShell.goBranch(0, initialLocation: true);
            }
          },
          child: Scaffold(
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
              backgroundColor: AppColors.of(context).surface,
              indicatorColor: AppColors.of(context).primaryContainer,
              surfaceTintColor: Colors.transparent,
              labelPadding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              labelTextStyle: _fittedLabels(context),
              height: AppDimensions.navigationMinHeight +
                  24 * (scale - 1).clamp(0, 2),
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onItemTapped,
              destinations: _destinations,
            ),
          )),
    );
  }
}
