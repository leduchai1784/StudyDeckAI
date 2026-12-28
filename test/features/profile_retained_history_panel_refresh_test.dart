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
import 'package:studydeck_ai/features/profile/widgets/skill_evidence_panel.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ModalObserver extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is ModalBottomSheetRoute) pushes++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    // All HTTP requests are intercepted by this synthetic MockClient.
    await Supabase.initialize(
      url: 'https://profile-fixture.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        requests++;
        return http.Response('[]', 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-fixture-refresh',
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
  }

  Future<void> mountPanel(WidgetTester tester, double width,
      _ModalObserver observer) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/',
      observers: [observer],
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(
            body: SingleChildScrollView(
              child: SkillEvidencePanel(history: [], historyUnavailable: false),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    // The mocked PostgREST decoding still uses the real async event loop.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();
  }

  Finder row(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(Column)).first;
  Finder rowText(String label, String value) =>
      find.descendant(of: row(label), matching: find.text(value));
  Finder historyButton(String label) => find.descendant(
      of: row(label),
      matching: find.byWidgetPredicate((widget) => widget is TextButton));
  Finder sheetText(String value) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Retained history Retry refreshes parent evidence at $width',
        (tester) async {
      const label = 'Từ vựng CEFR';
      const key = 'vocabulary-meaning-score-receipts:cefr:v1';
      late String valid;
      await tester.runAsync(() async {
        await signIn('retained-panel-$width');
        await VocabularyPracticeScoreRepository().record(
          VocabularyPracticeScore(
            attemptId: 'cefr-zero',
            deckId: 'fixture-deck',
            kind: VocabularyPracticeKind.cefr,
            correct: 0,
            total: 5,
            completedAt: DateTime.utc(2026, 1, 1),
          ),
        );
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          valid = prefs.getString(key)!;
          await prefs.setString(key, 'broken');
        });
      });
      final observer = _ModalObserver();
      await mountPanel(tester, width, observer);
      expect(rowText(label, 'Chưa tải được kết quả'), findsOneWidget);
      expect(rowText(label, '0/5 câu đúng'), findsNothing);
      final before = requests;

      await tap(tester, rowText(label, 'Xem lịch sử'));
      expect(sheetText('Chưa đọc được lịch sử trên máy này.'), findsOneWidget);
      final storage = UserScopedStorage();
      await storage.run(
          () async => (await storage.open()).setString(key, valid));
      final prefs = await SharedPreferences.getInstance();
      final bytes = prefs.getString(storage.namespace!);
      await tap(tester, sheetText('Thử lại'));
      expect(sheetText('0/5 câu đúng'), findsOneWidget);

      await tap(tester, find.byType(CloseButton));
      expect(find.byType(BottomSheet), findsNothing);
      expect(rowText(label, 'Chưa tải được kết quả'), findsNothing);
      expect(rowText(label, '0/5 câu đúng'), findsOneWidget);
      expect(rowText(label, '1 lượt còn lưu'), findsOneWidget);
      expect(requests, before);
      expect(prefs.getString(storage.namespace!), bytes);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Retained history reserves a single modal at $width',
        (tester) async {
      await tester.runAsync(() => signIn('retained-modal-$width'));
      final observer = _ModalObserver();
      await mountPanel(tester, width, observer);
      final first = historyButton('Từ vựng CEFR');
      final second = historyButton(
          width == 320 ? 'Từ vựng CEFR' : 'Từ vựng IELTS');
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      final firstPress = tester.widget<TextButton>(first).onPressed!;
      final secondPress = tester.widget<TextButton>(second).onPressed!;
      // Capture both pre-frame callbacks, as duplicate input can occur before
      // the new modal has rebuilt the panel or changed the hit-test target.
      firstPress();
      secondPress();
      await tester.pumpAndSettle();
      expect(observer.pushes, 1);
      expect(sheetText('Lịch sử · Từ vựng CEFR'), findsOneWidget);
      await tap(tester, find.byType(CloseButton));
      expect(find.byType(BottomSheet), findsNothing);
      // Reservation releases after Back so another history can open.
      await tap(tester, rowText('Từ vựng IELTS', 'Xem lịch sử'));
      expect(observer.pushes, 2);
      expect(sheetText('Lịch sử · Từ vựng IELTS'), findsOneWidget);
      await tap(tester, find.byType(CloseButton));
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
