import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';

class MobileScaffold extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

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
              indicatorColor: Color.alphaBlend(
                  AppColors.of(context).onSurface.withValues(alpha: .07),
                  AppColors.of(context).surface),
              surfaceTintColor: Colors.transparent,
              height: AppDimensions.navigationMinHeight +
                  24 * (scale - 1).clamp(0, 2),
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onItemTapped,
              destinations: const [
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
              ],
            ),
          )),
    );
  }
}
