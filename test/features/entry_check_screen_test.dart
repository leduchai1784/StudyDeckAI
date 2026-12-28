import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/services/entry_check_sync.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';

void main() {
  test('only playback-verified Android starts twelve; other targets start ten',
      () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(EntryCheckConfiguration.activeFormId, EntryCheckForms.twelve.id);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(EntryCheckConfiguration.activeFormId, EntryCheckForms.ten.id);
  });
  late UserScope scope;
  late EntryCheckService store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('entry-a');
    store = EntryCheckService(scope: scope);
  });
  tearDown(() => scope.dispose());

  testWidgets(
      'slow real-shaped catalog still maps q6 instead of setup fallback',
      (tester) async {
    final pending = Completer<List<Map<String, dynamic>>>();
    final value = EntryCheckState(
        formId: EntryCheckForms.ten.id,
        status: EntryCheckStatus.completed,
        answers: {
          for (final q in EntryCheckForms.ten.questions)
            q.id: q.id == 'q6' ? 'a' : q.correctChoiceId,
        });
    final result =
        EntryCheckRecommender(catalog: (_) => pending.future).suggest(value);
    await tester.pump(const Duration(seconds: 7));
    pending.complete([
      {
        'id': 'slow-existing-lesson',
        'title': 'Các thì',
        'subtopics': [
          {'id': 'past-simple', 'title': 'Quá khứ đơn'}
        ]
      }
    ]);
    await tester.pump();
    expect((await result)!.reason, contains('câu 6'));
  });

  Future<void> open(WidgetTester tester,
      {double scale = 1,
      bool scopeOnly = false,
      LearnerSetup? setup,
      EntryCheckRecommender? recommender,
      void Function(Object?)? onGrammar}) async {
    final router = GoRouter(initialLocation: '/entry-check', routes: [
      GoRoute(
          path: '/entry-check',
          builder: (_, __) => EntryCheckScreen(
              service: scopeOnly ? null : store,
              scope: scope,
              setup: setup,
              formId: EntryCheckForms.ten.id,
              recommender: recommender ??
                  EntryCheckRecommender(
                      catalog: (_) async => [],
                      firstLesson:
                          FirstLessonService(load: (_) async => null)))),
      GoRoute(path: '/', builder: (_, __) => const Text('Entry test Home')),
      GoRoute(
          path: '/grammar/lesson',
          builder: (_, state) {
            onGrammar?.call(state.extra);
            return Text(
              'Actual ${(state.extra as Map)['lessonId']} subtopic ${(state.extra as Map)['initialSubtopicIndex']}');
          }),
      GoRoute(
          path: '/learning',
          builder: (_, __) => const Text('Existing catalog')),
      GoRoute(
          path: '/profile/roadmap',
          builder: (_, __) => const Text('Entry test Roadmap')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (_, child) => MediaQuery(
            data: MediaQueryData(
                size: const Size(360, 640),
                textScaler: TextScaler.linear(scale),
                padding: const EdgeInsets.only(top: 24, bottom: 20)),
            child: child!)));
    await tester.pumpAndSettle();
  }

  testWidgets('legacy account can leave optional invitation untouched',
      (tester) async {
    expect(await store.load(), isNull);
    await open(tester, scopeOnly: true);
    expect(find.text('Bắt đầu kiểm tra'), findsOneWidget);
    expect(find.text('Để sau'), findsOneWidget);
    expect(await store.load(), isNull);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(find.text('Entry test Home'), findsOneWidget);
    expect(await store.load(), isNull);
  });

  testWidgets('guest cannot accidentally write account-scoped entry state',
      (tester) async {
    scope.selectForTesting(null);
    store = EntryCheckService(scope: scope);
    await open(tester, scopeOnly: true);
    expect(find.textContaining('Đăng nhập để lưu bài kiểm tra'), findsOneWidget);
    expect(find.text('Bắt đầu kiểm tra'), findsNothing);
    expect(await store.load(), isNull);
    await tester.tap(find.text('Về Trang chủ'));
    await tester.pumpAndSettle();
    expect(find.text('Entry test Home'), findsOneWidget);
  });

  testWidgets('defer opens Home and never creates zero scores', (tester) async {
    await store.inviteIfAbsent();
    await open(tester, scopeOnly: true);
    expect(find.text('10 câu · Không giới hạn thời gian'), findsOneWidget);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(find.text('Entry test Home'), findsOneWidget);
    expect((await store.load())!.status, EntryCheckStatus.deferred);
    expect((await store.load())!.score, isNull);
  });

  testWidgets('remote completion finds a lesson while an answer action is busy',
      (tester) async {
    await store.start(EntryCheckForms.ten.id);
    await store.answer('q1', 'a');
    final original = (await store.load())!;
    final remote = _ResultRemote(original);
    store = EntryCheckService(scope: scope, remote: remote);
    await store.synchronize();
    final setup = _PausedSetup();
    final catalogRequests = <String>[];
    addTearDown(() {
      if (!setup.gate.isCompleted) setup.gate.complete();
    });
    await open(tester,
        setup: setup,
        recommender: EntryCheckRecommender(
            catalog: (namespace) async {
              catalogRequests.add(namespace);
              return [
                {
                  'id': 'existing-review',
                  'title': 'Bài ôn đang có',
                  'durationMinutes': 15,
                }
              ];
            }));
    await store.synchronize();
    await tester.pumpAndSettle();
    setup.pauseNext = true;
    remote.gate = Completer<EntryCheckRemoteRecord?>();
    await tester.tap(find.byKey(const ValueKey('entry-choice-q1-a')));
    for (var attempt = 0; attempt < 10 && !setup.blocked; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(setup.blocked, isTrue);
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).loading,
        isTrue);
    remote.gate!.complete(EntryCheckRemoteRecord(
        state: EntryCheckState(
            formId: EntryCheckForms.ten.id,
            status: EntryCheckStatus.completed,
            currentIndex: 9,
            answers: {
              for (final q in EntryCheckForms.ten.questions)
                q.id: q.correctChoiceId
            }),
        revision: 2,
        operationId: '33333333-3333-4333-8333-333333333333',
        updatedAt: DateTime.utc(2026, 12, 16)));
    for (var attempt = 0;
        attempt < 20 && find.text('Mở bài đề xuất').evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Mở bài đề xuất'), findsOneWidget);
    expect(catalogRequests, ['grammar']);
    expect(setup.gate.isCompleted, isFalse);
    // A remote completion can arrive while a local answer action is still
    // resolving. Keep the result visible, but do not let it navigate yet.
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNull);
    for (final label in ['Xem lộ trình', 'Về Trang chủ']) {
      expect(tester.widget<TextButton>(
          find.widgetWithText(TextButton, label)).onPressed, isNull);
    }
    setup.gate.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNotNull);
    for (final label in ['Xem lộ trình', 'Về Trang chủ']) {
      expect(tester.widget<TextButton>(
          find.widgetWithText(TextButton, label)).onPressed, isNotNull);
    }
  });

  testWidgets('selected ID persists; app and system Back reduce progress',
      (tester) async {
    await store.inviteIfAbsent();
    await open(tester);
    await tester.tap(find.text('Bắt đầu kiểm tra'));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/10'), findsOneWidget);
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNull);
    await tester.tap(find.byKey(const ValueKey('entry-choice-q1-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Câu 2/10'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('entry-choice-q2-c')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/10'), findsOneWidget);
    expect((await store.load())!.answers, {'q1': 'a', 'q2': 'c'});
    expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('entry-choice-q1-a')))
            .properties
            .selected,
        isTrue);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/10'), findsOneWidget);
  });

  testWidgets('restart resumes pinned question; switch hides A from B',
      (tester) async {
    await store.start(EntryCheckForms.ten.id);
    await store.answer('q1', 'a');
    await store.moveTo(1);
    await open(tester);
    expect(find.text('Câu 2/10'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.text('Câu 2/10'), findsOneWidget);
    scope.selectForTesting('entry-b');
    await tester.pumpAndSettle();
    expect(find.text('Câu 2/10'), findsNothing);
    expect(find.textContaining('Could I'), findsNothing);
    expect(find.textContaining('Tài khoản đã thay đổi'), findsOneWidget);
    expect(await EntryCheckService(scope: scope).load(), isNull);
  });

  testWidgets('360x640 reading with 200% text scrolls all options and safe CTA',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await store.start(EntryCheckForms.ten.id);
    await store.moveTo(9);
    await open(tester, scale: 2);
    expect(find.textContaining('The library will close'), findsOneWidget);
    for (final choice in EntryCheckForms.ten.questions.last.choices) {
      final target = find.byKey(ValueKey('entry-choice-q10-${choice.id}'));
      await tester.ensureVisible(target);
      expect(target.hitTestable(), findsOneWidget);
    }
    final button = tester.getRect(find.byType(PrimaryButton));
    expect(button.bottom, lessThanOrEqualTo(620));
    expect(tester.takeException(), isNull);
  });

  for (final returnToA in [false, true]) {
    for (final label in ['Mở bài đề xuất', 'Xem lộ trình', 'Về Trang chủ']) {
      testWidgets('queued result $label rejects changed scope returnToA=$returnToA',
          (tester) async {
        await store.start(EntryCheckForms.ten.id);
        for (final q in EntryCheckForms.ten.questions) {
          await store.answer(q.id, q.id == 'q6' ? 'a' : q.correctChoiceId);
        }
        await store.complete();
        await open(tester,
            recommender: EntryCheckRecommender(catalog: (_) async => [
                  {
                    'id': 'existing-tense-lesson',
                    'title': 'Các thì',
                    'subtopics': [
                      {'id': 'present-simple', 'title': 'Hiện tại đơn'},
                      {'id': 'past-simple', 'title': 'Quá khứ đơn'},
                    ]
                  }
                ]));
        expect(find.text('9/10'), findsOneWidget);
        final oldAction = label == 'Mở bài đề xuất'
            ? tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed
            : tester.widget<TextButton>(
                find.widgetWithText(TextButton, label)).onPressed;
        expect(oldAction, isNotNull);
        final prefs = await SharedPreferences.getInstance();
        final ownerKey = UserScopedStorage(scope: scope).namespace!;
        final ownerBytes = prefs.getString(ownerKey);
        expect(ownerBytes, isNotNull);

        // Capture the actual rendered callback; auth can change before the
        // next frame replaces the old controls. Even a re-login to the same
        // owner must not dispatch the previous generation's action.
        scope.selectForTesting('entry-b');
        if (returnToA) scope.selectForTesting('entry-a');
        oldAction!();
        await tester.pumpAndSettle();
        expect(find.textContaining('Tài khoản đã thay đổi'), findsOneWidget);
        expect(find.text('Existing catalog'), findsNothing);
        expect(find.text('Entry test Roadmap'), findsNothing);
        expect(find.text('Entry test Home'), findsNothing);
        expect(find.text('Actual existing-tense-lesson subtopic 1'), findsNothing);
        expect(find.text('9/10'), findsNothing);
        if (!returnToA) {
          expect(await EntryCheckService(scope: scope).load(), isNull);
        }
        expect(prefs.getString(ownerKey), ownerBytes);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('queued catalog action keeps the rendered destination',
      (tester) async {
    await store.start(EntryCheckForms.ten.id);
    for (final q in EntryCheckForms.ten.questions) {
      await store.answer(q.id, q.id == 'q6' ? 'a' : q.correctChoiceId);
    }
    await store.complete();
    final pending = Completer<List<Map<String, dynamic>>>();
    await open(tester,
        recommender: EntryCheckRecommender(
          catalog: (_) => pending.future,
        ));
    expect(find.text('Chọn bài trong Học tập'), findsOneWidget);
    final queued =
        tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed;
    expect(queued, isNotNull);
    pending.complete([
      {
        'id': 'existing-tense-lesson',
        'title': 'Các thì',
        'subtopics': [
          {'id': 'present-simple', 'title': 'Hiện tại đơn'},
          {'id': 'past-simple', 'title': 'Quá khứ đơn'},
        ],
      }
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Mở bài đề xuất'), findsOneWidget);
    queued!();
    await tester.pumpAndSettle();
    expect(find.text('Existing catalog'), findsOneWidget);
    expect(find.text('Actual existing-tense-lesson subtopic 1'), findsNothing);
  });

  testWidgets('result opens actual past-simple route and records no study',
      (tester) async {
    await store.start(EntryCheckForms.ten.id);
    for (final q in EntryCheckForms.ten.questions) {
      await store.answer(q.id, q.id == 'q6' ? 'a' : q.correctChoiceId);
    }
    await store.complete();
    Object? routeExtra;
    await open(tester,
        onGrammar: (extra) { routeExtra = extra; },
        recommender: EntryCheckRecommender(
            catalog: (_) async => [
                  {
                    'id': 'existing-tense-lesson',
                    'title': 'Các thì',
                    'subtopics': [
                      {'id': 'present-simple', 'title': 'Hiện tại đơn'},
                      {'id': 'past-simple', 'title': 'Quá khứ đơn'},
                    ]
                  }
                ]));
    expect(find.text('9/10'), findsOneWidget);
    expect(find.text('3/4'), findsOneWidget);
    expect(find.text('Quá khứ đơn'), findsOneWidget);
    expect(find.text('Chưa đánh giá'), findsOneWidget);
    expect(find.textContaining('Bạn trả lời sai câu 6'), findsOneWidget);
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      expect((await storage.open()).getKeys(),
          {EntryCheckService.storageKey, EntryCheckService.syncKey});
    });
    await tester.tap(find.text('Mở bài đề xuất'));
    await tester.pumpAndSettle();
    expect(
        find.text('Actual existing-tense-lesson subtopic 1'), findsOneWidget);
    final args = routeExtra as Map;
    expect(args['initialSubtopicId'], 'past-simple');
    final lease = args['launchLease'] as UserLease;
    expect(lease.scope, same(scope));
    expect(lease.owner, 'entry-a');
    expect(lease.isCurrent, isTrue);
  });
}

class _PausedSetup implements LearnerSetup {
  bool pauseNext = false, blocked = false;
  final gate = Completer<void>();
  @override
  final survey = SurveyService.isolated();
  @override
  String? get savedGoal => 'Luyện thi chứng chỉ quốc tế';
  @override
  Future<void> reloadEntryCheck({bool synchronize = true}) async {
    if (pauseNext) {
      pauseNext = false;
      blocked = true;
      await gate.future;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResultRemote implements EntryCheckRemote {
  _ResultRemote(EntryCheckState state)
      : record = EntryCheckRemoteRecord(
            state: state,
            revision: 1,
            operationId: '22222222-2222-4222-8222-222222222222',
            updatedAt: DateTime.utc(2026, 12, 16));
  EntryCheckRemoteRecord record;
  Completer<EntryCheckRemoteRecord?>? gate;
  @override
  Future<EntryCheckRemoteRecord?> fetch() async {
    if (gate != null) return record = (await gate!.future)!;
    return record;
  }

  @override
  Future<EntryCheckRemoteRecord> save(EntryCheckState state,
          {required int expectedRevision, required String operationId}) =>
      throw StateError('An unchanged selected answer must not create a write');
}
