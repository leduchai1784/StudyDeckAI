import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RoadmapFixture extends MaterialProgressRepository {
  _RoadmapFixture() : super(loadIpa: false);

  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
        modules: [],
        dueCards: 0,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var owner = 'fixture';
  String? surveyGoal;
  Map<String, dynamic> user() => {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'fixture@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
        'user_metadata': {'full_name': 'Fixture Learner'},
      };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://roadmap.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        Object? body = [];
        switch (request.url.path) {
          case '/auth/v1/user':
            body = user();
          case '/rest/v1/rpc/get_learner_setup':
            body = {
              'user_id': owner,
              'terms_version': 1,
              'privacy_policy_version': 1,
              'terms_accepted_at': '2026-01-01T00:00:00Z',
              'privacy_accepted_at': '2026-01-01T00:00:00Z',
              'age_declaration': LearnerSetup.ageDeclaration,
              'age_declaration_at': '2026-01-01T00:00:00Z',
              'onboarding_completed_at': '2026-01-01T00:00:00Z',
              'responses': {
                if (surveyGoal != null) 'goal': surveyGoal,
                'time': '10 phút/ngày',
                'practice_priority': 'reading',
              },
              'study_minutes': 10,
            };
          case '/rest/v1/reading_tests':
            body = [
              {
                'id': 'reading-fixture',
                'title': 'Reading fixture',
                'book_series': 15,
                'test_number': 1,
                'total_questions': 40,
              },
            ];
          case '/rest/v1/listening_tests':
            body = [
              {
                'id': 'listening-fixture',
                'title': 'Listening fixture',
                'book_series': 15,
                'duration_minutes': 30,
                'total_questions': 40,
                'is_published': true,
              },
            ];
        }
        return http.Response(
          jsonEncode(body),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String next) async {
    owner = next;
    final expiration =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'sub': owner, 'exp': expiration})),
    );
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': expiration,
        'user': user(),
      }),
    );
    await LearnerSetup.instance.refresh();
  }

  for (final width in [320.0, 390.0]) {
    for (final (name, historical, prior) in <(String, String?, String?)>[
      ('international', 'Luyện thi chứng chỉ quốc tế', null),
      ('communication', 'Giao tiếp hàng ngày trôi chảy', null),
      ('unknown', null, null),
      ('saved', 'Luyện thi chứng chỉ quốc tế', 'Xây nền tảng'),
    ]) {
    testWidgets(
      'Home preserves $name goal in time/skill-only plan edit at $width dp',
      (tester) async {
        surveyGoal = historical;
        await tester.runAsync(() async {
          await signIn('owner-$width-$name');
          if (prior != null) {
            await RoadmapPreferencesService().save(
                goal: prior, minutes: 10, skills: {'reading'});
          }
        });
        final expectedGoal = prior ?? historical;
        final profileGoal = prior ??
            (historical == 'Giao tiếp hàng ngày trôi chảy'
                ? 'Giao tiếp'
                : historical);
        expect(SurveyService().studyMinutes, 10);
        expect(SurveyService().practicePriority, PracticePriority.reading);
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Same persistent IndexedStack and navigation widget as production.
        // Only profile repository data is replaced with a local fixture.
        final router = GoRouter(
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, __, shell) => MobileScaffold(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/learning',
                      builder: (_, __) => const SizedBox(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/ai', builder: (_, __) => const SizedBox()),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/profile',
                      builder: (context, _) => Center(
                        child: TextButton(
                          onPressed: () => context.push('/profile/roadmap'),
                          child: const Text('Lộ trình & học liệu'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              path: '/profile/roadmap',
              builder: (_, __) =>
                  MaterialRoadmapScreen(repository: _RoadmapFixture()),
            ),
          ],
        );
        addTearDown(router.dispose);

        Future<void> settle(Future<void> Function() action) async {
          // Start the action in the real async zone so the Supabase JSON
          // decoder can deliver its isolate result before fake time advances.
          await tester.runAsync(() async {
            await action();
            for (var i = 0; i < 60; i++) {
              await tester.pump(const Duration(milliseconds: 50));
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
          });
          await tester.pumpAndSettle();
        }

        Future<void> tap(Finder finder) async {
          await settle(() async {
            await tester.ensureVisible(finder);
            await tester.tap(finder);
          });
        }

        String visibleText() => tester.widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data).whereType<String>().join(' | ');

        await settle(() => tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ));
        expect(find.textContaining('10 phút/ngày'), findsOneWidget, reason: visibleText());
        expect(find.text('0/10 phút'), findsOneWidget);
        expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
        expect(find.text('Chọn bài'), findsOneWidget);
        expect(find.text('Reading fixture'), findsNothing);
        String? homeGoal() =>
            tester.widget<HomeFoundation>(find.byType(HomeFoundation)).data.goal;
        expect(homeGoal(), expectedGoal);
        await tap(find.byIcon(Icons.person_outline));
        await tap(find.text('Lộ trình & học liệu'));
        expect(find.text('10 phút/ngày · Đọc'), findsOneWidget);
        expect(find.text(profileGoal ?? 'Chưa thiết lập lộ trình cá nhân'),
            findsOneWidget);
        await tap(find.byTooltip('Chỉnh kế hoạch'));
        for (final g in RoadmapPreferencesService.goals) {
          expect(
              tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, g))
                  .selected,
              g == profileGoal);
        }
        await tap(find.widgetWithText(ChoiceChip, '30'));
        await tap(find.widgetWithText(FilterChip, 'Đọc'));
        await tap(find.widgetWithText(FilterChip, 'Nghe'));
        await tap(find.text('Lưu kế hoạch'));
        expect(find.text('30 phút/ngày · Nghe'), findsOneWidget);
        expect(find.text(profileGoal ?? 'Chưa thiết lập lộ trình cá nhân'),
            findsOneWidget);
        await tester.runAsync(() async {
          final updated = await RoadmapPreferencesService().load();
          expect(updated.goal, expectedGoal);
          expect(updated.savedGoal, prior);
          expect(updated.surveyGoal, historical);
          final storage = UserScopedStorage();
          expect(await storage.run(() async =>
              (await storage.open()).getString('roadmap.goal')), prior);
        });
        await settle(() async { router.pop(); });
        await tap(find.byIcon(Icons.home_outlined));
        expect(find.textContaining('30 phút/ngày'), findsOneWidget, reason: visibleText());
        expect(find.textContaining('10 phút/ngày'), findsNothing);
        expect(find.text('0/30 phút'), findsOneWidget);
        expect(find.text('0/10 phút'), findsNothing);
        expect(find.text('Luyện nghe StudyDeck · 40 câu · Bản đọc máy'), findsNothing);
        expect(find.text('Chọn bài'), findsOneWidget);
        expect(find.text('Listening fixture'), findsNothing);
        expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
        expect(find.text('Reading fixture'), findsNothing);
        expect(homeGoal(), expectedGoal);
        // Only an explicit tap on a new supported goal may override a
        // broader historical goal. Do not treat "international" as IELTS.
        if (name == 'international') {
          await tap(find.byIcon(Icons.person_outline));
          await tap(find.text('Lộ trình & học liệu'));
          await tap(find.byTooltip('Chỉnh kế hoạch'));
          await tap(find.widgetWithText(ChoiceChip, 'Luyện thi IELTS'));
          await tap(find.text('Lưu kế hoạch'));
          expect(find.text('Luyện thi IELTS'), findsOneWidget);
          await tester.runAsync(() async {
            expect((await RoadmapPreferencesService().load()).savedGoal,
                'Luyện thi IELTS');
          });
          await settle(() async { router.pop(); });
          await tap(find.byIcon(Icons.home_outlined));
          expect(homeGoal(), 'Luyện thi IELTS');
          await tester.runAsync(() async {
            expect((await RoadmapPreferencesService().load()).surveyGoal,
                historical);
          });
        }
        expect(SurveyService().studyMinutes, 10);
        expect(SurveyService().practicePriority, PracticePriority.reading);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
    }
  }
}
