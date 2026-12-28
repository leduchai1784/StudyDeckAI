import '../support/open_profile_more.dart';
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
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((_) async {
        requests++;
        return http.Response('{}', 503);
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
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
      }),
    );
    final storage = UserScopedStorage();
    await storage.run(() async {
      await (await storage.open()).setString('user_name', 'Profile fixture');
    });
  }

  Future<void> seed(String id, int day) async {
    await FlashcardProgressService().recordQuizResult(
      QuizSession(
        id: id,
        deckId: id,
        totalQuestions: 10,
        correctAnswers: 0,
        score: 0,
        completedAt: DateTime.utc(2026, 1, day),
      ),
    );
  }

  for (final width in [320.0, 390.0]) {
    for (final taps in [
      'list-list',
      'row-row',
      'list-row',
      'row-list',
      'switch',
    ]) {
      testWidgets('Quiz route $taps at $width', (tester) async {
        final owner = 'guard-$width-$taps';
        await tester.runAsync(() async {
          await signIn(owner);
          await seed('FIRST', 1);
        });
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          initialLocation: '/profile',
          routes: userRoutes,
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final list = find.widgetWithText(ListTile, 'Lịch sử bài làm');
        final row = find.text('Quiz FIRST');
        final openList = tester.widget<ListTile>(list).onTap!;
        // Double callbacks are blocked before either actual route frame.
        openList();
        if (taps.startsWith('list')) openList();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile/activity-history');
        final rowTile = find.widgetWithText(ListTile, 'Quiz FIRST');
        final openRow = tester.widget<ListTile>(rowTile).onTap!;
        if (taps == 'list-row') {
          openList(); // Stale Profile callback while history is already open.
        }
        if (taps.startsWith('row')) {
          openRow();
          if (taps == 'row-list') {
            openList();
          } else {
            openRow();
          }
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/profile/history/FIRST/FIRST');
          expect(find.text('0/10 câu đúng'), findsOneWidget);
        }
        if (taps == 'switch') {
          await tester.runAsync(() => signIn('$owner-next'));
          await tester.pumpAndSettle();
          expect(UserScope.instance.owner, '$owner-next');
          router.pop();
          await tester.pumpAndSettle();
          expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
          expect(row, findsNothing);
          expect(await FlashcardProgressService().getAllQuizSessions(), isEmpty);
          return;
        }
        await tester.runAsync(() => seed('SECOND', 2));
        final beforeBack = requests;
        if (taps.startsWith('row')) {
          router.pop();
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/profile/activity-history');
        }
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');
        expect(requests, beforeBack);
        await tapProfileDestination(tester, 'Lịch sử bài làm');
        expect(find.text('Quiz SECOND'), findsOneWidget);
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('0/10 câu đúng'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');
        final history = await FlashcardProgressService().getAllQuizSessions();
        expect(history.map((s) => s.id), ['SECOND', 'FIRST']);
        expect(history.map((s) => s.correctAnswers), [0, 0]);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
