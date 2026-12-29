import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';
import 'material_roadmap_test.dart' show FixtureRepository;

class _Sections extends FixtureRepository {
  int reads = 0;
  bool failWriting = true;
  bool historicalIpa = false;

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async {
    reads++;
    return RoadmapProgressSnapshot({
      RoadmapSection.cefr:
          RoadmapSectionProgress.count(RoadmapProgressUnit.deckCards, 4),
      RoadmapSection.grammar: RoadmapSectionProgress.count(
          RoadmapProgressUnit.lessons, 0,
          total: 5),
      RoadmapSection.reading:
          RoadmapSectionProgress.count(RoadmapProgressUnit.submittedTests, 3),
      RoadmapSection.writing: failWriting
          ? const RoadmapSectionProgress.readFailed()
          : RoadmapSectionProgress.count(RoadmapProgressUnit.sentences, 2),
      RoadmapSection.dictation: RoadmapSectionProgress.count(
          RoadmapProgressUnit.lessons, 2),
      RoadmapSection.ipa: RoadmapSectionProgress.count(
          RoadmapProgressUnit.soundPairs, 1,
          total: historicalIpa ? null : 2),
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    UserScope.instance.selectForTesting('plan-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final roundTrip in [false, true]) {
    for (final (stage, path) in [
      ('overview', '/profile/roadmap'),
      ('module', '/profile/roadmap/cefr'),
      ('activity', '/profile/roadmap/cefr/A1'),
    ]) {
      testWidgets('Profile roadmap $stage preserves origin launch roundTrip=$roundTrip',
          (tester) async {
        tester.view.physicalSize = Size(roundTrip ? 390 : 320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = _Sections();
        await repo.flashcards.saveDeckCheckpoint('A1', wordIds: [1, 2, 3],
            index: 0, title: 'Original roadmap fixture');
        final router = GoRouter(initialLocation: '/roadmap-origin', routes: [
          GoRoute(path: '/roadmap-origin', builder: (_, __) =>
            stage == 'overview'
                ? LearningProgressScreen(loadProgress: () async =>
                    RoadmapProgressSnapshot({}))
                : MaterialRoadmapScreen(
                    repository: repo,
                    module: stage == 'activity' ? MaterialModule.cefr : null,
                  )),
          ...userRoutes,
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: roundTrip ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final tile = switch (stage) {
          'overview' => find.text('Lộ trình & học liệu'),
          'module' => find.byWidgetPredicate((w) =>
              w is ModuleProgressCard && w.data.module == MaterialModule.cefr),
          _ => find.text('Xem tiến độ').first,
        };
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        UserScope.instance.selectForTesting('roadmap-other');
        if (roundTrip) UserScope.instance.selectForTesting('plan-fixture');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, path);
        expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
        expect(find.text('Original roadmap fixture'), findsNothing);
        expect(find.byType(ModuleProgressCard), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Old non-Agent roadmap module callback cannot navigate replacement owner',
      (tester) async {
    final repo = _Sections();
    final router = GoRouter(initialLocation: '/roadmap-origin', routes: [
      GoRoute(path: '/roadmap-origin', builder: (_, __) =>
          MaterialRoadmapScreen(repository: repo)),
      ...userRoutes,
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final card = find.byWidgetPredicate((w) =>
        w is ModuleProgressCard && w.data.module == MaterialModule.cefr);
    final oldAction = tester.widget<ModuleProgressCard>(card).onTap;
    UserScope.instance.selectForTesting('roadmap-other');
    oldAction();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/roadmap-origin');
    expect(find.byType(ModuleProgressCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final roundTrip in [false, true]) {
    testWidgets('Roadmap catalog alias rejects stale displayed owner roundTrip=$roundTrip',
        (tester) async {
      final repo = _Sections();
      final router = GoRouter(initialLocation: '/roadmap-origin', routes: [
        GoRoute(path: '/roadmap-origin', builder: (_, __) =>
            MaterialRoadmapScreen(repository: repo)),
        ...userRoutes,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Học liệu'));
      await tester.tap(find.text('Học liệu'));
      await tester.pumpAndSettle();
      final tile = find.byWidgetPredicate((widget) => widget is ListTile &&
          widget.title is Text && (widget.title as Text).data == 'Từ vựng CEFR');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      UserScope.instance.selectForTesting('catalog-other');
      if (roundTrip) UserScope.instance.selectForTesting('plan-fixture');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/roadmap-catalog/vocabulary');
      expect(find.text('Phiên đăng nhập đã thay đổi. Hãy quay lại Lộ trình.'),
          findsOneWidget);
      expect(find.text('Từ vựng · CEFR'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320, 390]) {
    for (final mode in ['resume', 'default due', 'agent due']) {
      final agentFocused = mode == 'agent due';
      final due = mode != 'resume';
      for (final returnToA in [false, true]) {
        testWidgets(
            'Roadmap $mode rejects stale '
            'flashcard launch at $width, returnToA=$returnToA',
            (tester) async {
          tester.view.physicalSize = Size(width.toDouble(), 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final source = UserScope.instance.capture();
          final prefs = await SharedPreferences.getInstance();
          final aKey = UserScopedStorage().namespace!;
          final repo = _Sections();
          // Real scoped fixture evidence; only the catalog topic is a local
          // deterministic mock. No real DB or provider calls.
          await repo.flashcards.saveDeckCheckpoint('A1',
              wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
          await repo.flashcards.recordStudyResponse(
              word: EduWord.fromJson({
                'id': 1,
                'title': 'Fixture word 1',
                'viword': 'Nghĩa',
                'description': 'Definition',
                'level': 'A1',
                'transcription': '/test/',
                'example': 'Fixture example',
              }),
              deckId: 'A1',
              totalCards: 3,
              cardIndex: 0,
              isMastered: false,
              studyMode: true,
              completesSession: false);
          await repo.flashcards.saveDeckCheckpoint('A1',
              wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
          await RoadmapPreferencesService().save(minutes: 5, skills: {});

          Future<GoRouter> makeRouter(MaterialProgressRepository repo) async {
            final route = agentFocused
                ? '/ai/tools/agent'
                : '/profile/roadmap';
            final router = GoRouter(initialLocation: route, routes: [
              GoRoute(
                path: route,
                builder: (_, __) => MaterialRoadmapScreen(
                  repository: repo,
                  agentFocused: agentFocused,
                  planGrammarLoader: () async => const [],
                  grammarCheckpointLoader: () async => null,
                ),
              ),
              userRoutes.whereType<GoRoute>().singleWhere(
                  (r) => r.path == '/flashcard-review'),
            ]);
            addTearDown(router.dispose);
            await tester.pumpWidget(MaterialApp.router(
                theme: AppTheme.lightTheme, routerConfig: router));
            await tester.pumpAndSettle();
            return router;
          }

          Future<Finder> action() async {
            if (agentFocused) {
              final propose = find.text('Xem gợi ý hôm nay');
              await tester.ensureVisible(propose);
              await tester.pumpAndSettle();
              await tester.tap(propose);
              await tester.pumpAndSettle();
            }
            final target = find.text(agentFocused
                ? 'Ôn thẻ đến hạn'
                : due
                    ? 'Mở hàng đợi ôn tập'
                    : 'Tiếp tục học');
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            return target;
          }

          final router = await makeRouter(repo);
          await tester.tap(await action());
          String matchedPath() =>
              router.routerDelegate.currentConfiguration.last.matchedLocation;
          for (var i = 0; i < 160 && matchedPath() != '/flashcard-review'; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 25)));
            if (matchedPath() == '/flashcard-review') break;
            await tester.pump(const Duration(milliseconds: 25));
          }
          expect(matchedPath(), '/flashcard-review');
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          final beforeA = prefs.getString(aKey);
          UserScope.instance.selectForTesting('roadmap-other-$width');
          final bKey = UserScopedStorage().namespace!;
          final beforeB = prefs.getString(bKey);
          expect(source.isCurrent, isFalse);
          if (returnToA) {
            UserScope.instance.selectForTesting('plan-fixture');
            expect(source.isCurrent, isFalse);
          }
          await tester.pumpAndSettle();
          expect(prefs.getString(aKey), beforeA);
          expect(prefs.getString(bKey), beforeB);
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
          expect(find.text('Fixture word 2'), findsNothing);
          expect(find.text('Thử lại'), findsNothing);
          expect(tester.takeException(), isNull);
          expect(router.canPop(), isTrue);
          router.pop();
          await tester.pumpAndSettle();
          expect(matchedPath(), agentFocused
              ? '/ai/tools/agent' : '/profile/roadmap');

          // Fresh same-owner session must remain playable. For due, assert
          // the actual queue screen dispatch (catalog fixture is not a live
          // review provider); resume has complete local customWords.
          UserScope.instance.selectForTesting('plan-fixture');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          final freshRepo = _Sections();
          await makeRouter(freshRepo);
          await tester.tap(await action());
          await tester.pumpAndSettle();
          expect(find.byType(FlashcardReviewScreen), findsOneWidget);
          if (!due) {
            expect(find.text('Fixture word 2'), findsOneWidget);
          } else {
            final screen = tester.widget<FlashcardReviewScreen>(
                find.byType(FlashcardReviewScreen));
            expect(screen.level, 'SM2_REVIEW');
            expect(screen.mode, 'smart_review');
          }
          expect(prefs.getString(bKey), beforeB);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('Plan, section counts and materials at $width dp',
        (tester) async {
      tester.view.physicalSize =
          Size(width.toDouble(), width == 320 ? 680 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      Future<void> shot(String step) async {
        if (!const bool.fromEnvironment('CAPTURE_ROADMAP')) return;
        final render = boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('../shots/$width-$step.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final repo = _Sections();
      final router = GoRouter(initialLocation: '/profile/roadmap', routes: [
        GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(repository: repo)),
        GoRoute(
            path: '/profile/roadmap/cefr/:id',
            builder: (_, state) => MaterialRoadmapScreen(
                module: MaterialModule.cefr,
                activityId: state.pathParameters['id'],
                repository: repo)),
        userRoutes
            .whereType<GoRoute>()
            .singleWhere((r) => r.path == '/flashcard-review'),
        for (final path in ['/roadmap-catalog/vocabulary', '/roadmap-catalog/grammar', '/dictation'])
          GoRoute(path: path, builder: (_, __) => Scaffold(body: Text(path))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (_, child) =>
              RepaintBoundary(key: boundary, child: child!)));
      await tester.pumpAndSettle();
      expect(find.text('Lộ trình học liệu A1 → B2'), findsOneWidget);
      expect(find.textContaining('không phải kết quả xếp trình độ'),
          findsOneWidget);
      expect(find.text('Tiếp tục học'), findsOneWidget);
      await shot('01-plan');
      await tap(find.text('Tiếp tục học'));
      expect(find.text('/roadmap-catalog/vocabulary'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(repo.reads, 2);
      await repo.flashcards.saveDeckCheckpoint('A1',
          wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
      await repo.flashcards.recordStudyResponse(
          word: EduWord.fromJson({
            'id': 1,
            'title': 'Fixture word 1',
            'viword': 'Nghĩa',
            'description': 'Definition',
            'level': 'A1',
            'transcription': '/test/',
            'example': 'Fixture example',
          }),
          deckId: 'A1',
          totalCards: 3,
          cardIndex: 0,
          isMastered: false,
          studyMode: true,
          completesSession: false);
      await repo.flashcards.saveDeckCheckpoint('A1',
          wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
      await tap(find.text('Học liệu'));
      await tester.drag(
          find.byType(SingleChildScrollView).first, const Offset(0, 60));
      await tester.pumpAndSettle();
      await shot('02-materials');
      await tester.enterText(find.byType(TextField), 'ngữ');
      await tester.pumpAndSettle();
      expect(find.text('Từ vựng CEFR'), findsNothing);
      await shot('03-search');
      await tap(find.text('Ngữ pháp'));
      expect(find.text('/roadmap-catalog/grammar'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tap(find.text('Lộ trình'));
      expect(find.text('Bài fixture A1'), findsOneWidget);
      for (final minutes in [5, 10, 15, 30]) {
        await tap(find.byTooltip('Chỉnh kế hoạch'));
        await tap(find.text('$minutes'));
        await tap(find.widgetWithText(ChoiceChip, 'Giao tiếp'));
        if (minutes == 5) await tap(find.text('Nói').last);
        if (minutes == 30) await shot('04-editor');
        await tap(find.text('Lưu kế hoạch'));
        expect(find.text('$minutes phút/ngày · Nói'), findsOneWidget);
        expect(find.text('Giao tiếp'), findsOneWidget);
        expect(find.text('1/3 từ đã làm'), findsOneWidget);
        expect(
            (await repo.flashcards.getDeckProgress('A1'))!.lastStudiedIndex, 1);
      }
      await tester.drag(
          find.byType(SingleChildScrollView).first, const Offset(0, 80));
      await tester.pumpAndSettle();
      await shot('05-current');
      await tap(find.text('Tiếp tục học'));
      expect(find.text('Fixture word 2'), findsOneWidget);
      expect(find.text('1/3 từ đã học'), findsOneWidget);
      await shot('09-resume');
      router.pop();
      await tester.pumpAndSettle();
      await tap(find.text('Học liệu'));
      await tester.enterText(find.byType(TextField), 'fixture');
      await tester.pumpAndSettle();
      await tap(find.text('Bài fixture A1'));
      expect(find.text('Tiến độ bài học'), findsOneWidget);
      await shot('08-lesson');
      router.pop();
      await tester.pumpAndSettle();
      await tap(find.text('Lộ trình'));
      expect(find.text('30 phút/ngày · Nói'), findsOneWidget);
      expect(find.text('1/3 từ đã làm'), findsOneWidget);
      for (final key in [
        'cefr',
        'grammar',
        'listening',
        'reading',
        'speaking',
        'writing',
        'ielts',
        'ipa',
        'dictation',
        'translation',
      ]) {
        expect(find.byKey(ValueKey('progress-$key')), findsOneWidget);
      }
      expect(find.text('4 thẻ'), findsOneWidget);
      expect(find.text('1/2 cặp âm · 50%'), findsOneWidget);
      expect(find.text('2 bài đã kiểm đủ câu trong tối đa 20 lượt còn lưu'), findsOneWidget);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-dictation')),
          matching: find.byType(LearningProgressBar)), findsNothing);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-writing')),
          matching: find.text('Chưa theo dõi')), findsOneWidget);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-speaking')),
          matching: find.text('Chưa theo dõi')), findsOneWidget);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-listening')),
          matching: find.text('Chưa theo dõi')), findsOneWidget);
      expect(find.text('3 bài đã nộp'), findsOneWidget);
      expect(find.text('0/5 bài · 0%'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('progress-listening')),
              matching: find.byType(LearningProgressBar)),
          findsNothing);
      for (final key in ['cefr', 'speaking']) {
        await Scrollable.ensureVisible(
            tester.element(find.byKey(ValueKey('progress-$key'))),
            alignment: 0.1);
        await tester.pumpAndSettle();
        await shot(key == 'cefr' ? '06-progress' : '07-tools');
      }
      expect(find.text('Chưa đọc được tiến độ'), findsOneWidget);
      repo.failWriting = false;
      repo.historicalIpa = true;
      final before = repo.reads;
      await tap(find.text('Thử lại'));
      expect(repo.reads, before + 1);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-translation')),
          matching: find.text('2 câu dịch')), findsOneWidget);
      expect(find.text('1 cặp âm từng hoàn thành trong lượt còn lưu'), findsOneWidget);
      expect(find.text('1/2 cặp âm · 50%'), findsNothing);
      expect(find.descendant(
          of: find.byKey(const ValueKey('progress-ipa')),
          matching: find.byType(LearningProgressBar)), findsNothing);
      expect(find.text('Thử lại'), findsNothing);
      await tap(find.byKey(const ValueKey('progress-dictation')));
      expect(find.text('/dictation'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [320, 390]) {
    testWidgets('Interaction count does not report zero for corrupt evidence at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = FixtureRepository();
      await repo.flashcards.saveDeckCheckpoint('A1', wordIds: [1], index: 0);
      final storage = UserScopedStorage();
      const key = 'studydeck_card_stats_v1_A1';
      const broken = '{"1":{"word_id":1,"deck_id":"A1","last_reviewed_at":"invalid"}}';
      await storage.run(() async => (await storage.open()).setString(key, broken));
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: MaterialRoadmapScreen(repository: repo)));
      await tester.pumpAndSettle();

      expect(find.textContaining('0 thẻ có tương tác hôm nay'), findsNothing);
      final metric = find.ancestor(
          of: find.text('Thẻ có tương tác hôm nay'), matching: find.byType(Row));
      expect(find.descendant(of: metric, matching: find.text('Chưa xác định')),
          findsOneWidget);
      expect(await storage.run(() async => (await storage.open()).getString(key)),
          broken);

      await storage.run(() async => (await storage.open()).remove(key));
      final retry = find.text('Thử lại số thẻ tương tác');
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.descendant(of: metric, matching: find.text('0')), findsOneWidget);
      expect(retry, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Default roadmap keeps historical response without inventing current coverage',
      (tester) async {
    final cards = MaterialProgressRepository().flashcards;
    await cards.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 1);
    await cards.recordStudyResponse(
        word: EduWord(
            id: 2,
            title: 'Test',
            viword: 'Thử',
            description: '',
            videscription: '',
            transcription: '',
            example: '',
            level: 'A1'),
        deckId: 'A1',
        totalCards: 2,
        cardIndex: 1,
        isMastered: false,
        studyMode: true,
        completesSession: false);
    // The local response is genuine, but this fixture has no current
    // reviewed Supabase catalog. Keep the historical count separate.
    final historical =
        await MaterialProgressRepository(loadIpa: false).loadRoadmapProgress();
    expect(historical[RoadmapSection.cefr].completed, 1);
    expect(historical[RoadmapSection.cefr].state, RoadmapProgressState.countOnly);
    expect(historical[RoadmapSection.cefr].fraction, isNull);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const MaterialRoadmapScreen()));
    await tester.pumpAndSettle();
    final current = find.byKey(const ValueKey('progress-cefr'));
    expect(find.descendant(of: current,
        matching: find.text('Chưa đọc được tiến độ')), findsOneWidget);
    expect(find.descendant(of: current,
        matching: find.text('1 thẻ')), findsNothing);
    expect(find.descendant(of: current,
        matching: find.text('0%')), findsNothing);
    final retained = await cards.getCardStats('A1',
        verifyInteractionEvidence: true);
    expect(retained.values.where((card) => card.lastReviewedAt != null),
        hasLength(1));
    expect(find.text('Chưa theo dõi'), findsWidgets);
  });
}
