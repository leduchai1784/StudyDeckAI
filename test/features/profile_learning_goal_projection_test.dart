import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  const career = 'Cơ hội nghề nghiệp & Thăng tiến';

  Future<void> signIn(String owner, {String? goal, int? minutes}) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {},
        'user_metadata': {},
      },
    }));
    final setup = LearnerSetup.instance;
    // Mock the already-hydrated survey state (no provider/DB writes). The
    // production PreferenceService must read it through its owner guard.
    await setup.refresh();
    setup.savedGoal = goal;
    SurveyService().selectAccount(owner, savedStudyMinutes: minutes);
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('user_name', 'Fixture learner');
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Profile current goal matches Home projection $width dark=$dark',
          (tester) async {
        final owner = 'profile-goal-$width-$dark';
        await tester.runAsync(
            () => signIn(owner, goal: career, minutes: 30));
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        Future<GoRouter> mount() async {
          final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          return router;
        }

        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        final router = await mount();
        final preferences = RoadmapPreferencesService();
        final initial = await preferences.load();
        expect(initial.goal, career);
        expect(initial.savedGoal, isNull);
        expect(initial.minutes, 30);
        expect(find.text(career), findsOneWidget);
        expect(find.text('Chưa đặt mục tiêu'), findsNothing);
        expect(find.textContaining('Mục tiêu IELTS: Chưa đặt'), findsNothing);
        expect(find.text('30 phút/ngày'), findsOneWidget);

        await tap(find.byTooltip('Chỉnh sửa mục tiêu'));
        await tap(find.widgetWithText(ChoiceChip, '15 phút'));
        await tap(find.widgetWithText(ChoiceChip, 'Band 6.5'));
        await tap(find.text('Lưu mục tiêu'));
        expect(router.state.uri.path, '/profile');
        expect(find.text(career), findsOneWidget);
        expect(find.text('IELTS:'), findsOneWidget);
        expect(find.text('Band 6.5'), findsOneWidget);
        expect(find.text('15 phút/ngày'), findsOneWidget);
        final after = await preferences.load();
        expect(after.goal, career);
        expect(after.savedGoal, isNull);
        expect(after.minutes, 15);

        final snapshot = tester.widget<ProfileFoundation>(
            find.byType(ProfileFoundation)).data;
        expect(snapshot.withTarget(null).learningGoal, career);
        expect(snapshot.withCompletedDecks(1).learningGoal, career);
        expect(snapshot.withQuizHistory([], unavailable: true).learningGoal,
            career);

        // Explicit roadmap override wins the same survey fallback.
        await preferences.save(
          goal: 'Luyện thi IELTS',
          minutes: 15,
          skills: {},
        );
        await tester.pumpAndSettle();
        expect(find.text(career), findsNothing);
        expect(find.text('Luyện thi IELTS'), findsOneWidget);
        await tap(find.byTooltip('Chỉnh sửa mục tiêu'));
        await tap(find.text('Bỏ mục tiêu IELTS'));
        await tap(find.text('Lưu mục tiêu'));
        expect(find.text('Luyện thi IELTS'), findsOneWidget);
        expect(find.text('Mục tiêu IELTS: Chưa đặt'), findsOneWidget);
        expect(find.text('Band 6.5'), findsNothing);

        // Persistent Profile must stop publishing the previous owner.
        await tester.runAsync(() => signIn('$owner-other'));
        await tester.pumpAndSettle();
        expect(find.text('Luyện thi IELTS'), findsNothing);
        expect(find.text(career), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await mount();
        expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
        expect(find.text('Chưa chọn thời lượng'), findsOneWidget);
        expect(find.text('Luyện thi IELTS'), findsNothing);
        expect(find.text(career), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
