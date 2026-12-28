import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/personal_decks_screen.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const a = 'deck_A';
const b = 'deck_B';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var owner = 'fixture';
  var readingPreviewReads = 0;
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
    // Load the app's actual theme fonts instead of Flutter's test-only Ahem
    // font, as in the existing personal deck 320/390 layout regression.
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://home-resume.invalid',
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
                'time': '10 phút/ngày',
                'practice_priority': 'reading',
              },
              'study_minutes': 10,
            };
          case '/rest/v1/reading_tests':
            readingPreviewReads++;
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

  Future<void> seed() async {
    await FlashcardProgressService().saveCustomDecks([
      UserCustomDeck(id: a, name: 'Deck A', createdAt: DateTime.utc(2026)),
      UserCustomDeck(id: b, name: 'Deck B', createdAt: DateTime.utc(2026)),
    ]);
    final store = UserScopedStorage();
    await store.run(() async {
      await (await store.open()).setString(
          'studydeck_custom_flashcards_v1',
          jsonEncode([
            for (final name in ['A', 'B'])
              for (final i in [1, 2])
                {
                  'id': (name == 'A' ? 100 : 200) + i,
                  'custom_deck_id': name == 'A' ? a : b,
                  'title': 'Card $name$i',
                  'viword': 'Fixture $name$i',
                  'level': 'PERSONAL',
                },
          ]));
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Home resumes actual personal deck from Learning at $width dp',
        (tester) async {
      await tester.runAsync(() async {
        await signIn('personal-resume-$width');
        await seed();
        readingPreviewReads = 0;
      });
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), (_) async => 1);
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), null));

      final router = GoRouter(routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, __, shell) => MobileScaffold(navigationShell: shell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: '/learning',
                builder: (context, _) => Center(
                  child: TextButton(
                    onPressed: () => context.push('/personal-decks'),
                    child: const Text('Bộ thẻ cá nhân'),
                  ),
                ),
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(path: '/ai', builder: (_, __) => const SizedBox()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(path: '/profile', builder: (_, __) => const SizedBox()),
            ]),
          ],
        ),
        ...userRoutes.whereType<GoRoute>().where((route) =>
            const ['/personal-decks', '/personal-decks/detail', '/flashcard-review'].contains(route.path)),
      ]);
      addTearDown(router.dispose);

      Future<void> settle(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 50; i++) {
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

      Future<void> pop() => settle(() async {
            router.pop();
          });

      await settle(() => tester.pumpWidget(MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          )));
      expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
      expect(find.text('Chọn bài'), findsOneWidget);
      expect(find.text('Reading fixture'), findsNothing);
      expect(readingPreviewReads, 0);
      await tap(find.byIcon(Icons.menu_book_outlined));
      await tap(find.text('Bộ thẻ cá nhân'));
      await tap(find.text('Deck A'));
      await tap(find.text('Học bộ này'));
      expect(find.text('Card A1'), findsOneWidget);
      await tap(find.text('Đã nhớ'));
      expect(find.text('Card A2'), findsOneWidget);
      await pop();
      await pop();
      await tap(find.text('Deck B'));
      await tap(find.text('Học bộ này'));
      expect(find.text('Card B1'), findsOneWidget);
      await tap(find.text('Đã nhớ'));
      expect(find.text('Card B2'), findsOneWidget);
      await pop();
      await pop();
      await pop();

      final progress = FlashcardProgressService();
      final before = (await progress.getDeckProgress('PERSONAL'))!.toJson();
      final stats = (await progress.getCardStats('PERSONAL'))
          .map((key, value) => MapEntry(key, value.toJson()));
      await tap(find.byIcon(Icons.home_outlined));
      expect(find.text('Học tiếp'), findsOneWidget);
      expect(find.text('Deck B'), findsOneWidget);
      await tap(find.text('Học tiếp'));
      final screen = tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen));
      expect(screen.personalDeckId, b);
      expect(screen.levelTitle, 'Deck B');
      expect(screen.customWords!.map((word) => word.id), [201, 202]);
      expect(find.text('Card B2'), findsOneWidget);
      expect(find.text('Đang xem 2/2'), findsOneWidget);
      expect(await progress.getPersonalResume(a), 102);
      expect((await progress.getDeckProgress('PERSONAL'))!.toJson(), before);
      expect((await progress.getCardStats('PERSONAL'))
          .map((key, value) => MapEntry(key, value.toJson())), stats);

      // The retained Home snapshot still names B. If its exact deck disappears
      // before the next tap, fall back to the chooser rather than study mixed A.
      await pop();
      expect(find.text('Học tiếp'), findsOneWidget);
      await tester.runAsync(() => progress.deleteCustomDeck(b));
      await tap(find.text('Học tiếp'));
      expect(find.byType(PersonalDecksScreen), findsOneWidget);
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(find.text('Deck B'), findsNothing);
      expect(find.text('Deck A'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
