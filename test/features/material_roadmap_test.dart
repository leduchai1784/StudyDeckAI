// Synthetic local fixtures; never production history or mock production data.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';

class _PlanStore extends InMemorySharedPreferencesStore {
  _PlanStore() : super.empty();
  bool failNext = false;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (failNext) {
      failNext = false;
      return false;
    }
    return super.setValue(type, key, value);
  }
}

class FixtureRepository extends MaterialProgressRepository {
  FixtureRepository() : super(loadIpa: false);
  Completer<MaterialProgressSnapshot>? delayed;
  bool fail = false;
  @override
  Future<MaterialProgressSnapshot> load() => fail
      ? Future.error(StateError('Fixture offline'))
      : delayed?.future ?? super.load();
  @override
  Future<Map<String, dynamic>> vocabularyTopic(MaterialActivity a) async => {
        'id': 'A1',
        'title': 'Bài fixture A1',
        'catalog_preview': false,
        'words': [
          for (final id in [1, 2, 3])
            {
              'id': id,
              'title': 'Fixture word $id',
              'viword': 'Nghĩa fixture $id',
              'description': 'Fixture definition',
              'part_of_speech': 'noun',
              'level': 'A1',
              'transcription': '/test/',
              'example': 'Fixture example',
              'review_status': 'approved',
            }
        ],
      };
}

class _PendingTopic extends FixtureRepository {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<Map<String, dynamic>> vocabularyTopic(MaterialActivity a) async {
    started.complete();
    await release.future;
    return super.vocabularyTopic(a);
  }
}

void main() {
  final boundary = GlobalKey();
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
    UserScope.instance.selectForTesting('roadmap-fixture-a');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> seed() async {
    final service = FlashcardProgressService();
    await service.saveDeckCheckpoint('A1',
        wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
    await service.recordStudyResponse(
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
    await service.saveDeckCheckpoint('A1',
        wordIds: [1, 2, 3], index: 1, title: 'Bài fixture A1');
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_MATERIAL_PROGRESS')) return;
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final shot = await render.toImage(pixelRatio: 1);
      final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
      await File('scratch/material-progress-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      shot.dispose();
    });
  }

  Widget app(GoRouter router, {bool dark = false, double scale = 1}) =>
      MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: RepaintBoundary(key: boundary, child: child!)));

  testWidgets(
      'Four real screen types keep stack, restore exact checkpoint and refresh on return',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed();
    final repo = FixtureRepository();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => MaterialRoadmapScreen(repository: repo)),
      GoRoute(
          path: '/profile/roadmap/:module',
          builder: (_, __) => MaterialRoadmapScreen(
              module: MaterialModule.cefr, repository: repo)),
      GoRoute(
          path: '/profile/roadmap/:module/:id',
          builder: (_, state) => MaterialRoadmapScreen(
              module: MaterialModule.cefr,
              activityId: state.pathParameters['id'],
              repository: repo)),
      userRoutes
          .whereType<GoRoute>()
          .singleWhere((r) => r.path == '/flashcard-review'),
    ]);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();
    expect(find.text('Chưa thiết lập lộ trình cá nhân'), findsOneWidget);
    await capture(tester, 'overview');
    final cefr = find.byWidgetPredicate(
        (w) => w is ModuleProgressCard && w.data.module == MaterialModule.cefr);
    await tester.ensureVisible(cefr);
    await tester.tap(cefr);
    await tester.pumpAndSettle();
    await capture(tester, 'module');
    await tester.ensureVisible(find.text('Bài fixture A1'));
    await tester.tap(find.text('Xem tiến độ').first);
    await tester.pumpAndSettle();
    await capture(tester, 'topic');
    await tester.ensureVisible(find.text('Tiếp tục học'));
    await tester.tap(find.text('Tiếp tục học'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashcardReviewScreen), findsOneWidget);
    expect(find.text('Fixture word 2'), findsOneWidget);
    expect(find.text('1/3 từ đã học'), findsOneWidget);
    expect(find.text('Đang xem 2/3'), findsOneWidget);
    await capture(tester, 'session');
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('2/3 từ đã học'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('2/3 từ đã làm'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(FilterChip), findsNWidgets(4));
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Lộ trình & học liệu'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  testWidgets(
      'Late local response cannot reintroduce A progress after account B',
      (tester) async {
    await seed();
    final repo = FixtureRepository();
    final data = await repo.load();
    repo.delayed = Completer();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => MaterialRoadmapScreen(repository: repo))
    ]);
    await tester.pumpWidget(app(router));
    await tester.pump();
    UserScope.instance.selectForTesting('roadmap-fixture-b');
    repo.delayed!.complete(data);
    await tester.pumpAndSettle();
    expect(find.text('Bài fixture A1'), findsNothing);
    expect(find.byType(ModuleProgressCard), findsNothing);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  testWidgets(
      'Failed reads show retry, never fabricated 0 percent or empty success',
      (tester) async {
    final repo = FixtureRepository()..fail = true;
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => MaterialRoadmapScreen(repository: repo))
    ]);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa đọc được tiến độ'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    repo.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byType(ModuleProgressCard), findsNWidgets(7));
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  testWidgets(
      'Reordered content resumes stable word ID; Next saves cursor without progress',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FlashcardProgressService();
    await service.saveDeckCheckpoint('A1', wordIds: [1, 2, 3], index: 2);
    final topic = await FixtureRepository().vocabularyTopic(
        const MaterialActivity(
            id: 'A1',
            module: MaterialModule.cefr,
            title: 'Fixture',
            status: MaterialProgressStatus.notStarted));
    final words = (topic['words'] as List)
        .cast<Map<String, dynamic>>()
        .map(EduWord.fromJson)
        .toList()
        .reversed
        .toList();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => FlashcardReviewScreen(
              level: 'A1',
              levelTitle: 'Fixture',
              customWords: words,
              startIndex: 2))
    ]);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();
    expect(find.text('Fixture word 3'), findsOneWidget);
    expect(find.text('Đang xem 1/3'), findsOneWidget);
    await tester.tap(find.byTooltip('Thẻ tiếp theo'));
    await tester.pumpAndSettle();
    expect(find.text('Fixture word 2'), findsOneWidget);
    expect(find.text('0/3 từ đã học'), findsOneWidget);
    final saved = (await service.getDeckProgress('A1'))!;
    expect(saved.lastViewedWordId, 2);
    expect(saved.completedCards, 0);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets(
        'Overview/module/topic fit 320dp at 2x with app font dark=$dark',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      final repo = FixtureRepository();
      for (final (module, id) in [
        (null, null),
        (MaterialModule.cefr, null),
        (MaterialModule.cefr, 'A1'),
        (MaterialModule.writing, null)
      ]) {
        final router = GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, __) => MaterialRoadmapScreen(
                  module: module, activityId: id, repository: repo))
        ]);
        await tester.pumpWidget(app(router, dark: dark, scale: 2));
        await tester.pumpAndSettle();
        await tester.drag(
            find.byType(SingleChildScrollView).first, const Offset(0, -1600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        router.dispose();
      }
    });
  }

  testWidgets(
      'Profile library uses production roadmap route and Back preserves Profile',
      (tester) async {
    var refreshes = 0;
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
              body: SingleChildScrollView(
                  child: ProfileFoundation(
                        lease: UserScope.instance.capture(),
                      onActivityReturned: () async {
                        refreshes++;
                      },
                      data: ProfileSnapshot(
                          user: UserProfileModel(name: 'Fixture'),
                          targetBand: 5,
                          streak: 0,
                          favoriteCount: 0,
                          activityDays: 0,
                          completedDecks: 0,
                          history: const []))))),
      GoRoute(path: '/profile/progress', builder: (_, __) =>
          LearningProgressScreen(loadProgress: () async => RoadmapProgressSnapshot({}))),
      userRoutes
          .whereType<GoRoute>()
          .singleWhere((r) => r.path == '/profile/roadmap'),
    ]);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tiến độ học tập'));
    await tester.tap(find.text('Tiến độ học tập'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lộ trình & học liệu'));
    await tester.tap(find.text('Lộ trình & học liệu'));
    await tester.pumpAndSettle();
    expect(refreshes, 0);
    expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(LearningProgressScreen), findsOneWidget);
    expect(refreshes, 0);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileFoundation), findsOneWidget);
    expect(refreshes, 1);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  for (final width in [320, 390]) {
    Future<void> exercisePlan(WidgetTester tester,
        {required bool retry}) async {
      tester.view.physicalSize = Size(width.toDouble(), 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final original = SharedPreferencesStorePlatform.instance;
      final store = _PlanStore();
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      await seed();
      if (!retry) {
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('roadmap.goal', 'Xây nền tảng');
          await prefs.setInt('roadmap.minutes', 10);
          await prefs.setStringList('roadmap.skills', ['grammar']);
        });
      }
      final repo = FixtureRepository();
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
                body: SingleChildScrollView(
                    child: ProfileFoundation(
                        lease: UserScope.instance.capture(),
                        data: ProfileSnapshot(
                            user: UserProfileModel(
                                name:
                                    'Người học có tên dài để kiểm tra bố cục'),
                            targetBand: 5,
                            streak: 0,
                            favoriteCount: 0,
                            activityDays: 0,
                            completedDecks: 0,
                            history: const []))))),
        GoRoute(path: '/profile/progress', builder: (_, __) =>
            LearningProgressScreen(loadProgress: () async => RoadmapProgressSnapshot({}))),
        GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(repository: repo)),
        userRoutes
            .whereType<GoRoute>()
            .singleWhere((r) => r.path == "/flashcard-review"),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(app(router, scale: 1.5));
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(find.text('Tiến độ học tập'));
      await tester.tap(find.text('Tiến độ học tập'));
      await tester.pumpAndSettle();
      final entry = find.text('Lộ trình & học liệu');
      await tap(entry);
      expect(find.textContaining('không phải kết quả xếp trình độ'),
          findsOneWidget);
      await tap(find.byTooltip('Chỉnh kế hoạch'));
      await tap(find.widgetWithText(ChoiceChip, 'Giao tiếp'));
      for (final m in [5, 10, 15, 30]) {
        final chip = find.widgetWithText(ChoiceChip, '$m');
        await tap(chip);
        expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      }
      final reading = find.widgetWithText(FilterChip, 'Đọc');
      await tap(find.widgetWithText(FilterChip, 'Học đều tất cả'));
      await tap(reading);
      await tap(find.widgetWithText(FilterChip, 'Nghe'));
      await tap(find.widgetWithText(FilterChip, 'Viết'));
      final fourth = find.widgetWithText(FilterChip, 'Nói');
      await tap(fourth);
      expect(tester.widget<FilterChip>(fourth).selected, isFalse);
      expect(find.text('Chỉ chọn tối đa 3 kỹ năng ưu tiên.'), findsOneWidget);
      await tap(find.widgetWithText(FilterChip, 'Nghe'));
      await tap(find.widgetWithText(FilterChip, 'Viết'));
      store.failNext = true;
      await tap(find.text('Lưu kế hoạch'));
      expect(find.text('Thử lại'), findsOneWidget);
      expect(tester.widget<FilterChip>(reading).selected, isTrue);
      await tester.ensureVisible(find.text('Thử lại'));
      await tester.pumpAndSettle();
      if (!retry) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Thử lại'), findsNothing);
        expect(find.text('Xây nền tảng'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(entry);
        expect(find.text('Xây nền tảng'), findsOneWidget);
        expect(find.text('10 phút/ngày · Ngữ pháp'), findsOneWidget);
        expect(find.text('Giao tiếp'), findsNothing);
        await tap(find.text('Tiếp tục học'));
        expect(find.text('Fixture word 2'), findsOneWidget);
        expect(find.text('1/3 từ đã học'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        return;
      }
      await capture(tester, '$width-plan-error');
      await tap(find.text('Thử lại'));
      expect(find.text('Lưu kế hoạch'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      await (await SharedPreferences.getInstance()).reload();
      await tap(entry);
      expect(find.text('Giao tiếp'), findsOneWidget);
      expect(find.text('30 phút/ngày · Đọc'), findsOneWidget);
      await tap(find.text('Tiếp tục học'));
      expect(find.text("Fixture word 2"), findsOneWidget);
      expect(find.text("1/3 từ đã học"), findsOneWidget);
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }

    testWidgets('Retry plan and resume from Profile at $width dp',
        (tester) => exercisePlan(tester, retry: true));
    testWidgets('Back without Retry reopens the saved plan at $width dp',
        (tester) => exercisePlan(tester, retry: false));

    testWidgets('Profile resume cannot write A checkpoint to B at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      final repo = _PendingTopic();
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
                body: SingleChildScrollView(
                    child: ProfileFoundation(
                        lease: UserScope.instance.capture(),
                        data: ProfileSnapshot(
                            user: UserProfileModel(
                                name:
                                    'Người học có tên dài để kiểm tra bố cục'),
                            targetBand: 5,
                            streak: 0,
                            favoriteCount: 0,
                            activityDays: 0,
                            completedDecks: 0,
                            history: const []))))),
        GoRoute(path: '/profile/progress', builder: (_, __) =>
            LearningProgressScreen(loadProgress: () async => RoadmapProgressSnapshot({}))),
        GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(repository: repo)),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(app(router));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tiến độ học tập'));
      await tester.tap(find.text('Tiến độ học tập'));
      await tester.pumpAndSettle();
      final entry = find.text('Lộ trình & học liệu');
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await capture(tester, '$width-profile');
      await tester.tap(entry);
      await tester.pumpAndSettle();
      final resume = find.text('Tiếp tục học');
      await tester.ensureVisible(resume);
      await tester.pumpAndSettle();
      await tester.tap(resume);
      await tester.pump();
      expect(repo.started.isCompleted, isTrue);
      UserScope.instance.selectForTesting('roadmap-fixture-b');
      repo.release.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(find.text('Bài fixture A1'), findsNothing);
      expect(await FlashcardProgressService().getDeckProgress('A1'), isNull);
      UserScope.instance.selectForTesting('roadmap-fixture-a');
      expect(
          (await FlashcardProgressService().getDeckProgress('A1'))!
              .lastViewedWordId,
          2);
    });
  }
}
