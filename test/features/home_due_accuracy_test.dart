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
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const statsKey = 'studydeck_card_stats_v1_A1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var owner = 'fixture';
  final requests = <String>[];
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
      url: 'https://home-due.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        requests.add(request.url.path);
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

  for (final (width, expected) in [(320.0, 0), (390.0, 2)]) {
    testWidgets('Home strict local schedule retry at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        await signIn('due-fixture-${width.toInt()}');
        final storage = UserScopedStorage();
        await storage.run(() async =>
            (await storage.open()).setString(statsKey, 'not valid JSON'));
        requests.clear();
      });

      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(
          path: '/flashcard-review',
          builder: (_, state) => Scaffold(
            body: Text('Review ${(state.extra as Map)['level']}'),
          ),
        ),
      ]);
      addTearDown(router.dispose);

      Future<void> settle(Future<void> Function() action) async {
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

      int? due() =>
          tester.widget<HomeFoundation>(find.byType(HomeFoundation)).data.dueCount;

      await settle(() => tester.pumpWidget(MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          )));
      expect(due(), isNull);
      expect(find.text('Chưa đọc được lịch ôn'), findsOneWidget);
      expect(find.text('Chưa có thẻ đến hạn'), findsNothing);
      expect(find.text('Reading fixture'), findsOneWidget);
      expect(find.text('Ôn ngay'), findsNothing);
      // Reading the saved schedule must not repair or erase corrupted data.
      await tester.runAsync(() async {
        final storage = UserScopedStorage();
        expect(await storage.run(() async =>
            (await storage.open()).getString(statsKey)), 'not valid JSON');
        if (expected == 0) {
          await storage.run(() async =>
              (await storage.open()).setString(statsKey, '{}'));
        } else {
          await FlashcardProgressService().saveCardStats('A1', {
            for (final id in [11, 12])
              id: CardLearningStat(wordId: id, deckId: 'A1', incorrectCount: 1),
          });
        }
      });
      await tap(find.text('Chưa đọc được lịch ôn'));
      expect(due(), expected);
      expect(find.text('Chưa đọc được lịch ôn'), findsNothing);
      if (expected == 0) {
        expect(find.text('Chưa có thẻ đến hạn'), findsOneWidget);
        expect(find.text('Reading fixture'), findsOneWidget);
      } else {
        expect(find.textContaining('2 thẻ đến hạn đã lưu'), findsOneWidget);
        expect(find.textContaining('kiểm tra thẻ nào có thể ôn'), findsOneWidget);
        expect(find.text('Ôn ngay'), findsOneWidget);
      }
      // Home may read the suggested Reading metadata. It must not eagerly
      // download vocabulary catalogs or look up topic approvals.
      expect(requests.where((path) =>
          const ['/rest/v1/courses', '/rest/v1/lessons', '/rest/v1/vocabulary',
            '/rest/v1/rpc/get_catalog_lessons'].contains(path)), isEmpty);

      if (expected > 0) {
        await tap(find.text('Ôn ngay'));
        expect(find.text('Review SM2_REVIEW'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
