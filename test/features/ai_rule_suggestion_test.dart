import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_rule_suggestion.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_rule_suggestion_panel.dart';
import 'package:studydeck_ai/features/learning/vocabulary_topic_launch.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

AiRuleSuggestion _candidate(String id) => AiRuleSuggestion(
      recommendation: EntryCheckRecommendation(
        FirstLessonSuggestion(
          id: id,
          title: 'Bài $id',
          route: '/grammar/lesson',
          extra: {'lessonId': id, 'initialSubtopicIndex': 0},
        ),
        'Gợi ý theo chủ điểm hiện có.',
      ),
    );

// Mirrors production VocabularyTopicLoader's replacement lifecycle: the
// original pushed loader is not the route the learner eventually pops.
class _ReplacingVocabularyLoader extends StatefulWidget {
  const _ReplacingVocabularyLoader(this.extra);
  final Object? extra;

  @override
  State<_ReplacingVocabularyLoader> createState() =>
      _ReplacingVocabularyLoaderState();
}

class _ReplacingVocabularyLoaderState extends State<_ReplacingVocabularyLoader> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.pushReplacement('/flashcard-review', extra: widget.extra);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
      body: Text('Đang tải bộ từ fixture'));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ai-rule-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<GoRouter> render(
    WidgetTester tester, {
    required Future<AiRuleSuggestion> Function(UserLease) loader,
    void Function(Object?)? onOpen,
    double width = 390,
    bool dark = false,
    double textScale = 1.5,
    GlobalKey? shotKey,
    bool replaceVocabularyLoader = false,
    Future<void> Function()? onQuizReceipt,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final router = GoRouter(
      initialLocation: '/recommendation',
      routes: [
        GoRoute(
          path: '/recommendation',
          builder: (_, __) => AiToolDetailScreen(
              tool: AiTool.recommendation, ruleSuggestionLoader: loader),
        ),
        GoRoute(
          path: '/ai',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/recommendation'),
              child: const Text('Mở lại gợi ý'),
            ),
          ),
        ),
        GoRoute(path: '/', builder: (_, __) => const Text('Trang chủ fixture')),
        GoRoute(
            path: '/learning',
            builder: (_, __) => const Text('Học tập fixture')),
        GoRoute(
          path: '/ielts-topic',
          builder: (_, state) {
            if (replaceVocabularyLoader) {
              return _ReplacingVocabularyLoader(state.extra);
            }
            onOpen?.call(state.extra);
            return const Text('Bộ từ fixture');
          },
        ),
        GoRoute(
          path: '/flashcard-review',
          builder: (context, state) {
            onOpen?.call(state.extra);
            return Scaffold(body: Column(children: [
              const Text('Bộ từ fixture'),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) {
                    var submitted = false;
                    return StatefulBuilder(builder: (quizContext, update) =>
                      Scaffold(body: Column(children: [
                        if (!submitted)
                          TextButton(onPressed: () async {
                            await onQuizReceipt?.call();
                            if (!quizContext.mounted) return;
                            update(() => submitted = true);
                          }, child: const Text('Nộp bài fixture'))
                        else ...[
                          const Text('Kết quả fixture 5/5'),
                          TextButton(onPressed: () => Navigator.of(quizContext).pop(),
                              child: const Text('Về bộ từ fixture')),
                        ],
                      ])));
                  })),
                child: const Text('Luyện từ fixture'),
              ),
            ]));
          },
        ),
        GoRoute(
          path: '/writing/practice',
          builder: (_, state) {
            onOpen?.call(state.extra);
            return const Text('Writing fixture');
          },
        ),
        GoRoute(
          path: '/grammar/lesson',
          builder: (_, state) {
            onOpen?.call(state.extra);
            return const Text('Bài học fixture');
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    if (shotKey != null && Platform.environment['AI_RULE_CAPTURE_DIR'] != null) {
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      });
    }
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: RepaintBoundary(key: shotKey, child: child!),
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> waitForReturnLookup(WidgetTester tester,
      bool Function() started) async {
    // A real Navigator pop may complete before the previous route's
    // current-state dependency rebuilds. Advance frames only until the
    // observed lookup starts; never settle an intentionally pending spinner.
    for (var i = 0; i < 60 && !started(); i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(started(), isTrue);
  }

  Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
    final dir = Platform.environment['AI_RULE_CAPTURE_DIR'];
    if (dir == null) return;
    final layer = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final img = await layer.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      img.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('rule lookup and exact route at $width dark=$dark',
          (tester) async {
        var reads = 0, opens = 0;
        Object? extra;
        final shotKey = GlobalKey();
        final prefix = '${width.toInt()}-${dark ? 'dark' : 'light'}';
        final router = await render(tester,
            width: width, dark: dark, shotKey: shotKey, loader: (lease) async {
          expect(lease.owner, 'ai-rule-fixture');
          reads++;
          return _candidate('verified');
        }, onOpen: (value) {
          opens++;
          extra = value;
        });
        expect(reads, 0); // No catalog lookup on simply viewing the detail.
        expect(find.textContaining('Xếp hạng do AI chưa khả dụng'), findsNothing);
        expect(find.text('Gợi ý theo mục tiêu và tiến độ học của bạn.'), findsOneWidget);
        expect(find.text('Tự chọn học liệu'), findsNothing);
        await tester.ensureVisible(find.text('Tìm bài gợi ý'));
        await tester.pumpAndSettle();
        await capture(tester, shotKey, '$prefix-lookup');
        await tap(tester, 'Tìm bài gợi ý');
        expect(reads, 1);
        expect(find.text('Bài phù hợp nhất'), findsOneWidget);
        expect(find.text('Ngữ pháp'), findsOneWidget);
        expect(find.text('Bài verified'), findsOneWidget);
        expect(find.text('Gợi ý theo chủ điểm hiện có.'), findsOneWidget);
        expect(find.text('Tự chọn học liệu'), findsNothing);
        expect(find.byType(Card), findsNothing); // one themed hero, not an intro card
        expect(find.text('Gợi ý theo mục tiêu và tiến độ học của bạn.'), findsNothing);
        final action = find.widgetWithText(FilledButton, 'Học ngay');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final rect = tester.getRect(action);
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.left, greaterThanOrEqualTo(8));
        expect(rect.right, lessThanOrEqualTo(width - 8));
        await capture(tester, shotKey, '$prefix-result');
        final callback = tester.widget<FilledButton>(action).onPressed!;
        callback();
        callback();
        await tester.pumpAndSettle();
        expect(reads, 2); // Recheck, not stale route data.
        expect(opens, 1);
        final args = Map<String, dynamic>.from(extra! as Map);
        final launchLease = args.remove('launchLease') as UserLease;
        expect(launchLease.owner, 'ai-rule-fixture');
        expect(launchLease.isCurrent, isTrue);
        expect(args, {'lessonId': 'verified', 'initialSubtopicIndex': 0});
        expect(find.text('Bài học fixture'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(reads, 3); // Exactly one fresh lookup on return.
        expect(opens, 1); // Never automatically open another lesson.
        expect(find.text('Bài verified'), findsOneWidget);
        expect(find.text('Kiểm tra gợi ý lại'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (width, dark, scale) in [
    (320.0, false, 2.0), (320.0, true, 2.0),
    (390.0, false, 1.0), (390.0, true, 1.0),
  ]) {
    testWidgets('Recommendation hero preserves exact score reason at $width dark=$dark scale=$scale',
        (tester) async {
      final shotKey = GlobalKey();
      const reason = 'Lần làm bài Ngữ pháp gần đây, bạn đúng 43/45 câu '
          'ở phần “Collective Nouns”. Ôn lại phần này.';
      var opens = 0;
      await render(tester, width: width, dark: dark, textScale: scale,
          shotKey: shotKey,
          loader: (_) async => const AiRuleSuggestion(
            recommendation: EntryCheckRecommendation(
              FirstLessonSuggestion(id: 'nouns-fixture',
                  title: 'Collective Nouns', route: '/grammar/lesson',
                  extra: {'lessonId': 'nouns-fixture'}),
              reason,
            ),
          ),
          onOpen: (_) => opens++);
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.text('Bài phù hợp nhất'), findsOneWidget);
      expect(find.text('Collective Nouns'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      expect(find.textContaining('43/45'), findsOneWidget);
      expect(find.text('Ngữ pháp'), findsOneWidget);
      expect(find.text('Tự chọn học liệu'), findsNothing);
      expect(find.text('Học ngay'), findsOneWidget);
      expect(find.text('Kiểm tra gợi ý lại'), findsOneWidget);
      expect(opens, 0);
      expect(tester.takeException(), isNull);
      if (width == 390) {
        // Capture from the real widget; data itself is a controlled fixture.
        await capture(tester, shotKey, '390-${dark ? 'dark' : 'light'}-score-reason');
      }
      await tap(tester, 'Học ngay');
      expect(opens, 1);
      expect(find.text('Bài học fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    for (final replaced in [false, true]) {
    testWidgets('return adapts to actual new vocabulary receipt at $width'
        '${replaced ? " through replaced loader and nested quiz" : ""}',
        (tester) async {
      await RoadmapPreferencesService().save(
          goal: 'Xây nền tảng', minutes: 15, skills: {'cefr'});
      final repository = VocabularyPracticeScoreRepository();
      final now = DateTime.now().toUtc();
      const kind = VocabularyPracticeKind.cefr;
      VocabularyPracticeScore score(String id, String deck, int correct,
              DateTime completedAt) =>
          VocabularyPracticeScore(
              attemptId: id, deckId: deck, kind: kind,
              correct: correct, total: 5, completedAt: completedAt);
      // The latest A1 result needs review; the older A2 receipt is also
      // eligible. Real repository read and actual ranking policy, not a
      // preprogrammed result sequence or invented learning outcome.
      await repository.record(score(
          'a2-old', 'A2', 2, now.subtract(const Duration(days: 1))));
      await repository.record(score(
          'a1-recent', 'A1', 1, now.subtract(const Duration(minutes: 2))));
      const release = 'current-source-fixture';
      final summaries = [
        for (final (index, code) in ['A1', 'A2'].indexed)
          VocabularyTopicSummary(
              courseId: 'combined-cefr', collection: VocabularyCollection.cefr,
              lessonId: 'combined-cefr-$code', title: 'Current CEFR $code',
              orderIndex: index, cefrLevel: code,
              releaseDescription: release),
      ];
      var reads = 0, opens = 0;
      final router = await render(tester, width: width, dark: dark,
          replaceVocabularyLoader: replaced,
          onQuizReceipt: () => repository.record(score('a1-new-good', 'A1', 5, now)),
          loader: (lease) {
        reads++;
        return loadAiRuleSuggestion(lease, recommendationForDecks: (decks) =>
            RecommendationService(
              vocabularyReview: (allowed) =>
                  VocabularyReviewRecommendation(
                    decks: decks,
                    readCefrPage: (offset) async {
                      expect(offset, 0);
                      return VocabularyCatalogPage(
                          items: summaries, totalTopics: summaries.length,
                          nextOffset: null, releaseDescription: release);
                    },
                    readTopic: (summary) async => {
                      'id': summary.cefrLevel!,
                      'title': summary.title,
                      'catalog_preview': false,
                      'catalog_lesson_id': summary.lessonId,
                      'catalog_collection': summary.collection.name,
                      'review_status': 'approved',
                      'words': [
                        for (var i = 1; i <= 5; i++)
                          {'id': i, 'title': 'Word $i', 'viword': 'Từ $i'},
                      ],
                    },
                  ).suggest(allowed),
            ));
      }, onOpen: (_) => opens++);
      expect(reads, 0);
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.text('Current CEFR A1'), findsOneWidget);
      expect(find.textContaining('1/5'), findsOneWidget);
      await tap(tester, 'Học ngay');
      expect(find.text('Bộ từ fixture'), findsOneWidget);
      expect(reads, 2);
      expect(opens, 1);
      // The replacement case completes and returns from a nested quiz route.
      // The fixture's real local receipt writer is the only write.
      if (replaced) {
        await tap(tester, 'Luyện từ fixture');
        await tester.pump(AiRuleSuggestionPanel.lookupTimeout +
            const Duration(seconds: 1));
        expect(reads, 2);
        await tap(tester, 'Nộp bài fixture');
        expect(find.text('Kết quả fixture 5/5'), findsOneWidget);
        await tap(tester, 'Về bộ từ fixture');
        expect(find.text('Bộ từ fixture'), findsOneWidget);
        expect(reads, 2);
      } else {
        await repository.record(score('a1-new-good', 'A1', 5, now));
      }
      final before = (await repository.readHistory(kind))
          .map((row) => row.toJson()).toList();
      router.pop();
      await tester.pumpAndSettle();
      expect(reads, 3);
      expect(opens, 1);
      expect(find.text('Current CEFR A1'), findsNothing);
      expect(find.text('Current CEFR A2'), findsOneWidget);
      expect(find.textContaining('2/5'), findsOneWidget);
      expect((await repository.readHistory(kind))
          .map((row) => row.toJson()).toList(), before);
      // Any original push Future that resolves late must not refresh twice.
      await tester.pump(AiRuleSuggestionPanel.lookupTimeout +
          const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(reads, 3);
      expect(tester.takeException(), isNull);
    });
    }
  }

  testWidgets('return with no eligible lesson does not retain or reopen the old card',
      (tester) async {
    var reads = 0, opens = 0;
    final router = await render(tester, loader: (_) async {
      reads++;
      return reads <= 2 ? _candidate('old') : const AiRuleSuggestion();
    }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    await tap(tester, 'Học ngay');
    router.pop();
    await tester.pumpAndSettle();
    expect(reads, 3);
    expect(opens, 1);
    expect(find.text('Bài old'), findsNothing);
    expect(find.text('Học ngay'), findsNothing);
    expect(find.text('Chưa tìm được bài phù hợp từ học liệu đang khả dụng.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('return refresh times out and late result cannot overwrite retry',
      (tester) async {
    final pending = Completer<AiRuleSuggestion>();
    var reads = 0, opens = 0;
    final router = await render(tester, loader: (_) {
      reads++;
      return switch (reads) {
        1 || 2 => Future.value(_candidate('old')),
        3 => pending.future,
        _ => Future.value(_candidate('fresh')),
      };
    }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    await tap(tester, 'Học ngay');
    router.pop();
    await waitForReturnLookup(tester, () => reads == 3);
    expect(reads, 3);
    await tester.pump(AiRuleSuggestionPanel.lookupTimeout);
    await tester.pumpAndSettle();
    expect(find.text('Kiểm tra gợi ý quá lâu. Hãy thử lại.'), findsOneWidget);
    expect(find.text('Bài old'), findsNothing);
    await tap(tester, 'Kiểm tra gợi ý lại');
    pending.complete(_candidate('old'));
    await tester.pumpAndSettle();
    expect(reads, 4);
    expect(opens, 1);
    expect(find.text('Bài fresh'), findsOneWidget);
    expect(find.text('Bài old'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account switches during lesson do not read or show old return data',
      (tester) async {
    var reads = 0, opens = 0;
    final router = await render(tester,
        loader: (_) async {
          reads++;
          return _candidate('old-owner');
        }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    await tap(tester, 'Học ngay');
    UserScope.instance.selectForTesting('new-owner');
    UserScope.instance.selectForTesting('ai-rule-fixture');
    router.pop();
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(opens, 1);
    expect(find.text('Bài old-owner'), findsNothing);
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account switch during return refresh discards late result',
      (tester) async {
    final pending = Completer<AiRuleSuggestion>();
    var reads = 0, opens = 0;
    final router = await render(tester, loader: (_) {
      reads++;
      return reads <= 2 ? Future.value(_candidate('old-owner')) : pending.future;
    }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    await tap(tester, 'Học ngay');
    router.pop();
    await waitForReturnLookup(tester, () => reads == 3);
    expect(reads, 3);
    UserScope.instance.selectForTesting('other-owner');
    UserScope.instance.selectForTesting('ai-rule-fixture');
    pending.complete(_candidate('old-owner'));
    await tester.pumpAndSettle();
    expect(opens, 1);
    expect(find.text('Bài old-owner'), findsNothing);
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final drift in [false, true]) {
      testWidgets('ranked new Writing exact reconstruction $width drift=$drift',
          (tester) async {
        var reads = 0, checks = 0, opens = 0;
        await render(tester, width: width, dark: width == 390,
            loader: (lease) async {
          reads++;
          final prompt = WritingPrompt(
              id: 'task2-new-fixture', taskType: WritingTaskType.task2,
              category: WritingCategory.opinion, categoryLabel: 'Opinion',
              title: 'Task2 fixture', promptText: drift && reads > 1
                  ? 'Changed same-ID fixture.' : 'Exact current fixture.',
              minWords: 250, timeMinutes: 40, sampleEssayBand8: '');
          return AiRuleSuggestion(recommendation: EntryCheckRecommendation(
            FirstLessonSuggestion(id: prompt.id, title: prompt.title,
                route: '/writing/practice', extra: {'prompt': prompt}),
            'Hybrid theo tiến độ xác nhận.',
            revalidateHybrid: () async { checks++; return lease.isCurrent; },
          ));
        }, onOpen: (extra) {
          opens++;
          final payload = extra as Map<String, dynamic>;
          expect((payload['prompt'] as WritingPrompt).id, 'task2-new-fixture');
          expect((payload['launchLease'] as UserLease).isCurrent, isTrue);
        });
        await tap(tester, 'Tìm bài gợi ý');
        await tap(tester, 'Học ngay');
        expect(reads, 2);
        expect(checks, drift ? 0 : 2);
        expect(opens, drift ? 0 : 1);
        if (drift) {
          expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
        } else {
          expect(find.text('Writing fixture'), findsOneWidget);
        }
      });
    }
  }

  testWidgets('source-backed Writing recommendation keeps launch owner', (tester) async {
    final owner = UserScope.instance.capture();
    Object? opened;
    await render(tester,
      loader: (_) async => const AiRuleSuggestion(
        recommendation: EntryCheckRecommendation(
          FirstLessonSuggestion(
            id: 'cloud-writing', title: 'Writing catalog lesson',
            route: '/writing/practice', extra: {'promptId': 'cloud-writing'},
          ),
          'Current catalog lesson',
        ),
      ),
      onOpen: (value) => opened = value,
    );
    await tester.ensureVisible(find.text('Tìm bài gợi ý'));
    await tester.tap(find.text('Tìm bài gợi ý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Học ngay'));
    await tester.tap(find.text('Học ngay'));
    await tester.pumpAndSettle();
    expect(find.text('Writing fixture'), findsOneWidget);
    final payload = opened as Map<String, dynamic>;
    expect(payload['promptId'], 'cloud-writing');
    final lease = payload['launchLease'] as UserLease;
    expect(lease.owner, owner.owner);
    expect(lease.generation, owner.generation);
    expect(lease.isCurrent, isTrue);
  });

  testWidgets('retired source result is never offered as a lesson', (tester) async {
    var opens = 0;
    await render(tester,
      loader: (_) async => const AiRuleSuggestion(
        recommendation: EntryCheckRecommendation(
          FirstLessonSuggestion(
            id: 'retired', title: 'Retired bundled lesson',
            route: '/reading/studydeck-practice',
          ),
          'Old receipt',
        ),
      ),
      onOpen: (_) => opens++,
    );
    final findButton = find.text('Tìm bài gợi ý');
    await tester.ensureVisible(findButton);
    await tester.tap(findButton);
    await tester.pumpAndSettle();
    expect(find.text('Retired bundled lesson'), findsNothing);
    expect(find.text('Học ngay'), findsNothing);
    expect(find.text('Chưa tìm được bài phù hợp từ học liệu đang khả dụng.'), findsOneWidget);
    expect(find.text('Tự chọn học liệu'), findsNothing);
    expect(opens, 0);
  });

  testWidgets('changed result cannot auto-open another lesson',
      (tester) async {
    var reads = 0, opens = 0;
    await render(tester, loader: (_) async {
      reads++;
      return _candidate(reads == 1 ? 'first' : 'second');
    }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    await tap(tester, 'Học ngay');
    expect(opens, 0);
    expect(find.text('Bài second'), findsOneWidget);
    expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
    await tap(tester, 'Học ngay');
    expect(opens, 1);
  });

  testWidgets('failed content lookup and priority reservation are retryable',
      (tester) async {
    var reads = 0;
    final router = await render(tester, loader: (_) async {
      reads++;
      if (reads == 1) throw StateError('fixture unavailable');
      return const AiRuleSuggestion(priorityAction: true);
    });
    await tap(tester, 'Tìm bài gợi ý');
    expect(find.textContaining('Chưa đọc được dữ liệu'), findsOneWidget);
    await tap(tester, 'Kiểm tra gợi ý lại');
    expect(find.text('Ưu tiên học tiếp hoặc ôn đến hạn'), findsOneWidget);
    expect(find.text('Học ngay'), findsNothing);
    await tap(tester, 'Về Trang chủ');
    expect(router.state.uri.path, '/');
    expect(find.text('Trang chủ fixture'), findsOneWidget);
  });

  testWidgets('late lookup cannot expose result to another account',
      (tester) async {
    final done = Completer<AiRuleSuggestion>();
    var opens = 0;
    await render(tester, loader: (_) => done.future, onOpen: (_) => opens++);
    final findButton = find.text('Tìm bài gợi ý');
    await tester.ensureVisible(findButton);
    await tester.tap(findButton);
    await tester.pump();
    expect(find.text('Đang kiểm tra học liệu…'), findsOneWidget);
    UserScope.instance.selectForTesting('different-owner');
    done.complete(_candidate('private'));
    await tester.pumpAndSettle();
    expect(find.text('Bài private'), findsNothing);
    expect(find.text('Học ngay'), findsNothing);
    expect(opens, 0);
    expect(tester.takeException(), isNull);
  });

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Hybrid same public ID cannot open changed source at $width',
        (tester) async {
      const summary = VocabularyTopicSummary(
        collection: VocabularyCollection.cefr,
        courseId: 'fixture-course',
        lessonId: 'fixture-vocabulary',
        title: 'Bộ từ đã xác minh',
        orderIndex: 0,
        releaseDescription: 'Fixture release',
        cefrLevel: 'A1',
      );
      int currentSource = 1, reads = 0;
      final validated = <int>[];
      final opened = <Object?>[];
      final owner = UserScope.instance;
      await render(tester, width: width, dark: dark, loader: (lease) async {
        reads++;
        // The same lesson ID/title/release/route remains visible, but its
        // canonical word membership changes during the fresh tap lookup.
        if (reads == 2) currentSource = 2;
        final captured = currentSource;
        return AiRuleSuggestion(recommendation: EntryCheckRecommendation(
          FirstLessonSuggestion(id: summary.lessonId, title: summary.title,
              route: '/ielts-topic', extra: summary),
          'Hybrid theo dữ liệu học hiện có.',
          revalidateHybrid: () async {
            validated.add(captured);
            return lease.isCurrent && captured == currentSource;
          },
        ));
      }, onOpen: opened.add);
      await tap(tester, 'Tìm bài gợi ý');
      await tap(tester, 'Học ngay');
      expect(validated, [2, 1]);
      expect(opened, isEmpty);
      expect(find.text('Bộ từ fixture'), findsNothing);
      expect(find.text('Gợi ý đã thay đổi. Hãy xem lại trước khi mở bài.'),
          findsOneWidget);
      await tap(tester, 'Kiểm tra gợi ý lại');
      await tap(tester, 'Học ngay');
      expect(validated, [2, 1, 2, 2]);
      expect(opened.single, isA<VocabularyTopicLaunch>());
      expect((opened.single as VocabularyTopicLaunch).lease.owner,
          owner.capture().owner);
      expect(find.text('Bộ từ fixture'), findsOneWidget);
    });

    testWidgets('Hybrid guard cannot open after account switch at $width',
        (tester) async {
      final scope = UserScope.instance;
      final waiting = Completer<bool>();
      int reads = 0, oldChecks = 0, opens = 0;
      await render(tester, width: width, dark: dark, loader: (lease) async {
        final turn = ++reads;
        return AiRuleSuggestion(recommendation: EntryCheckRecommendation(
          const FirstLessonSuggestion(id: 'hybrid-vocabulary',
              title: 'Bộ từ đã xác minh', route: '/ielts-topic'),
          'Hybrid theo dữ liệu học hiện có.',
          revalidateHybrid: () {
            if (turn == 1) {
              oldChecks++;
              return waiting.future;
            }
            return Future.value(lease.isCurrent);
          },
        ));
      }, onOpen: (_) => opens++);
      await tap(tester, 'Tìm bài gợi ý');
      final target = find.text('Học ngay');
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump();
      expect(oldChecks, 1);
      scope.selectForTesting('different-owner');
      waiting.complete(true);
      await tester.pumpAndSettle();
      expect(opens, 0);
      expect(find.text('Bộ từ fixture'), findsNothing);
      expect(find.text('Bộ từ đã xác minh'), findsNothing);
    });
  }

  testWidgets('expired accepted callback cannot recheck or open',
      (tester) async {
    var reads = 0, opens = 0;
    await render(tester,
        loader: (_) async {
          reads++;
          return _candidate('private');
        },
        onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    final action = find.widgetWithText(FilledButton, 'Học ngay');
    final stale = tester.widget<FilledButton>(action).onPressed!;
    UserScope.instance.selectForTesting('different-owner');
    stale();
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(opens, 0);
    expect(find.text('Bài private'), findsNothing);
  });

  testWidgets('hung pre-ranking private read times out and late result stays hidden',
      (tester) async {
    await RoadmapPreferencesService().save(
        goal: 'Xây nền tảng', minutes: 15, skills: {'grammar'});
    // Hold the actual storage queue: loadAiRuleSuggestion cannot even read
    // preferences, so the ranker's own 12-second deadline has not started.
    final entered = Completer<void>();
    final release = Completer<void>();
    final holding = UserScopedStorage().run(() async {
      entered.complete();
      await release.future;
    });
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    await tester.pump();
    await entered.future;
    var reads = 0, catalogReads = 0;
    final oldFinished = Completer<void>();
    await render(tester, loader: (lease) async {
      final turn = ++reads;
      try {
        return await loadAiRuleSuggestion(
          lease,
          recommendationForDecks: (_) => RecommendationService(
            recommender: EntryCheckRecommender(
              catalog: (kind) async {
                expect(kind, 'grammar');
                catalogReads++;
                return [
                  {
                    'id': turn == 1 ? 'late' : 'fresh',
                    'title': turn == 1 ? 'Bài cũ' : 'Bài mới',
                    'durationMinutes': 15,
                    'review_status': 'approved',
                  }
                ];
              },
            ),
          ),
        );
      } finally {
        if (turn == 1) oldFinished.complete();
      }
    });
    final findButton = find.text('Tìm bài gợi ý');
    await tester.ensureVisible(findButton);
    await tester.tap(findButton);
    await tester.pump();
    expect(reads, 1);
    expect(catalogReads, 0);
    expect(find.text('Đang kiểm tra học liệu…'), findsOneWidget);
    await tester.pump(AiRuleSuggestionPanel.lookupTimeout -
        const Duration(seconds: 1));
    expect(find.text('Đang kiểm tra học liệu…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Kiểm tra gợi ý quá lâu. Hãy thử lại.'), findsOneWidget);
    expect(find.text('Đang kiểm tra học liệu…'), findsNothing);

    release.complete();
    await holding;
    await tester.pumpAndSettle();
    expect(oldFinished.isCompleted, isTrue);
    expect(catalogReads, 1);
    expect(find.text('Bài cũ'), findsNothing);
    expect(find.text('Học ngay'), findsNothing);
    await tap(tester, 'Kiểm tra gợi ý lại');
    expect(reads, 2);
    expect(catalogReads, 2);
    expect(find.text('Bài mới'), findsOneWidget);
    expect(find.text('Bài cũ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('timed-out tap cannot route a late suggestion or stale callback',
      (tester) async {
    final old = Completer<AiRuleSuggestion>();
    var reads = 0, opens = 0;
    await render(tester, loader: (_) {
      reads++;
      return switch (reads) {
        1 => Future.value(_candidate('first')),
        2 => old.future,
        _ => Future.value(_candidate('fresh')),
      };
    }, onOpen: (_) => opens++);
    await tap(tester, 'Tìm bài gợi ý');
    final action = find.widgetWithText(FilledButton, 'Học ngay');
    final stale = tester.widget<FilledButton>(action).onPressed!;
    stale();
    stale();
    await tester.pump();
    expect(reads, 2);
    expect(opens, 0);
    await tester.pump(AiRuleSuggestionPanel.lookupTimeout);
    await tester.pumpAndSettle();
    expect(find.text('Kiểm tra bài gợi ý quá lâu. Hãy kiểm tra lại.'),
        findsOneWidget);
    expect(find.text('Bài first'), findsNothing);
    expect(action, findsNothing);

    await tap(tester, 'Kiểm tra gợi ý lại');
    expect(find.text('Bài fresh'), findsOneWidget);
    expect(reads, 3);
    old.complete(_candidate('first'));
    stale();
    await tester.pumpAndSettle();
    expect(reads, 3);
    expect(opens, 0);
    expect(find.text('Bài fresh'), findsOneWidget);
    expect(find.text('Bài first'), findsNothing);
    await tap(tester, 'Học ngay');
    expect(reads, 4);
    expect(opens, 1);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('expired recommendation can return and reopen for new owner at $width',
        (tester) async {
      final scope = UserScope.instance;
      final owners = <String?>[];
      var opens = 0;
      final router = await render(tester, width: width, loader: (lease) async {
        owners.add(lease.owner);
        return _candidate(lease.owner!);
      }, onOpen: (_) => opens++);
      await tap(tester, 'Tìm bài gợi ý');
      expect(owners, ['ai-rule-fixture']);
      expect(find.text('Bài ai-rule-fixture'), findsOneWidget);
      expect(find.text('Tự chọn học liệu'), findsNothing);
      final staleRefresh = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Kiểm tra gợi ý lại')).onPressed!;
      final staleOpen = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Học ngay')).onPressed!;

      scope.selectForTesting('different-owner');
      staleRefresh();
      staleOpen();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/recommendation');
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Đăng nhập để xem gợi ý theo thiết lập của bạn.'), findsNothing);
      expect(find.text('Tự chọn học liệu'), findsNothing);
      expect(find.text('Bài ai-rule-fixture'), findsNothing);
      expect(find.text('Tìm bài gợi ý'), findsNothing);
      expect(opens, 0);

      // Even A -> B -> A must not resurrect the original owner lease.
      scope.selectForTesting('ai-rule-fixture');
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      scope.selectForTesting('different-owner');
      final recovery = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Về không gian AI')).onPressed!;
      recovery();
      recovery();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ai');
      await tap(tester, 'Mở lại gợi ý');
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsNothing);
      expect(find.text('Tìm bài gợi ý'), findsOneWidget);
      expect(find.text('Bài ai-rule-fixture'), findsNothing);
      recovery(); // Disposed callback has no effect on fresh detail.
      await tester.pumpAndSettle();
      expect(find.text('Tìm bài gợi ý'), findsOneWidget);
      expect(find.text('Mở lại gợi ý'), findsNothing);
      await tap(tester, 'Tìm bài gợi ý');
      expect(owners, ['ai-rule-fixture', 'different-owner']);
      expect(find.text('Bài different-owner'), findsOneWidget);
      await tap(tester, 'Học ngay');
      expect(owners, ['ai-rule-fixture', 'different-owner', 'different-owner']);
      expect(opens, 1);
      expect(find.text('Bài học fixture'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      // Exercise the same recovery from a detail pushed by the AI tab:
      // release the old reservation before switching to the existing tab.
      scope.selectForTesting('third-owner');
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      await tap(tester, 'Về không gian AI');
      expect(router.state.uri.path, '/ai');
      expect(find.text('Mở lại gợi ý'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final collection in [VocabularyCollection.cefr, VocabularyCollection.ieltsLegacy]) {
    testWidgets('Vocabulary rule route binds only the current source lease: ${collection.name}',
        (tester) async {
      final scope = UserScope.instance;
      final pending = Completer<AiRuleSuggestion>();
      final summary = VocabularyTopicSummary(
        collection: collection,
        courseId: 'fixture-course',
        lessonId: 'fixture-vocabulary',
        title: 'Bộ từ đã xác minh',
        orderIndex: 0,
        releaseDescription: 'Fixture release',
        cefrLevel: collection.isCefr ? 'A1' : null,
      );
      final candidate = AiRuleSuggestion(recommendation: EntryCheckRecommendation(
        FirstLessonSuggestion(id: summary.lessonId, title: summary.title,
          route: '/ielts-topic', extra: summary),
        'Gợi ý theo chủ điểm hiện có.',
      ));
      final owners = <String?>[];
      final launches = <Object?>[];
      await render(tester, loader: (lease) {
        owners.add(lease.owner);
        return owners.length == 2 ? pending.future : Future.value(candidate);
      }, onOpen: launches.add);
      await tap(tester, 'Tìm bài gợi ý');
      final action = find.text('Học ngay');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      expect(owners, ['ai-rule-fixture', 'ai-rule-fixture']);
      scope.selectForTesting('new-vocabulary-owner');
      pending.complete(candidate);
      await tester.pumpAndSettle();
      expect(launches, isEmpty);
      expect(find.text('Bộ từ fixture'), findsNothing);
      await tap(tester, 'Về không gian AI');
      await tap(tester, 'Mở lại gợi ý');
      await tap(tester, 'Tìm bài gợi ý');
      await tap(tester, 'Học ngay');
      expect(owners, ['ai-rule-fixture', 'ai-rule-fixture',
        'new-vocabulary-owner', 'new-vocabulary-owner']);
      final launch = launches.single as VocabularyTopicLaunch;
      expect(launch.lease.owner, 'new-vocabulary-owner');
      expect(launch.lease.isCurrent, isTrue);
      expect(launch.collection, summary.collection);
      expect(launch.lessonId, summary.lessonId);
      expect(launch.courseId, summary.courseId);
      expect(launch.cefrLevel, summary.cefrLevel);
      expect(launch.releaseDescription, summary.releaseDescription);
      expect(candidate.recommendation!.lesson.extra, same(summary));
      expect(summary, isNot(isA<VocabularyTopicLaunch>()));
      expect(find.text('Bộ từ fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('actual guest retains catalog access without private rule lookup',
      (tester) async {
    UserScope.instance.selectForTesting(null);
    var reads = 0;
    final router = await render(tester, loader: (_) async {
      reads++;
      return _candidate('unexpected');
    });
    expect(find.text('Đăng nhập để xem gợi ý theo thiết lập của bạn.'), findsOneWidget);
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsNothing);
    expect(find.text('Về không gian AI'), findsNothing);
    expect(find.text('Tìm bài gợi ý'), findsNothing);
    await tap(tester, 'Tự chọn học liệu');
    expect(router.state.uri.path, '/learning');
    expect(reads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest catalog callback cannot cross to a new account',
      (tester) async {
    final scope = UserScope.instance;
    scope.selectForTesting(null);
    var reads = 0;
    final router = await render(tester, loader: (_) async {
      reads++;
      return _candidate('unexpected');
    });
    final staleCatalog = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Tự chọn học liệu')).onPressed!;
    scope.selectForTesting('different-owner');
    staleCatalog();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/recommendation');
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(find.text('Tự chọn học liệu'), findsNothing);
    expect(reads, 0);
    expect(tester.takeException(), isNull);
  });

  // Home ignores the historical SM2_REVIEW checkpoint and its synthetic
  // stats: it is a virtual queue, not a real resumable deck. Recommendation
  // has to use the same policy or its "Về Trang chủ" action points nowhere.
  for (final (width, virtualId) in [
    (320.0, 'SM2_REVIEW'),
    (390.0, 'sm2_review'),
  ]) {
    testWidgets(
        'virtual review checkpoint cannot suppress a real suggestion at $width',
        (tester) async {
      await RoadmapPreferencesService().save(
          goal: 'Xây nền tảng', minutes: 15, skills: {'grammar'});
      final progress = FlashcardProgressService();
      await progress.saveDeckProgress(UserDeckProgress(
        deckId: virtualId,
        totalCards: 10,
        completedCards: 1,
        status: DeckStatus.inProgress,
      ));
      // Legacy synthetic stats cannot establish a genuine due card either.
      await progress.saveCardStats('SM2_REVIEW', {
        100: CardLearningStat(
            wordId: 100, deckId: 'SM2_REVIEW', incorrectCount: 1),
      });
      expect(
          (await progress.getGlobalDueFlashcardsSummary(strict: true))
              .totalDueCount,
          0);

      var catalogReads = 0;
      Object? payload;
      await render(tester, width: width, loader: (lease) =>
          loadAiRuleSuggestion(
            lease,
            recommendationForDecks: (_) => RecommendationService(
              recommender: EntryCheckRecommender(
                catalog: (kind) async {
                  expect(kind, 'grammar');
                  catalogReads++;
                  return [
                    {
                      'id': 'eligible-grammar',
                      'title': 'Grammar eligible',
                      'durationMinutes': 15,
                      'review_status': 'approved',
                    }
                  ];
                },
              ),
            ),
          ), onOpen: (value) => payload = value);
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.text('Ưu tiên học tiếp hoặc ôn đến hạn'), findsNothing);
      expect(find.text('Grammar eligible'), findsOneWidget);
      expect(find.textContaining('Theo ưu tiên Ngữ pháp'), findsOneWidget);
      expect(catalogReads, 1);
      await tap(tester, 'Học ngay');
      expect(catalogReads, 2);
      expect(find.text('Bài học fixture'), findsOneWidget);
      final args = payload! as Map;
      expect(args['lessonId'], 'eligible-grammar');
      expect((args['launchLease'] as UserLease).isCurrent, isTrue);
      expect((await progress.getDeckProgress(virtualId))?.status,
          DeckStatus.inProgress); // read-only; preserve historical bytes.
      expect(tester.takeException(), isNull);
    });
  }


  for (final (width, sampleId, active, due) in [
    (320.0, 'SAMPLE_LIBRARY', true, false),
    (390.0, 'sample_library', false, true),
    (390.0, 'SAMPLE_LIBRARY', true, true),
  ]) {
    testWidgets('retired sample cannot suppress real suggestion at $width active=$active due=$due',
        (tester) async {
      await RoadmapPreferencesService().save(
          goal: 'Xây nền tảng', minutes: 15, skills: {'grammar'});
      final progress = FlashcardProgressService();
      // The archive scanner visits tracked decks. A reviewing checkpoint is
      // deliberately not in-progress, isolating the historical due signal.
      await progress.saveDeckProgress(UserDeckProgress(
        deckId: sampleId, totalCards: 10,
        completedCards: active ? 1 : 10,
        status: active ? DeckStatus.inProgress : DeckStatus.reviewing,
      ));
      if (due) {
        await progress.saveCardStats(sampleId, {
          501: CardLearningStat(wordId: 501, deckId: sampleId, incorrectCount: 1),
        });
      }
      final saved = (await progress.getDeckProgress(sampleId))?.toJson();
      final stats = (await progress.getCardStats(sampleId))
          .map((key, value) => MapEntry(key, value.toJson()));
      expect((await progress.getGlobalDueFlashcardsSummary(strict: true))
          .totalDueCount, due ? 1 : 0); // historical read remains intact
      expect((await progress.getGlobalDueFlashcardsSummary(
        strict: true, excludeRetiredSampleDeck: true)).totalDueCount, 0);
      var catalogReads = 0;
      Object? payload;
      await render(tester, width: width, loader: (lease) =>
          loadAiRuleSuggestion(lease, recommendationForDecks: (_) =>
              RecommendationService(recommender: EntryCheckRecommender(
                catalog: (kind) async {
                  expect(kind, 'grammar');
                  catalogReads++;
                  return [
                    {
                      'id': 'eligible-grammar',
                      'title': 'Grammar eligible',
                      'durationMinutes': 15,
                      'review_status': 'approved',
                    }
                  ];
                },
              ))), onOpen: (value) => payload = value);
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.text('Ưu tiên học tiếp hoặc ôn đến hạn'), findsNothing);
      expect(find.text('Grammar eligible'), findsOneWidget);
      expect(catalogReads, 1);
      await tap(tester, 'Học ngay');
      expect(catalogReads, 2);
      expect(find.text('Bài học fixture'), findsOneWidget);
      expect((payload! as Map)['lessonId'], 'eligible-grammar');
      expect((await progress.getDeckProgress(sampleId))?.toJson(), saved);
      expect((await progress.getCardStats(sampleId))
          .map((key, value) => MapEntry(key, value.toJson())), stats);
      expect(tester.takeException(), isNull);
    });
  }

  for (final genuineDue in [false, true]) {
    testWidgets(
        'real resume or due cards remain preferred with a virtual checkpoint (due=$genuineDue)',
        (tester) async {
      await RoadmapPreferencesService().save(
          goal: 'Xây nền tảng', minutes: 15, skills: {'grammar'});
      final progress = FlashcardProgressService();
      await progress.saveDeckProgress(UserDeckProgress(
        deckId: 'SM2_REVIEW',
        totalCards: 10,
        status: DeckStatus.inProgress,
      ));
      // A retired sample can coexist with real current due/resume evidence.
      await progress.saveDeckProgress(UserDeckProgress(
        deckId: 'SAMPLE_LIBRARY', totalCards: 10,
        status: DeckStatus.inProgress,
      ));
      await progress.saveCardStats('SAMPLE_LIBRARY', {
        900: CardLearningStat(
            wordId: 900, deckId: 'SAMPLE_LIBRARY', incorrectCount: 1),
      });
      if (genuineDue) {
        await progress.saveCardStats('A1', {
          101: CardLearningStat(
              wordId: 101, deckId: 'A1', incorrectCount: 1),
        });
      } else {
        await progress.saveDeckProgress(UserDeckProgress(
          deckId: 'A1',
          totalCards: 10,
          status: DeckStatus.inProgress,
        ));
      }
      var catalogReads = 0;
      await render(tester, loader: (lease) => loadAiRuleSuggestion(
            lease,
            recommendationForDecks: (_) {
              catalogReads++;
              return RecommendationService();
            },
          ));
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.text('Ưu tiên học tiếp hoặc ôn đến hạn'), findsOneWidget);
      expect(find.text('Học ngay'), findsNothing);
      expect(catalogReads, 0);
      await tap(tester, 'Về Trang chủ');
      expect(find.text('Trang chủ fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('lookup reads saved preferences and uses real deterministic resolver',
      () async {
    await RoadmapPreferencesService().save(
        goal: 'Xây nền tảng', minutes: 15, skills: {'grammar'});
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    final before = {for (final key in keys) key: prefs.get(key)};
    var catalogReads = 0;
    final result = await loadAiRuleSuggestion(
      UserScope.instance.capture(),
      recommendationForDecks: (_) => RecommendationService(
        recommender: EntryCheckRecommender(
          catalog: (kind) async {
            expect(kind, 'grammar');
            catalogReads++;
            return [
              {
                'id': 'fixture-grammar',
                'title': 'Grammar fixture',
                'durationMinutes': 15,
                'review_status': 'approved',
              }
            ];
          },
        ),
      ),
    );
    expect(catalogReads, 1);
    expect(result.priorityAction, isFalse);
    expect(result.recommendation?.lesson.id, 'fixture-grammar');
    expect(result.recommendation?.lesson.route, '/grammar/lesson');
    expect(result.recommendation?.lesson.extra,
        {'lessonId': 'fixture-grammar', 'initialSubtopicIndex': 0});
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
  });
}
