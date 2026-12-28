import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/notifications/screens/study_reminder_screen.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_study_reminder_platform.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://reminder-fixture.invalid',
      publishableKey: 'fixture',
      httpClient: MockClient((_) async => http.Response('[]', 200)),
    );
  });

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('Settings reminder route opens, remains passive and returns',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      UserScope.instance.selectForTesting('reminder-route-fixture');
      final platform = FakeStudyReminderPlatform()
        ..failNextStatus = true
        ..install();
      addTearDown(platform.uninstall);
      final router = GoRouter(initialLocation: '/settings', routes: userRoutes);
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      final entry = find.text('Nhắc nhở học tập');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/settings/reminders');
      expect(find.byType(StudyReminderScreen), findsOneWidget);
      expect(find.text('Đang tắt'), findsOneWidget);
      expect(platform.count('requestPermission'), 0);
      expect(platform.count('enable'), 0);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(StudyReminderScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(platform.count('requestPermission'), 0);
      expect(tester.takeException(), isNull);
    } finally {
      // Flutter verifies debug globals before registered test teardown runs.
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Settings Android reminder $width dark=$dark at 150%',
          (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          UserScope.instance.selectForTesting('route-$width-$dark');
          final platform = FakeStudyReminderPlatform()..install();
          addTearDown(platform.uninstall);
          final router = GoRouter(initialLocation: '/settings', routes: userRoutes);
          addTearDown(router.dispose);
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(ProviderScope(
            child: MaterialApp.router(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
            ),
          ));
          await tester.pumpAndSettle();
          final toggle = find.byType(Switch);
          final time = find.text('Giờ nhắc mỗi ngày');
          expect(platform.count('requestPermission'), 0);
          expect(tester.widget<Switch>(toggle).value, isFalse);
          expect(time, findsNothing);
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(platform.count('requestPermission'), 1);
          expect(platform.count('enable'), 0);
          expect(time, findsNothing);
          expect(find.textContaining('Chưa bật được'), findsOneWidget);
          platform.grantOnRequest = true;
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(platform.lastEnabledMinute, 19 * 60);
          expect(tester.widget<Switch>(toggle).value, isTrue);
          await tester.ensureVisible(time);
          await tester.tap(time);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/settings/reminders');
          expect(find.text('Đã đặt · 19:00'), findsOneWidget);
          await tester.tap(find.byTooltip('Quay lại'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(toggle);
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(platform.count('disable'), 1);
          expect(platform.minuteOfDay, isNull);
          expect(time, findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }

  testWidgets('Settings reminder on unsupported platform explains limitation',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      UserScope.instance.selectForTesting('unsupported-route-fixture');
      final platform = FakeStudyReminderPlatform()..install();
      addTearDown(platform.uninstall);
      final router = GoRouter(initialLocation: '/settings', routes: userRoutes);
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Chỉ Android'), findsOneWidget);
      final entry = find.text('Nhắc nhở học tập');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/settings/reminders');
      expect(find.byType(StudyReminderScreen), findsOneWidget);
      expect(find.text('Chỉ hỗ trợ trên Android'), findsOneWidget);
      expect(find.text('Bật nhắc nhở'), findsNothing);
      expect(platform.calls, isEmpty);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
