import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/widgets/learning_goal_sheet.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';

class _Store extends InMemorySharedPreferencesStore {
  _Store() : super.empty();
  final release = Completer<bool>();
  int writes = 0;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    writes++;
    if (!await release.future) return false;
    return super.setValue(type, key, value);
  }
}

void main() {
  testWidgets('Back closes the goal sheet before the Profile tab', (t) async {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferences.setMockInitialValues({});
    final store = _Store();
    SharedPreferencesStorePlatform.instance = store;
    UserScope.instance.selectForTesting('back-fixture');
    addTearDown(() {
      UserScope.instance.selectForTesting(null);
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = original;
    });
    final router = GoRouter(initialLocation: '/profile', routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => MobileScaffold(navigationShell: shell),
        branches: [
          for (final path in ['/', '/learning', '/ai', '/profile'])
            StatefulShellBranch(routes: [
              GoRoute(
                  path: path,
                  builder: (context, _) => Scaffold(
                        body: Center(
                            child: TextButton(
                                onPressed: () => showLearningGoalSheet(context),
                                child: Text(path))),
                      ))
            ]),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await t.ensureVisible(finder);
      await t.pumpAndSettle();
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    await tap('/profile');
    await tap('15 phút');
    await t.binding.handlePopRoute();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/profile');
    expect(find.text('Lưu mục tiêu'), findsNothing);
    expect(store.writes, 0);
    await tap('/profile');
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '15 phút'))
            .selected,
        isFalse);
    await tap('10 phút');
    await tap('Lưu mục tiêu');
    expect(store.writes, 1);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Đang lưu…'), findsOneWidget);
    store.release.complete(true);
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/profile');
    expect(find.text('Đang lưu…'), findsNothing);
    expect(store.writes, 1);
  });
}
