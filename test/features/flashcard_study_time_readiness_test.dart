import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _Clock {
  DateTime now = DateTime(2026, 12, 24, 9);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Completer<void>? catalogGate;
  var catalogCalls = 0;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (_) async => 1);
    // Local failure fixture only: no production account or catalog request.
    await Supabase.initialize(
      url: 'https://flashcard-study-time.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/courses')) {
          catalogCalls++;
          final gate = catalogGate;
          if (gate != null) await gate.future;
          return http.Response('{"message":"Fixture unavailable"}', 400,
              request: request,
              headers: {'content-type': 'application/json'});
        }
        return http.Response('[]', 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    await Supabase.instance.dispose();
  });

  testWidgets('actual flashcard route excludes unavailable, covered and stale loading',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('cards-time-A');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    catalogGate = Completer<void>();
    catalogCalls = 0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _Clock();
    final observer = StudyTimeNavigatorObserver();
    final ledger = StudyTimeLedger(now: () => clock.now);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
    final word = EduWord(
      id: 12345,
      title: 'fixture',
      viword: 'từ mẫu',
      description: 'A test word',
      videscription: 'Một từ mẫu',
      transcription: '/fɪkstʃər/',
      example: 'This is a fixture.',
      level: 'A1',
    );

    Map<String, Object> reviewedFixture() {
      final lease = UserScope.instance.capture();
      return {
        'customWords': <EduWord>[word],
        'sourceLease': lease,
        'reviewedVocabularyLaunch': bindReviewedVocabularyTopic({
          'id': 'A1',
          'catalog_preview': false,
          'words': [word.toJson()],
        }, lease),
      };
    }
    // The production route's readiness is under test, not a replacement marker.
    final route = userRoutes.whereType<GoRoute>().singleWhere(
        (item) => item.path == '/flashcard-review');
    final router = GoRouter(
      initialLocation: '/',
      observers: [observer],
      routes: [
        GoRoute(path: '/', builder: (context, _) => Scaffold(
          body: Column(children: [
            TextButton(
              onPressed: () => context.push('/flashcard-review', extra: {
                'level': 'A1',
                'levelTitle': 'Fixture loading',
              }),
              child: const Text('Open loading'),
            ),
            TextButton(
              onPressed: () => context.push('/flashcard-review', extra: {
                'level': 'EMPTY',
                'levelTitle': 'Fixture empty',
                'customWords': <EduWord>[],
              }),
              child: const Text('Open empty'),
            ),
            TextButton(
              onPressed: () => context.push('/flashcard-review', extra: {
                'level': 'A1',
                'levelTitle': 'Fixture CEFR',
                ...reviewedFixture(),
                'cefrPractice': true,
              }),
              child: const Text('Open practice'),
            ),
          ]),
        )),
        route,
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (_, child) => StudyTimeTracking(
        active: observer.active,
        observer: observer,
        ledger: ledger,
        meter: meter,
        child: child!,
      ),
    ));
    await tester.tap(find.text('Open loading'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CustomLoading), findsOneWidget);
    expect(catalogCalls, 1);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 5);
    catalogGate!.complete();
    catalogGate = null;
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 20);
    router.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open empty'));
    await tester.pumpAndSettle();
    // An unbound empty payload no longer represents an actual empty deck.
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 15);
    router.pop();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
    });

    await tester.tap(find.text('Open practice'));
    await tester.pumpAndSettle();
    expect(find.text('Đã nhớ'), findsOneWidget);
    expect(observer.active.value, isTrue);
    await clock.advance(tester, 5);
    // Actual study-mode chooser; covered learning must stop collecting time.
    await tester.tap(find.text('Đổi chế độ'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cefr-mode-sheet')), findsOneWidget);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 10);
    Navigator.of(tester.element(
        find.byKey(const ValueKey('cefr-mode-sheet')))).pop();
    await tester.pumpAndSettle();
    expect(observer.active.value, isTrue);
    await clock.advance(tester, 5);

    await tester.tap(find.text('Đã nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(observer.active.value, isTrue);
    await clock.advance(tester, 2); // The genuine result remains a study review.
    router.pop();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 12000);
    });

    // A later load that is interrupted by an account switch must never open
    // an active phase or credit the new owner (including same-owner re-login).
    catalogGate = Completer<void>();
    await tester.tap(find.text('Open loading'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(catalogCalls, 3);
    expect(observer.active.value, isFalse);
    UserScope.instance.selectForTesting('cards-time-B');
    await tester.pump();
    await clock.advance(tester, 3);
    catalogGate!.complete();
    catalogGate = null;
    await tester.pumpAndSettle();
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 15);
    await tester.runAsync(() async {
      final next = StudyTimeLedger(now: () => clock.now);
      expect((await next.today()).milliseconds, 0);
    });
    UserScope.instance.selectForTesting('cards-time-A');
    await tester.runAsync(() async {
      final fresh = StudyTimeLedger(now: () => clock.now);
      expect((await fresh.today()).milliseconds, 12000);
    });
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    observer.active.dispose();
    observer.revision.dispose();
  }, skip: !CloudLearningCatalog.enabled);
}
