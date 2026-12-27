import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/original_reading_review_recommendation.dart';
import 'package:studydeck_ai/services/original_listening_review_recommendation.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo({
    this.dueCards = 2,
    this.modules = const [MaterialModuleProgress(MaterialModule.grammar, [])],
  }) : super(loadIpa: false);

  final int dueCards;
  List<MaterialModuleProgress> modules;

  @override
  Future<MaterialProgressSnapshot> load() async =>
      MaterialProgressSnapshot(
        modules: modules,
        dueCards: dueCards,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

// Use the real local progress adapter and isolate only the unrelated overview
// count lookup, which can access the remote public catalog.
class _LocalPlanRepo extends MaterialProgressRepository {
  _LocalPlanRepo() : super(loadIpa: false);
  int overviewReads = 0;

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async {
    overviewReads++;
    return RoadmapProgressSnapshot({});
  }
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final mode in ['reading', 'listening', 'review', 'stale-review', 'listening-review', 'stale-listening-review']) {
    testWidgets('Agent offers original $mode practice within measured timebox at $width/$brightness',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('original-plan-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final isListening = mode.contains('listening');
      final isListeningReview = isListening && mode.contains('review');
      final isReview = mode == 'review' || mode == 'stale-review';
      final route = isListening ? '/listening/studydeck-practice' : '/reading/studydeck-practice';
      final receipt = ReadingOriginalReceipt.fromAnswers(
        attemptId: ReadingOriginalReceipt.newAttemptId(),
        receivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 4)),
        answers: {0: 0, 1: 0, 2: 0},
      );
      if (isReview) {
        expect(receipt.wrong, greaterThanOrEqualTo(2));
        await ReadingOriginalReceipts().record(receipt);
      }
      const listeningSource = ListeningOriginalPractice.secondId;
      if (isListeningReview) {
        final listeningReceipt = ListeningOriginalReceipt.fromItems(
          ListeningOriginalPractice.grade({'0:0': 'deliberatelyincorrect'}, sourceId: listeningSource),
          sourceId: listeningSource,
          now: () => DateTime.now().toUtc().subtract(const Duration(minutes: 4)),
        );
        expect(listeningReceipt.wrong, 1);
        expect(await listeningReceipt.saveSubmission(UserScope.instance.capture()), isTrue);
      }
      await RoadmapPreferencesService().save(minutes: 30, skills: {isListening ? 'listening' : 'reading'});
      final ledger = StudyTimeLedger();
      await ledger.add({ledger.currentDateKey: 28 * Duration.millisecondsPerMinute});
      Object? opened;
      final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
        GoRoute(path: '/ai/tools/agent', builder: (_, __) => MaterialRoadmapScreen(
          agentFocused: true,
          repository: _PlanRepo(dueCards: 0),
          grammarCheckpointLoader: () async => throw StateError('grammar excluded'),
          planGrammarLoader: () async => throw StateError('grammar excluded'),
        )),
        GoRoute(path: route, builder: (_, state) {
          opened = state.extra;
          return const Scaffold(body: Text('Original practice route fixture'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      final propose = find.text('Xem gợi ý hôm nay');
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await tester.pumpAndSettle();
      expect(find.text('2/2 phút đề xuất'), findsOneWidget);
      final action = find.text(isListeningReview ? 'Dành 2 phút luyện nghe lại' : isListening ? 'Dành 2 phút luyện nghe' : isReview ? 'Dành 2 phút đọc/luyện lại' : 'Dành 2 phút luyện đọc');
      expect(action, findsOneWidget);
      final oldTap = tester.widget<ListTile>(find.ancestor(of: action, matching: find.byType(ListTile))).onTap!;
      if (isListeningReview) {
        expect(find.text('Listening · Luyện nghe StudyDeck 2'), findsOneWidget);
        expect(find.textContaining('1 câu sai'), findsOneWidget);
        expect(find.textContaining('39 câu bỏ trống'), findsOneWidget);
      } else if (isReview) {
        expect(find.textContaining('sai ${receipt.wrong} câu'), findsOneWidget);
      } else {
        expect(find.text(isListening ? 'Luyện nghe StudyDeck · 4 Part · 40 câu' : 'Luyện đọc StudyDeck · 6 câu'), findsOneWidget);
        expect(find.textContaining('không phải ước tính làm xong bài'), findsOneWidget);
      }
      if (mode == 'stale-review') {
        await ReadingOriginalReceipts().record(ReadingOriginalReceipt.fromAnswers(
          attemptId: ReadingOriginalReceipt.newAttemptId(),
          receivedAt: DateTime.now().toUtc(), answers: {},
        ));
      }
      if (mode == 'stale-listening-review') {
        final latest = ListeningOriginalReceipt.fromItems(
          ListeningOriginalPractice.grade({}, sourceId: listeningSource),
          sourceId: listeningSource,
        );
        expect(await latest.saveSubmission(UserScope.instance.capture()), isTrue);
      }
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      if (mode == 'stale-review' || mode == 'stale-listening-review') {
        expect(opened, isNull);
        expect(find.textContaining(isListening ? 'Chưa mở được bài Listening' : 'Chưa mở được đề Reading'), findsOneWidget);
        expect(tester.takeException(), isNull);
        return;
      }
      expect(find.text('Original practice route fixture'), findsOneWidget);
      if (isListeningReview) {
        expect(opened, isA<OriginalListeningReviewLaunch>()
          .having((launch) => launch.isCurrent, 'current', isTrue)
          .having((launch) => launch.sourceId, 'source', listeningSource));
      } else if (isReview) {
        expect(opened, isA<OriginalReadingReviewLaunch>().having(
          (launch) => launch.isCurrent, 'current', isTrue,
        ));
      } else {
        expect(opened, isA<UserLease>().having(
          (lease) => lease.isCurrent, 'current', isTrue,
        ));
      }
      expect((await RoadmapPreferencesService().load()).minutes, 30);
      router.pop();
      await tester.pumpAndSettle();
      opened = null;
      UserScope.instance.selectForTesting('different-plan-owner');
      oldTap();
      await tester.pumpAndSettle();
      expect(opened, isNull);
      expect(find.text('Original practice route fixture'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    }
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final fixture in ['zero', 'remaining', 'reached', 'unreadable']) {
      testWidgets('Agent uses real daily allowance $fixture at $width',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('agent-time-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
        final ledger = StudyTimeLedger();
        final actual = switch (fixture) {
          'remaining' => 28,
          'reached' => 30,
          _ => 0,
        };
        if (actual > 0) {
          await ledger.add({
            ledger.currentDateKey: actual * Duration.millisecondsPerMinute,
          });
        }
        if (fixture == 'unreadable') {
          final storage = UserScopedStorage();
          await storage.run(() async => (await storage.open()).setString(
            'studydeck_active_study_ms_v1_${ledger.currentDateKey}', 'invalid'));
        }
        final prefs = await SharedPreferences.getInstance();
        final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
        var catalogReads = 0;
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: MaterialRoadmapScreen(
            agentFocused: true,
            repository: _PlanRepo(dueCards: 2),
            grammarCheckpointLoader: () async => null,
            planGrammarLoader: () async {
              catalogReads++;
              return const [
                StudyPlanLesson(id: 'verified-short', title: 'Bài có thời lượng',
                    skill: 'grammar', minutes: 12),
              ];
            },
          ),
        ));
        await tester.pumpAndSettle();
        if (fixture == 'unreadable') {
          expect(find.text('Chưa đọc được thời gian học hôm nay.'), findsOneWidget);
          expect(find.text('0/30 phút'), findsNothing);
        } else {
          expect(find.text('$actual/30 phút'), findsOneWidget);
        }
        expect(catalogReads, 0);
        final action = find.text(fixture == 'reached' ? 'Học thêm' : 'Xem gợi ý hôm nay');
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        if (fixture == 'remaining') {
          expect(find.text('2/2 phút đề xuất'), findsOneWidget);
          expect(find.textContaining('Dành 2 phút · 2 thẻ'), findsOneWidget);
          expect(catalogReads, 0);
        } else if (fixture == 'reached') {
          expect(find.text('5/5 phút đề xuất'), findsOneWidget);
          expect(find.textContaining('Gợi ý học thêm tự chọn'), findsOneWidget);
          expect(catalogReads, 0);
        } else {
          expect(find.text('17/30 phút đề xuất'), findsOneWidget);
          expect(find.text('Bài có thời lượng'), findsOneWidget);
          expect(catalogReads, 1);
          if (fixture == 'unreadable') {
            expect(find.textContaining('Gợi ý tạm tính theo mục tiêu ngày'), findsOneWidget);
          }
        }
        expect((await RoadmapPreferencesService().load()).minutes, 30);
        expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('Agent no-fit remaining time still opens the learning catalog',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('agent-no-fit-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
    final ledger = StudyTimeLedger();
    await ledger.add({ledger.currentDateKey: 28 * Duration.millisecondsPerMinute});
    final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
      GoRoute(path: '/ai/tools/agent', builder: (_, __) => MaterialRoadmapScreen(
        agentFocused: true,
        repository: _PlanRepo(dueCards: 0),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => const [
          StudyPlanLesson(id: 'long', title: 'Bài dài hơn quỹ phút',
            skill: 'grammar', minutes: 12),
        ],
      )),
      GoRoute(path: '/learning', builder: (_, __) => const Scaffold(
        body: Text('Học tập fixture'),
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.textContaining('Còn 2 phút. Bài Ngữ pháp mới'), findsOneWidget);
    final catalog = find.text('Tự chọn học liệu');
    await tester.ensureVisible(catalog);
    await tester.tap(catalog);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/learning');
    expect(find.text('Học tập fixture'), findsOneWidget);
    expect((await ledger.today(goalMinutes: 30)).milliseconds,
        28 * Duration.millisecondsPerMinute);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Agent retains in-flight plan for unchanged display signal',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('agent-display-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
    final ledger = StudyTimeLedger();
    final pending = Completer<List<StudyPlanLesson>>();
    const verified = [
      StudyPlanLesson(id: 'long', title: 'Bài có thời lượng',
          skill: 'grammar', minutes: 12),
    ];
    var reads = 0;
    await tester.pumpWidget(MaterialApp(home: MaterialRoadmapScreen(
      agentFocused: true,
      repository: _PlanRepo(dueCards: 0),
      grammarCheckpointLoader: () async => null,
      planGrammarLoader: () {
        reads++;
        return reads == 1 ? pending.future : Future.value(verified);
      },
    )));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pump();
    expect(reads, 1);
    expect(find.text('Đang tìm bài…'), findsOneWidget);
    ledger.refreshDisplay();
    await tester.pump();
    expect(find.text('Đang tìm bài…'), findsOneWidget);
    expect(reads, 1);
    pending.complete(verified);
    await tester.pumpAndSettle();
    expect(find.text('12/30 phút đề xuất'), findsOneWidget);
    await ledger.add({ledger.currentDateKey: 28 * Duration.millisecondsPerMinute});
    await tester.pumpAndSettle();
    expect(find.text('28/30 phút'), findsOneWidget);
    expect(find.text('Bài có thời lượng'), findsNothing);
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.textContaining('Còn 2 phút. Bài Ngữ pháp mới'), findsOneWidget);
    expect(reads, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  for (final dueCards in [0, 2]) {
    testWidgets(
      'offline production adapter keeps only real review: due=$dueCards',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('offline-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        await tester.pumpWidget(
          MaterialApp(
            home: MaterialRoadmapScreen(
              repository: _PlanRepo(dueCards: dueCards),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();

        expect(
          find.text('Ngoại tuyến chưa có học liệu đã xác thực thời lượng.'),
          findsOneWidget,
        );
        expect(find.text('0/10 phút đề xuất'), findsNothing);
        expect(
          find.text('Ôn thẻ đến hạn'),
          dueCards > 0 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('5/10 phút đề xuất'),
          dueCards > 0 ? findsOneWidget : findsNothing,
        );
      },
      skip: CloudLearningCatalog.enabled,
    );
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Unknown local due schedule is retryable at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('due-retry-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final storage = UserScopedStorage();
      const key = 'studydeck_card_stats_v1_A1';
      await storage.run(
          () async => (await storage.open()).setString(key, 'bad'));
      final repo = _LocalPlanRepo();
      var catalogReads = 0;
      Map<String, Object?>? reviewArgs;
      final router = GoRouter(
        initialLocation: '/profile/roadmap',
        routes: [
          GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(
              repository: repo,
              grammarCheckpointLoader: () async => null,
              planGrammarLoader: () async {
                catalogReads++;
                return const [
                  StudyPlanLesson(
                      id: 'safe-grammar',
                      title: 'Bài ngữ pháp khả dụng',
                      skill: 'grammar',
                      minutes: 10),
                ];
              },
            ),
          ),
          GoRoute(
            path: '/flashcard-review',
            builder: (_, state) {
              reviewArgs = Map<String, Object?>.from(state.extra! as Map);
              return const Scaffold(body: Text('Review route'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Chưa đọc được'), findsOneWidget);
      expect(find.text('Mở hàng đợi ôn tập'), findsNothing);
      expect(find.text('Ôn thẻ đến hạn'), findsNothing);
      expect(repo.overviewReads, 1);
      expect(catalogReads, 0);

      final propose = find.text('Xem gợi ý hôm nay');
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await tester.pumpAndSettle();
      expect(find.text('Chưa đọc được lịch ôn. Gợi ý chưa tính lượt ôn đến hạn.'),
          findsOneWidget);
      expect(find.text('Bài ngữ pháp khả dụng'), findsOneWidget);
      expect(find.text('10/10 phút đề xuất'), findsOneWidget);
      expect(find.text('Ôn thẻ đến hạn'), findsNothing);
      expect(catalogReads, 1);
      expect(
          await storage.run(() async => (await storage.open()).getString(key)),
          'bad');

      // Repair only the synthetic fixture. Retry reads the local schedule,
      // without reloading the overview catalog or silently re-running planning.
      if (width == 320) {
        await storage.run(() async => (await storage.open()).remove(key));
      } else {
        await repo.flashcards.saveCardStats('A1', {
          1: CardLearningStat(wordId: 1, deckId: 'A1', incorrectCount: 1),
          2: CardLearningStat(wordId: 2, deckId: 'A1', incorrectCount: 1),
        });
      }
      final retry = find.text('Thử lại lịch ôn');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('Chưa đọc được'), findsNothing);
      expect(find.text('Thử lại lịch ôn'), findsNothing);
      expect(repo.overviewReads, 1);
      expect(catalogReads, 1);
      expect(find.text('Bài ngữ pháp khả dụng'), findsNothing);
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await tester.pumpAndSettle();
      if (width == 320) {
        expect(find.text('Ôn thẻ đến hạn'), findsNothing);
        expect(find.text('Bài ngữ pháp khả dụng'), findsOneWidget);
        expect(find.text('Mở hàng đợi ôn tập'), findsNothing);
      } else {
        expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
        expect(
            find.text(
                'Dành 5 phút · 2 thẻ đến hạn đã lưu. Kiểm tra thẻ có thể ôn khi mở.'),
            findsOneWidget);
        final queue = find.text('Mở hàng đợi ôn tập');
        await tester.ensureVisible(queue);
        await tester.tap(queue);
        await tester.pumpAndSettle();
        final lease = reviewArgs?['sourceLease'];
        expect(lease, isA<UserLease>());
        final source = lease as UserLease;
        expect(source.scope, same(UserScope.instance));
        expect(source.owner, 'due-retry-fixture');
        expect(source.generation, UserScope.instance.generation);
        expect(source.isCurrent, isTrue);
        expect(reviewArgs, {
          'level': 'SM2_REVIEW',
          'levelTitle': 'Ôn đến hạn',
          'mode': 'smart_review',
          'sourceLease': source,
        });
      }
      expect(tester.takeException(), isNull);
    });
  }

  const checkpoint = GrammarStudyCheckpoint(
    lessonId: 'grammar-fixture',
    subtopicId: 'topic-two',
    title: 'Mục ngữ pháp đang học',
  );

  for (final dueCards in [0, 2]) {
    testWidgets(
      'opens exact checkpoint with only the remaining minutes: due=$dueCards',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('scoped-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        Map<String, Object?>? opened;
        final router = GoRouter(
          initialLocation: '/profile/roadmap',
          routes: [
            GoRoute(
              path: '/profile/roadmap',
              builder: (_, __) => MaterialRoadmapScreen(
                repository: _PlanRepo(dueCards: dueCards),
                grammarCheckpointLoader: () async => checkpoint,
                planGrammarLoader: () async {
                  fail('A resumed session must never also schedule new lessons.');
                },
              ),
            ),
            GoRoute(
              path: '/grammar/lesson',
              builder: (_, state) {
                opened = Map<String, Object?>.from(state.extra! as Map);
                return const Scaffold(body: Text('Grammar route'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();
        final remaining = dueCards > 0 ? 5 : 10;
        expect(find.text('10/10 phút đề xuất'), findsOneWidget);
        final session = find.text('Dành $remaining phút học tiếp');
        expect(session, findsOneWidget);
        await tester.ensureVisible(session);
        await tester.tap(session);
        await tester.pumpAndSettle();
        final payload = Map<String, Object?>.from(opened!);
        expect(payload.remove('launchLease'),
            isA<UserLease>().having((lease) => lease.isCurrent, 'current', isTrue));
        expect(payload, {
          'lessonId': 'grammar-fixture',
          'resumeSubtopicId': 'topic-two',
          'sessionMinutes': remaining,
        });
      },
    );
  }

  for (final fixture in [
    (minutes: 5, dueCards: 2, skills: <String>[]),
    (minutes: 10, dueCards: 0, skills: ['reading']),
  ]) {
    testWidgets('never reads a Grammar checkpoint when excluded: $fixture', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('excluded-plan-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setInt('roadmap.minutes', fixture.minutes);
        await prefs.setStringList('roadmap.skills', fixture.skills);
      });
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
        home: MaterialRoadmapScreen(
          repository: _PlanRepo(dueCards: fixture.dueCards),
          grammarCheckpointLoader: () async {
            reads++;
            return checkpoint;
          },
        ),
      ));
      await tester.pumpAndSettle();
      final propose = find.text('Xem gợi ý hôm nay');
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.textContaining('phút học tiếp'), findsNothing);
      expect(
        find.text('Ôn thẻ đến hạn'),
        fixture.dueCards > 0 ? findsOneWidget : findsNothing,
      );
    });
  }

  for (final fixture in [
    (
      width: 320.0,
      dueCards: 2,
      modules: const [
        MaterialModuleProgress(MaterialModule.grammar, [], error: 'offline'),
      ],
    ),
    (width: 390.0, dueCards: 0, modules: const <MaterialModuleProgress>[]),
    (
      width: 390.0,
      dueCards: 2,
      modules: const [
        MaterialModuleProgress(MaterialModule.grammar, []),
        MaterialModuleProgress(MaterialModule.grammar, []),
      ],
    ),
  ]) {
    testWidgets(
      'unknown Grammar completion never offers a checkpoint: ${fixture.width}/${fixture.dueCards}/${fixture.modules.length}',
      (tester) async {
        tester.view.physicalSize = Size(fixture.width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('unknown-progress-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        var checkpointReads = 0;
        var catalogReads = 0;
        await tester.pumpWidget(MaterialApp(
          home: MaterialRoadmapScreen(
            repository: _PlanRepo(
              dueCards: fixture.dueCards,
              modules: fixture.modules,
            ),
            grammarCheckpointLoader: () async {
              checkpointReads++;
              return checkpoint;
            },
            planGrammarLoader: () async {
              catalogReads++;
              return const [
                StudyPlanLesson(
                  id: 'unknown-completion',
                  title: 'Bài chưa xác minh tiến độ',
                  skill: 'grammar',
                  minutes: 5,
                ),
              ];
            },
          ),
        ));
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();

        expect(checkpointReads, 0);
        expect(catalogReads, 0);
        expect(find.textContaining('phút học tiếp'), findsNothing);
        expect(find.text('Bài chưa xác minh tiến độ'), findsNothing);
        expect(find.textContaining('Học trong'), findsNothing);
        expect(
          find.textContaining('Chưa đọc được học liệu hoặc tiến độ Ngữ pháp.'),
          findsOneWidget,
        );
        expect(
          find.text('Ôn thẻ đến hạn'),
          fixture.dueCards > 0 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('5/10 phút đề xuất'),
          fixture.dueCards > 0 ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('retry reads fresh completion before resuming a checkpoint', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('progress-retry-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final repo = _PlanRepo(modules: const [
      MaterialModuleProgress(MaterialModule.grammar, [], error: 'offline'),
    ]);
    var checkpointReads = 0;
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: repo,
        grammarCheckpointLoader: () async {
          checkpointReads++;
          return checkpoint;
        },
        planGrammarLoader: () async {
          fail('A valid resumed session must not also schedule new lessons.');
        },
      ),
    ));
    await tester.pumpAndSettle();

    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(checkpointReads, 0);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);

    // Recovery must actually read the repository, not reuse the failed snapshot.
    repo.modules = const [MaterialModuleProgress(MaterialModule.grammar, [])];
    final retry = find.text('Làm mới gợi ý');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(checkpointReads, 1);
    expect(find.text('10/10 phút đề xuất'), findsOneWidget);
    expect(find.text('Dành 5 phút học tiếp'), findsOneWidget);
    expect(
      find.textContaining('Chưa đọc được học liệu hoặc tiến độ Ngữ pháp.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('real corrupted local completion is unknown until repaired', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('local-completion-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));

    final checkpointRepo = GrammarStudyCheckpointRepository();
    await checkpointRepo.saveDraft(
      lessonId: checkpoint.lessonId,
      snapshot: jsonEncode({
        checkpoint.subtopicId: {
          'answers': {'0': 1},
          'content': 'fixture',
          'position': 1,
          'submitted': false,
          'finished': false,
        },
      }),
      active: checkpoint,
    );
    expect((await checkpointRepo.load())?.lessonId, checkpoint.lessonId);

    final progress = FlashcardProgressService();
    await progress.saveDeckCheckpoint('A1', wordIds: [1], index: 0);
    await progress.recordStudyResponse(
      word: EduWord(
        id: 1,
        title: 'Fixture',
        viword: 'Từ',
        description: '',
        videscription: '',
        transcription: '',
        example: '',
        level: 'A1',
      ),
      deckId: 'A1',
      totalCards: 1,
      cardIndex: 0,
      isMastered: false,
      studyMode: true,
      completesSession: true,
    );

    // Missing storage is the valid initial empty set; malformed stored data
    // instead makes just Grammar completion unavailable.
    const completedKey = 'studydeck_all_completed_lessons_v1';
    final storage = UserScopedStorage();
    final repo = _LocalPlanRepo();
    MaterialModuleProgress grammar(MaterialProgressSnapshot data) =>
        data.modules.singleWhere((m) => m.module == MaterialModule.grammar);
    expect(await RoadmapProgressService().getAllCompletedLessonIds(), isEmpty);
    final initial = await repo.load();
    expect(grammar(initial).error, isNull);
    expect(initial.dueCards, 1);
    await storage.run(
      () async => (await storage.open()).setString(completedKey, 'invalid'),
    );
    final malformed = await repo.load();
    expect(grammar(malformed).error, isNotNull);
    expect(malformed.dueCards, 1);

    var catalogReads = 0;
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: repo,
        planGrammarLoader: () async {
          catalogReads++;
          return const [
            StudyPlanLesson(
              id: 'grammar-fixture',
              title: 'Không đề xuất lại bài đã hoàn thành',
              skill: 'grammar',
              minutes: 5,
            ),
          ];
        },
      ),
    ));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.text('Dành 5 phút · 1 thẻ đến hạn đã lưu. Kiểm tra thẻ có thể ôn khi mở.'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(find.textContaining('phút học tiếp'), findsNothing);
    expect(catalogReads, 0);

    // Recovery records the lesson as completed. The still-present old draft
    // cannot become a resume or new lesson suggestion.
    await storage.run(() async => (await storage.open())
        .setStringList(completedKey, [checkpoint.lessonId]));
    final retry = find.text('Làm mới gợi ý');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(catalogReads, 1);
    expect(find.text('Dành 5 phút · 1 thẻ đến hạn đã lưu. Kiểm tra thẻ có thể ôn khi mở.'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(find.textContaining('phút học tiếp'), findsNothing);
    expect(find.text('Không đề xuất lại bài đã hoàn thành'), findsNothing);
    expect((await checkpointRepo.load())?.lessonId, checkpoint.lessonId);
    expect(tester.takeException(), isNull);
  });

  for (final fixture in [
    (goal: 'Luyện thi IELTS', skills: <String>[], allowGrammar: true, width: 320.0),
    (goal: 'Giao tiếp', skills: <String>[], allowGrammar: true, width: 390.0),
    (goal: 'Luyện thi IELTS', skills: null, allowGrammar: false, width: 390.0),
    (goal: 'Giao tiếp', skills: ['reading'], allowGrammar: false, width: 320.0),
    (goal: 'Giao tiếp', skills: ['grammar'], allowGrammar: true, width: 390.0),
  ]) {
    testWidgets(
      'saved priority overrides goal fallback: ${fixture.goal}/${fixture.skills}',
      (tester) async {
        tester.view.physicalSize = Size(fixture.width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('plan-priority-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('roadmap.goal', fixture.goal);
          await prefs.setInt('roadmap.minutes', 10);
          final skills = fixture.skills;
          if (skills != null) await prefs.setStringList('roadmap.skills', skills);
        });

        var checkpointReads = 0;
        var catalogReads = 0;
        await tester.pumpWidget(MaterialApp(
          home: MaterialRoadmapScreen(
            repository: _PlanRepo(),
            grammarCheckpointLoader: () async {
              checkpointReads++;
              return null;
            },
            planGrammarLoader: () async {
              catalogReads++;
              return const [
                StudyPlanLesson(
                  id: 'eligible-fixture',
                  title: 'Bài có thời lượng đã xác minh',
                  skill: 'grammar',
                  minutes: 5,
                ),
              ];
            },
          ),
        ));
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();
        expect(checkpointReads, fixture.allowGrammar ? 1 : 0);
        expect(catalogReads, fixture.allowGrammar ? 1 : 0);
        expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
        expect(
          find.text('Bài có thời lượng đã xác minh'),
          fixture.allowGrammar ? findsOneWidget : findsNothing,
        );
        // A selected Reading skill now uses the remaining five-minute
        // timebox for the playable original exercise, not Grammar.
        final wantsReading = fixture.skills?.contains('reading') == true;
        expect(find.text('Dành 5 phút luyện đọc'),
            wantsReading ? findsOneWidget : findsNothing);
        expect(
          find.text(fixture.allowGrammar || wantsReading
              ? '10/10 phút đề xuất'
              : '5/10 phút đề xuất'),
          findsOneWidget,
        );
        // Planning is read-only: never persist defaults or change the goal.
        final saved = await storage.run(() async {
          final prefs = await storage.open();
          return (prefs.getString('roadmap.goal'),
              prefs.getStringList('roadmap.skills'));
        });
        expect(saved.$1, fixture.goal);
        expect(saved.$2, fixture.skills);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('clearing a priority in the edit sheet survives refresh and reopen',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('plan-edit-priority-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('roadmap.goal', 'Giao tiếp');
      await prefs.setInt('roadmap.minutes', 10);
      await prefs.setStringList('roadmap.skills', ['speaking']);
    });

    var catalogReads = 0;
    Widget page() => MaterialApp(
          home: MaterialRoadmapScreen(
            repository: _PlanRepo(),
            grammarCheckpointLoader: () async => null,
            planGrammarLoader: () async {
              catalogReads++;
              return const [
                StudyPlanLesson(
                  id: 'after-clear',
                  title: 'Bài được gợi ý sau khi bỏ ưu tiên',
                  skill: 'grammar',
                  minutes: 5,
                ),
              ];
            },
          ),
        );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tap(find.text('Xem gợi ý hôm nay'));
    expect(catalogReads, 0);

    await tap(find.byTooltip('Chỉnh kế hoạch'));
    final speaking = find.widgetWithText(FilterChip, 'Nói');
    expect(tester.widget<FilterChip>(speaking).selected, isTrue);
    await tap(speaking);
    expect(tester.widget<FilterChip>(speaking).selected, isFalse);
    await tap(find.text('Lưu kế hoạch'));

    await tap(find.text('Xem gợi ý hôm nay'));
    expect(catalogReads, 1);
    expect(find.text('Bài được gợi ý sau khi bỏ ưu tiên'), findsOneWidget);
    await tap(find.text('Làm mới gợi ý'));
    expect(catalogReads, 2);
    expect(find.text('Bài được gợi ý sau khi bỏ ưu tiên'), findsOneWidget);

    final saved = await storage.run(() async {
      final prefs = await storage.open();
      return (prefs.getString('roadmap.goal'),
          prefs.getStringList('roadmap.skills'));
    });
    expect(saved.$1, 'Giao tiếp');
    expect(saved.$2, isEmpty);

    // Close and reopen the screen to exercise the actual saved preferences.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tap(find.text('Xem gợi ý hôm nay'));
    expect(catalogReads, 3);
    expect(find.text('Bài được gợi ý sau khi bỏ ưu tiên'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains the remaining time when no new Grammar lesson fits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('budget-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: _PlanRepo(),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => const [
          StudyPlanLesson(
            id: 'published-lesson',
            title: 'Bài dài hơn quỹ phút',
            skill: 'grammar',
            minutes: 35,
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();

    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(
      find.text('Còn 5 phút. Bài Ngữ pháp mới ngắn nhất cần khoảng 35 phút.'),
      findsOneWidget,
    );
    expect(find.text('Bài dài hơn quỹ phút'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows real proposed activity and opens its lesson route', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final router = GoRouter(
      initialLocation: '/profile/roadmap',
      routes: [
        GoRoute(
          path: '/profile/roadmap',
          builder: (_, __) => MaterialRoadmapScreen(
            repository: _PlanRepo(),
            planGrammarLoader: () async => const [
              StudyPlanLesson(
                id: 'real-fixture',
                title: 'Bài ngữ pháp mẫu',
                skill: 'grammar',
                minutes: 5,
              ),
            ],
          ),
        ),
        GoRoute(
          path: '/grammar/lesson',
          builder: (_, state) =>
              Scaffold(body: Text((state.extra as Map)['lessonId'] as String)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    final lesson = find.text('Bài ngữ pháp mẫu');
    expect(lesson, findsOneWidget);
    await tester.ensureVisible(lesson);
    await tester.tap(lesson);
    await tester.pumpAndSettle();
    expect(find.text('real-fixture'), findsOneWidget);
  });

  testWidgets('ambiguous catalog identity does not offer either duration', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('conflicting-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: _PlanRepo(),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => const [
          StudyPlanLesson(
            id: 'same-identity',
            title: 'Bài có hai thời lượng',
            skill: 'grammar',
            minutes: 4,
          ),
          StudyPlanLesson(
            id: 'same-identity',
            title: 'Bài có hai thời lượng',
            skill: 'grammar',
            minutes: 35,
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(find.text('Bài có hai thời lượng'), findsNothing);
    expect(find.textContaining('Chưa lưu thành lịch.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
