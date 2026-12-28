import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_sample_words.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> row(int id, String title,
        {String level = 'A1', String? deckId}) =>
    {
      'id': id,
      'title': title,
      'viword': 'Meaning $id',
      'description': 'Definition $title',
      'part_of_speech': 'noun',
      'transcription': '/test/',
      'example': 'Example $title',
      'level': level,
      if (deckId != null) 'custom_deck_id': deckId,
      'review_status': 'approved',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];
  var owner = 'legacy-fixture';
  var counter = 0;
  var approved = false;
  final topics = <String, Map<String, dynamic>>{
    'cefr': {
      'id': 'A1',
      'title': 'Current A1',
      'words': [for (var i = 0; i < 3; i++) row(880000 + i, 'Cloud word $i')],
    },
    'ielts_legacy': {
      'id': 'LEGACY_TOPIC',
      'title': 'Legacy topic',
      'words': [row(890000, 'Legacy raw', level: 'IELTS', deckId: 'LEGACY_TOPIC')],
    },
    'ielts_open': {
      'id': 'OPEN_TOPIC',
      'title': 'Open topic',
      'words': [row(891000, 'Open raw', level: 'IELTS', deckId: 'OPEN_TOPIC')],
    },
  };

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://legacy-cloud.invalid',
      publishableKey: 'fixture-public-key',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        calls.add(request.url.path);
        final params = request.url.queryParameters;
        Object result = [];
        if (request.url.path.endsWith('/courses')) {
          final ns = params['topic']!.split('.').last;
          if (topics.containsKey(ns)) {
            result = [{
              'id': ns,
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': 'ready',
                'lesson_count': 1,
              }),
            }];
          }
        } else if (request.url.path.endsWith('/lessons')) {
          final ns = params['course_id']!.substring(3);
          final topic = topics[ns]!;
          result = [{
            'id': '$ns-0',
            'course_id': ns,
            'title': topic['title'],
            'order_index': 0,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'vocabulary_topic',
              'external_id': topic['id'],
              'vocabulary_bindings': [
                for (final word in topic['words'] as List)
                  {'original_id': word['id'], 'vocabulary_id': '$ns-${word['id']}'},
              ],
              'payload': topic,
            }),
          }];
        } else if (request.url.path.endsWith('/vocabulary')) {
          final lesson = params['lesson_id']!;
          final ns = lesson.substring(3, lesson.length - 2);
          result = [
            for (final word in topics[ns]!['words'] as List)
              {'id': '$ns-${word['id']}',
                'review_status': approved ? 'approved' : 'pending'},
          ];
        }
        return http.Response(jsonEncode(result), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    approved = false;
    owner = 'legacy-cloud-${++counter}';
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
        'email': 'legacy-fixture@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {}, 'user_metadata': {},
      },
    }));
    CloudLearningCatalog.instance.clearCache();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (_) async => 1);
  });
  tearDown(() async {
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<GoRouter> launch(WidgetTester tester, String path,
      Map<String, dynamic> args) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) =>
          const Scaffold(body: Text('Fixture start'))),
      GoRoute(path: '/learning/vocabulary', builder: (_, __) =>
          const Scaffold(body: Text('Current vocabulary catalog'))),
      GoRoute(path: '/personal-decks', builder: (_, __) =>
          const Scaffold(body: Text('Choose a personal deck'))),
      GoRoute(path: '/learning', builder: (_, __) =>
          const Scaffold(body: Text('Current learning catalog'))),
      ...userRoutes.whereType<GoRoute>().where((route) =>
          const ['/flashcard-review', '/deck-detail', '/deck-quiz']
              .contains(route.path)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    unawaited(router.push<void>(path, extra: args));
    await settle(tester);
    return router;
  }

  for (final path in ['/flashcard-review', '/deck-detail', '/deck-quiz']) {
    testWidgets('Retired reading sample cannot enter $path', (tester) async {
      final sample = ReadingSampleWords.words.first;
      final service = FlashcardProgressService();
      await service.updateCardAnswerGlobal(sample.id, false, targetDeckId: 'SAMPLE_LIBRARY');
      final before = (await service.getCardStats('SAMPLE_LIBRARY'))[sample.id]!.toJson();
      final router = await launch(tester, path, {
        'level': 'SAMPLE_LIBRARY',
        'deckId': 'SAMPLE_LIBRARY',
        'customWords': <EduWord>[sample],
        'sourceLease': UserScope.instance.capture(),
      });
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation, '/learning/vocabulary');
      expect(find.text('Current vocabulary catalog'), findsOneWidget);
      expect(find.text(sample.title), findsNothing);
      expect((await service.getCardStats('SAMPLE_LIBRARY'))[sample.id]!.toJson(), before);
      expect(calls.where((call) => call.startsWith('/rest/')), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final leased in [false, true]) {
  testWidgets('Unbound raw route payload cannot bypass denial lease=$leased', (tester) async {
    final forged = EduWord.fromJson(row(999999, 'Unbound raw card'));
    final service = FlashcardProgressService();
    await launch(tester, '/flashcard-review', {
      'level': 'A1',
      'customWords': <EduWord>[forged],
      if (leased) 'sourceLease': UserScope.instance.capture(),
    });
    expect(find.text('Unbound raw card'), findsNothing);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(await service.getDeckProgress('A1'), isNull);
    approved = true;
    await tester.tap(find.text('Thử lại'));
    await settle(tester);
    expect(find.text('Cloud word 0'), findsOneWidget);
    expect(find.text('Unbound raw card'), findsNothing);
    expect((await service.getDeckProgress('A1'))?.lastViewedWordId, 880000);
    expect(tester.takeException(), isNull);
  });

  }

  for (final path in ['/deck-detail', '/deck-quiz']) {
    testWidgets('Legacy $path rechecks current server review', (tester) async {
      await launch(tester, path, {'deckId': 'A1', 'deckTitle': 'Current A1'});
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Ôn lại toàn bộ'), findsNothing);
      expect(find.textContaining('Cloud word'), findsNothing);
      expect(calls, contains('/rest/v1/vocabulary'));
      approved = true;
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      if (path == '/deck-detail') {
        expect(find.text('Ôn lại toàn bộ'), findsOneWidget);
        // Revocation between detail and review must be checked again. No
        // cached words from the approved detail may bypass this denial.
        approved = false;
        await tester.ensureVisible(find.text('Ôn lại toàn bộ'));
        await tester.tap(find.text('Ôn lại toàn bộ'));
        await settle(tester);
        expect(find.byType(FlashcardReviewScreen), findsOneWidget);
        expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
        expect(find.textContaining('Cloud word'), findsNothing);
      } else {
        expect(find.textContaining('Cloud word'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Ambiguous mixed PERSONAL route opens explicit deck selector', (tester) async {
    final router = await launch(tester, '/flashcard-review', {
      'level': 'PERSONAL',
    });
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation, '/personal-decks');
    expect(find.text('Choose a personal deck'), findsOneWidget);
    expect(calls.where((call) => call.startsWith('/rest/')), isEmpty);
  });

  testWidgets('Explicit private deck displays fresh owner data, not supplied text', (tester) async {
    final service = FlashcardProgressService();
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('studydeck_custom_flashcards_v1', jsonEncode([
        row(880999, 'Current private word', level: 'PERSONAL',
            deckId: 'default_personal'),
      ]));
    });
    final lease = UserScope.instance.capture();
    final forged = EduWord.fromJson(row(880999, 'Old private text',
        level: 'PERSONAL', deckId: 'default_personal'));
    await launch(tester, '/flashcard-review', {
      'level': 'PERSONAL',
      'personalDeckId': 'default_personal',
      'personalLease': lease,
      'customWords': <EduWord>[forged],
    });
    expect(find.text('Current private word'), findsOneWidget);
    expect(find.text('Old private text'), findsNothing);
    expect(await service.getPersonalResume('default_personal'), 880999);
    expect(calls.where((call) => call.startsWith('/rest/')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('Cloud legacy grouping no longer returns archived or unbound raw material', () async {
    final service = FlashcardProgressService();
    final sampleId = ReadingSampleWords.words.first.id;
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('studydeck_custom_flashcards_v1', jsonEncode([
        row(880999, 'Private word', level: 'PERSONAL', deckId: 'mine')
      ]));
    });
    await service.toggleFavoriteWordId(sampleId);
    await service.toggleFavoriteWordId(890000);
    final before = await service.getFavoriteWordIds();
    final grouped = await EduwordsService().fetchWordsByLevel();
    expect(grouped['PERSONAL']!.map((word) => word.id), [880999]);
    expect(grouped.values.expand((items) => items).map((w) => w.id),
        [880999]);
    expect(await service.getFavoriteWordIds(), before);
    expect(calls.where((call) => call.startsWith('/rest/')), isEmpty);
  });
}
