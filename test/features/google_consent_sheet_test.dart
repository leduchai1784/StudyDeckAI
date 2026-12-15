import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/features/auth/login/screens/login_screen.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'https://layout.invalid',
        publishableKey: 'test-public',
        debug: false,
        httpClient: MockClient((_) async => http.Response('[]', 200)));
  });
  tearDownAll(() => Supabase.instance.dispose());
  for (final dark in [false, true]) {
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(800, 1000)
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('Google consent $dark $size scale $scale', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final router = GoRouter(initialLocation: '/login', routes: [
            GoRoute(path: '/', builder: (_, __) => const Scaffold()),
            GoRoute(
                path: '/login',
                pageBuilder: (_, __) =>
                    const LoginSheetPage(entry: AuthEntryPoint.welcomeLogin)),
          ]);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
              routerConfig: router,
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!)));
          await tester.pumpAndSettle();
          expect(find.text('Bắt đầu hành trình học tập'), findsOneWidget);
          expect(find.byIcon(Icons.verified_user_outlined), findsOneWidget);
          expect(find.byType(Checkbox), findsNWidgets(2));
          final button =
              find.widgetWithText(OutlinedButton, 'Tiếp tục với Google');
          expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
          for (final checkbox in [
            find.byType(Checkbox).first,
            find.byType(Checkbox).last
          ]) {
            expect(tester.widget<Checkbox>(checkbox).value, isFalse);
            expect(tester.getSize(checkbox).shortestSide,
                greaterThanOrEqualTo(48));
            await tester.ensureVisible(checkbox);
            await tester.tap(checkbox);
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(button);
          expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
          expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
          final sheetRect = tester.getRect(find.byType(BottomSheet));
          expect(tester.getRect(button).width,
              closeTo(sheetRect.width.clamp(0, 520) - 48, 1));
          expect(find.text('Xác thực an toàn qua Google'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
