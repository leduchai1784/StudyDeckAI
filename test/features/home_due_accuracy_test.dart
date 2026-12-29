import 'dart:async';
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
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/user_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const statsKey = 'studydeck_card_stats_v1_A1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var owner = 'fixture';
  var practicePriority = 'reading';
  final requests = <String>[];
  Completer<void>? authGate, authEntered, recommendationGate;
  var profileUnavailable = false;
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
            if (request.method == 'PUT') {
              final payload = jsonDecode(request.body) as Map<String, dynamic>;
              body = {...user(), 'user_metadata': payload['data']};
            } else {
              body = user();
              final gate = authGate;
              if (gate != null) {
                final entered = authEntered;
                if (entered != null && !entered.isCompleted) entered.complete();
                await gate.future;
              }
            }
          case '/rest/v1/users':
            if (profileUnavailable) {
              return http.Response('{}', 503, request: request);
            }
            body = {
              'id': owner,
              'full_name': 'Older DB name',
              'avatar_url': '',
            };
          case '/rest/v1/rpc/sync_learner_profile':
            body = null;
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
                'practice_priority': practicePriority,
              },
              'study_minutes': 10,
            };
          case '/rest/v1/courses':
            await recommendationGate?.future;
            body = [];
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

  test('remote profile read cannot hold the owner local queue', () async {
    await signIn('profile-queue-fixture');
    final gate = Completer<void>();
    authGate = gate;
    authEntered = Completer<void>();
    final service = UserService();
    final pending = service.getUserInfo();
    await authEntered!.future.timeout(const Duration(seconds: 2));
    try {
      final presentation = await service
          .localPresentation()
          .timeout(const Duration(seconds: 1));
      expect(presentation['user_name'], 'Fixture Learner');
      final storage = UserScopedStorage();
      await storage
          .run(() async => (await storage.open()).setString('queue-test', 'ok'))
          .timeout(const Duration(seconds: 1));
    } finally {
      authGate = null;
      authEntered = null;
      gate.complete();
      await pending;
    }
  });

  test('unavailable profile read falls back without retry backoff', () async {
    await signIn('profile-unavailable');
    requests.clear();
    profileUnavailable = true;
    try {
      final service = UserService();
      final result = await service.getUserInfo();
      expect(result['success'], isFalse);
      expect(requests.where((path) => path == '/rest/v1/users'), hasLength(1));
      final presentation = await service.localPresentation();
      expect(presentation['user_name'], 'Fixture Learner');
    } finally {
      profileUnavailable = false;
    }
  });

  test('late profile read after account switch cannot update old cache',
      () async {
    await signIn('profile-stale-a');
    final storage = UserScopedStorage();
    final gate = Completer<void>();
    authGate = gate;
    authEntered = Completer<void>();
    final pending = UserService().getUserInfo();
    await authEntered!.future.timeout(const Duration(seconds: 2));
    authGate = null;
    authEntered = null;
    try {
      await signIn('profile-stale-b');
      gate.complete();
      final result = await pending;
      expect(result['success'], isFalse);
      final newStorage = UserScopedStorage();
      expect(await newStorage.run(() async => (await newStorage.open())
          .getString('profile_cache_user_id')), isNull);
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storage.namespace!);
      expect(raw ?? '', isNot(contains('profile_cache_user_id')));
    } finally {
      if (!gate.isCompleted) gate.complete();
      await pending;
    }
  });

  test('late same-account profile read cannot overwrite a successful edit',
      () async {
    await signIn('profile-edit-race');
    final gate = Completer<void>();
    authGate = gate;
    authEntered = Completer<void>();
    final pending = UserService().getUserInfo();
    await authEntered!.future.timeout(const Duration(seconds: 2));
    authGate = null;
    authEntered = null;
    try {
      final editor = UserService();
      final saved = await editor.updateUserInfo(
        firstname: 'Saved',
        lastname: 'Learner',
      );
      expect(saved['success'], isTrue);
      final avatar = base64Encode([1, 2, 3]);
      expect((await editor.updateAvatar(base64Avatar: avatar))['success'],
          isTrue);
      gate.complete();
      final old = await pending;
      expect(old['success'], isFalse);
      expect(old['message'], 'Hồ sơ vừa thay đổi. Vui lòng tải lại.');
      final cached = await editor.cachedPresentation();
      expect(cached['user_name'], 'Saved Learner');
      expect(cached['user_avatar'], avatar);
      final home = await editor.localPresentation();
      expect(home['user_name'], 'Saved Learner');
      expect(home['user_avatar'], avatar);
    } finally {
      if (!gate.isCompleted) gate.complete();
      await pending;
    }
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Home is usable before recommendation at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final gate = Completer<void>();
      await tester.runAsync(() async {
        // Reading now opens local practice; use a genuinely remote Grammar
        // lookup to preserve this test's pending-catalog behavior.
        practicePriority = 'grammar';
        CloudLearningCatalog.instance.clearCache();
        await signIn('home-pending-${width.toInt()}');
        requests.clear();
        recommendationGate = gate;
      });
      addTearDown(() {
        recommendationGate = null;
        practicePriority = 'reading';
        CloudLearningCatalog.instance.clearCache();
        if (!gate.isCompleted) gate.complete();
      });
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(
          path: '/learning',
          builder: (_, __) => const Scaffold(body: Text('Learning catalog')),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (requests.contains('/rest/v1/courses') &&
              find.byType(HomeFoundation).evaluate().isNotEmpty) {
            break;
          }
        }
      });
      expect(requests, contains('/rest/v1/courses'));
      expect(requests, isNot(contains('/rest/v1/reading_tests')));
      expect(gate.isCompleted, isFalse);
      expect(find.byType(HomeFoundation), findsOneWidget);
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.suggestionLoading, isTrue);
      expect(home.data.reviewState, HomeReviewState.loading);
      expect(home.data.reviewRecommendation, isNull);
      expect(home.data.roadmap.studyTime.goalMinutes, 10);
      expect(find.textContaining('Đang tìm bài phù hợp'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^Chào buổi (sáng|chiều|tối), Learner!$')),
        findsOneWidget,
      );
      expect(find.text('Kiểm tra đầu vào'), findsOneWidget);
      expect(find.text('Khám phá học liệu'), findsNothing);
      expect(find.text('Không gian AI'), findsNothing);
      expect(find.text('0/10 phút'), findsOneWidget);
      expect(requests, isNot(contains('/auth/v1/user')));
      expect(requests, isNot(contains('/rest/v1/users')));
      final choose = find.text('Chọn bài');
      // UserScope renews its session-expiry timer on the actual tap. Use the
      // same real clock as the test's sign-in and production service reads.
      await tester.runAsync(() async {
        await tester.ensureVisible(choose);
        await tester.tap(choose);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Learning catalog'), findsOneWidget);
      await tester.runAsync(() async {
        gate.complete();
        recommendationGate = null;
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Learning catalog'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }


  for (final (width, mixed) in [(320.0, false), (390.0, true)]) {
    testWidgets('retired sample-only due records cannot trigger Home review at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const archivedId = 2100000001;
      const ambiguousId = 2100000002;
      late Map<int, Map<String, dynamic>> archivedBefore;
      var rawCount = 0;
      await tester.runAsync(() async {
        await signIn('archive-due-${width.toInt()}');
        final progress = FlashcardProgressService();
        await progress.saveDeckProgress(UserDeckProgress(
          deckId: 'SAMPLE_LIBRARY',
          totalCards: 4,
          completedCards: 4,
          status: DeckStatus.completed,
        ));
        await progress.saveCardStats('SAMPLE_LIBRARY', {
          for (final id in [archivedId, ambiguousId])
            id: CardLearningStat(wordId: id, deckId: 'SAMPLE_LIBRARY',
                incorrectCount: 1),
        });
        if (mixed) {
          await progress.saveCardStats('A1', {
            for (final id in [11, ambiguousId])
              id: CardLearningStat(wordId: id, deckId: 'A1',
                  incorrectCount: 1),
          });
          await progress.addCustomWord(title: 'Fixture private word',
              viword: 'Từ riêng trong kiểm thử');
          final personalId = (await progress.getCustomWords()).single.id;
          await progress.saveCardStats('PERSONAL', {
            personalId: CardLearningStat(wordId: personalId,
                deckId: 'PERSONAL', incorrectCount: 1),
          });
        }
        archivedBefore = (await progress.getCardStats('SAMPLE_LIBRARY'))
            .map((id, stat) => MapEntry(id, stat.toJson()));
        rawCount = (await progress.getGlobalDueFlashcardsSummary(strict: true))
            .totalDueCount;
      });
      expect(rawCount, mixed ? 4 : 2);

      Object? launch;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/learning', builder: (_, __) =>
            const Scaffold(body: Text('Learning catalog'))),
        GoRoute(path: '/flashcard-review', builder: (_, state) {
          launch = state.extra;
          return const Scaffold(body: Text('Fixture current review'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp.router(
            theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            )));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.dueCount, mixed ? 3 : 0);
      expect(find.text('Ôn ngay'), mixed ? findsOneWidget : findsNothing);
      final button = mixed
          ? find.text('Ôn ngay')
          : find.text(home.data.firstLesson == null ? 'Chọn bài' : 'Tự chọn bài');
      await tester.runAsync(() async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      if (mixed) {
        expect(find.text('Fixture current review'), findsOneWidget);
        expect((launch as Map)['level'], 'SM2_REVIEW');
      } else {
        expect(find.text('Learning catalog'), findsOneWidget);
        expect(launch, isNull);
      }
      await tester.runAsync(() async {
        final progress = FlashcardProgressService();
        expect((await progress.getCardStats('SAMPLE_LIBRARY'))
            .map((id, stat) => MapEntry(id, stat.toJson())), archivedBefore);
        expect((await progress.getGlobalDueFlashcardsSummary(strict: true))
            .totalDueCount, rawCount);
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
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
      expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
      expect(find.text('Chọn bài'), findsOneWidget);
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
      final requestsBeforeRetry = requests.length;
      await tap(find.text('Chưa đọc được lịch ôn'));
      expect(due(), expected);
      final reviewedHome = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      // Positive saved due takes the primary action, so the optional review
      // is intentionally deferred, not a failed or empty history check.
      expect(reviewedHome.data.reviewState.name,
          expected > 0 ? 'deferred' : HomeReviewState.unavailable.name);
      expect(reviewedHome.data.reviewRecommendation, isNull);
      if (expected > 0) {
        expect(find.text('Ưu tiên học tiếp hoặc ôn thẻ đến hạn trước.'),
            findsOneWidget);
        expect(find.text('Chưa kiểm tra được bài cần ôn. Không có dữ liệu lỗi cụ thể.'),
            findsNothing);
      }
      expect(find.text('Chưa đọc được lịch ôn'), findsNothing);
      if (expected == 0) {
        expect(find.text('Chưa có thẻ đến hạn'), findsOneWidget);
        expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
      expect(find.text('Chọn bài'), findsOneWidget);
      } else {
        expect(find.textContaining('2 thẻ đến hạn đã lưu'), findsOneWidget);
        expect(find.textContaining('kiểm tra thẻ nào có thể ôn'), findsOneWidget);
        expect(find.text('Ôn ngay'), findsOneWidget);
      }
      // Preview Reading must never become a playable fallback. A normal
      // published catalog lookup may occur without due cards, but a positive
      // saved schedule must suppress that optional lookup on refresh.
      expect(requests, isNot(contains('/rest/v1/reading_tests')));
      if (expected > 0) {
        expect(requests.skip(requestsBeforeRetry).where((path) =>
            const ['/rest/v1/courses', '/rest/v1/lessons', '/rest/v1/vocabulary',
              '/rest/v1/rpc/get_catalog_lessons'].contains(path)), isEmpty);
      }

      if (expected > 0) {
        await tap(find.text('Ôn ngay'));
        expect(find.text('Review SM2_REVIEW'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final (width, hasRealDeck) in [(320.0, false), (390.0, true)]) {
    testWidgets('archived sample progress cannot become Home resume at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Map<String, dynamic> archiveBefore;
      await tester.runAsync(() async {
        await signIn('archived-home-${width.toInt()}');
        final progress = FlashcardProgressService();
        if (hasRealDeck) {
          await progress.saveDeckProgress(UserDeckProgress(
            deckId: 'A1',
            totalCards: 30,
            completedCards: 1,
            status: DeckStatus.inProgress,
            lastStudiedIndex: 1,
            lastStudiedAt: DateTime(2026, 12, 1),
          ));
        }
        await progress.saveDeckProgress(UserDeckProgress(
          deckId: 'SAMPLE_LIBRARY',
          totalCards: 4,
          completedCards: 2,
          status: DeckStatus.inProgress,
          lastStudiedIndex: 2,
          lastStudiedAt: DateTime(2026, 12, 28),
        ));
        archiveBefore = (await progress.getDeckProgress('SAMPLE_LIBRARY'))!.toJson();
      });

      Object? launch;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/learning', builder: (_, __) =>
            const Scaffold(body: Text('Learning catalog'))),
        GoRoute(path: '/flashcard-review', builder: (_, state) {
          launch = state.extra;
          return const Scaffold(body: Text('Fixture resumed deck'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp.router(
            theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            )));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.continuingDeck, hasRealDeck ? 'A1' : isNull);
      expect(find.text('Bộ SAMPLE_LIBRARY'), findsNothing);
      expect(find.text('Học tiếp'), hasRealDeck ? findsOneWidget : findsNothing);
      final button = hasRealDeck
          ? find.text('Học tiếp')
          : find.text(home.data.firstLesson == null ? 'Chọn bài' : 'Tự chọn bài');
      await tester.runAsync(() async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      if (hasRealDeck) {
        expect(find.text('Fixture resumed deck'), findsOneWidget);
        expect((launch as Map)['level'], 'A1');
        expect((launch as Map)['startIndex'], 1);
      } else {
        expect(find.text('Learning catalog'), findsOneWidget);
        expect(launch, isNull);
      }
      await tester.runAsync(() async {
        expect((await FlashcardProgressService()
            .getDeckProgress('SAMPLE_LIBRARY'))!.toJson(), archiveBefore);
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

}
)), findsOneWidget);
      expect(find.text('Kiểm tra đầu vào'), findsOneWidget);
      expect(find.text('Khám phá học liệu'), findsNothing);
      expect(find.text('Không gian AI'), findsNothing);
      expect(find.text('0/10 phút'), findsOneWidget);
      expect(requests, isNot(contains('/auth/v1/user')));
      expect(requests, isNot(contains('/rest/v1/users')));
      final choose = find.text('Chọn bài');
      // UserScope renews its session-expiry timer on the actual tap. Use the
      // same real clock as the test's sign-in and production service reads.
      await tester.runAsync(() async {
        await tester.ensureVisible(choose);
        await tester.tap(choose);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Learning catalog'), findsOneWidget);
      await tester.runAsync(() async {
        gate.complete();
        recommendationGate = null;
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Learning catalog'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }


  for (final (width, mixed) in [(320.0, false), (390.0, true)]) {
    testWidgets('retired sample-only due records cannot trigger Home review at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const archivedId = 2100000001;
      const ambiguousId = 2100000002;
      late Map<int, Map<String, dynamic>> archivedBefore;
      var rawCount = 0;
      await tester.runAsync(() async {
        await signIn('archive-due-${width.toInt()}');
        final progress = FlashcardProgressService();
        await progress.saveDeckProgress(UserDeckProgress(
          deckId: 'SAMPLE_LIBRARY',
          totalCards: 4,
          completedCards: 4,
          status: DeckStatus.completed,
        ));
        await progress.saveCardStats('SAMPLE_LIBRARY', {
          for (final id in [archivedId, ambiguousId])
            id: CardLearningStat(wordId: id, deckId: 'SAMPLE_LIBRARY',
                incorrectCount: 1),
        });
        if (mixed) {
          await progress.saveCardStats('A1', {
            for (final id in [11, ambiguousId])
              id: CardLearningStat(wordId: id, deckId: 'A1',
                  incorrectCount: 1),
          });
          await progress.addCustomWord(title: 'Fixture private word',
              viword: 'Từ riêng trong kiểm thử');
          final personalId = (await progress.getCustomWords()).single.id;
          await progress.saveCardStats('PERSONAL', {
            personalId: CardLearningStat(wordId: personalId,
                deckId: 'PERSONAL', incorrectCount: 1),
          });
        }
        archivedBefore = (await progress.getCardStats('SAMPLE_LIBRARY'))
            .map((id, stat) => MapEntry(id, stat.toJson()));
        rawCount = (await progress.getGlobalDueFlashcardsSummary(strict: true))
            .totalDueCount;
      });
      expect(rawCount, mixed ? 4 : 2);

      Object? launch;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/learning', builder: (_, __) =>
            const Scaffold(body: Text('Learning catalog'))),
        GoRoute(path: '/flashcard-review', builder: (_, state) {
          launch = state.extra;
          return const Scaffold(body: Text('Fixture current review'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp.router(
            theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            )));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.dueCount, mixed ? 3 : 0);
      expect(find.text('Ôn ngay'), mixed ? findsOneWidget : findsNothing);
      final button = mixed
          ? find.text('Ôn ngay')
          : find.text(home.data.firstLesson == null ? 'Chọn bài' : 'Tự chọn bài');
      await tester.runAsync(() async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      if (mixed) {
        expect(find.text('Fixture current review'), findsOneWidget);
        expect((launch as Map)['level'], 'SM2_REVIEW');
      } else {
        expect(find.text('Learning catalog'), findsOneWidget);
        expect(launch, isNull);
      }
      await tester.runAsync(() async {
        final progress = FlashcardProgressService();
        expect((await progress.getCardStats('SAMPLE_LIBRARY'))
            .map((id, stat) => MapEntry(id, stat.toJson())), archivedBefore);
        expect((await progress.getGlobalDueFlashcardsSummary(strict: true))
            .totalDueCount, rawCount);
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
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
      expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
      expect(find.text('Chọn bài'), findsOneWidget);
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
      final requestsBeforeRetry = requests.length;
      await tap(find.text('Chưa đọc được lịch ôn'));
      expect(due(), expected);
      final reviewedHome = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      // Positive saved due takes the primary action, so the optional review
      // is intentionally deferred, not a failed or empty history check.
      expect(reviewedHome.data.reviewState.name,
          expected > 0 ? 'deferred' : HomeReviewState.unavailable.name);
      expect(reviewedHome.data.reviewRecommendation, isNull);
      if (expected > 0) {
        expect(find.text('Ưu tiên học tiếp hoặc ôn thẻ đến hạn trước.'),
            findsOneWidget);
        expect(find.text('Chưa kiểm tra được bài cần ôn. Không có dữ liệu lỗi cụ thể.'),
            findsNothing);
      }
      expect(find.text('Chưa đọc được lịch ôn'), findsNothing);
      if (expected == 0) {
        expect(find.text('Chưa có thẻ đến hạn'), findsOneWidget);
        expect(find.text('Luyện đọc StudyDeck · 6 câu'), findsNothing);
      expect(find.text('Chọn bài'), findsOneWidget);
      } else {
        expect(find.textContaining('2 thẻ đến hạn đã lưu'), findsOneWidget);
        expect(find.textContaining('kiểm tra thẻ nào có thể ôn'), findsOneWidget);
        expect(find.text('Ôn ngay'), findsOneWidget);
      }
      // Preview Reading must never become a playable fallback. A normal
      // published catalog lookup may occur without due cards, but a positive
      // saved schedule must suppress that optional lookup on refresh.
      expect(requests, isNot(contains('/rest/v1/reading_tests')));
      if (expected > 0) {
        expect(requests.skip(requestsBeforeRetry).where((path) =>
            const ['/rest/v1/courses', '/rest/v1/lessons', '/rest/v1/vocabulary',
              '/rest/v1/rpc/get_catalog_lessons'].contains(path)), isEmpty);
      }

      if (expected > 0) {
        await tap(find.text('Ôn ngay'));
        expect(find.text('Review SM2_REVIEW'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final (width, hasRealDeck) in [(320.0, false), (390.0, true)]) {
    testWidgets('archived sample progress cannot become Home resume at ${width.toInt()} dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Map<String, dynamic> archiveBefore;
      await tester.runAsync(() async {
        await signIn('archived-home-${width.toInt()}');
        final progress = FlashcardProgressService();
        if (hasRealDeck) {
          await progress.saveDeckProgress(UserDeckProgress(
            deckId: 'A1',
            totalCards: 30,
            completedCards: 1,
            status: DeckStatus.inProgress,
            lastStudiedIndex: 1,
            lastStudiedAt: DateTime(2026, 12, 1),
          ));
        }
        await progress.saveDeckProgress(UserDeckProgress(
          deckId: 'SAMPLE_LIBRARY',
          totalCards: 4,
          completedCards: 2,
          status: DeckStatus.inProgress,
          lastStudiedIndex: 2,
          lastStudiedAt: DateTime(2026, 12, 28),
        ));
        archiveBefore = (await progress.getDeckProgress('SAMPLE_LIBRARY'))!.toJson();
      });

      Object? launch;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/learning', builder: (_, __) =>
            const Scaffold(body: Text('Learning catalog'))),
        GoRoute(path: '/flashcard-review', builder: (_, state) {
          launch = state.extra;
          return const Scaffold(body: Text('Fixture resumed deck'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp.router(
            theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            )));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.continuingDeck, hasRealDeck ? 'A1' : isNull);
      expect(find.text('Bộ SAMPLE_LIBRARY'), findsNothing);
      expect(find.text('Học tiếp'), hasRealDeck ? findsOneWidget : findsNothing);
      final button = hasRealDeck
          ? find.text('Học tiếp')
          : find.text(home.data.firstLesson == null ? 'Chọn bài' : 'Tự chọn bài');
      await tester.runAsync(() async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      if (hasRealDeck) {
        expect(find.text('Fixture resumed deck'), findsOneWidget);
        expect((launch as Map)['level'], 'A1');
        expect((launch as Map)['startIndex'], 1);
      } else {
        expect(find.text('Learning catalog'), findsOneWidget);
        expect(launch, isNull);
      }
      await tester.runAsync(() async {
        expect((await FlashcardProgressService()
            .getDeckProgress('SAMPLE_LIBRARY'))!.toJson(), archiveBefore);
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

}
