import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_lookup_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/profile/widgets/study_calendar.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_starting_point_screen.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/custom_button.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';
import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:studydeck_ai/shared/widgets/app_states.dart';

const roadmap = RoadmapDailyGoalSummary(
    studyTime: DailyStudyTime(goalMinutes: 15),
    completedLessons: 0,
    subtitle: '',
    nextLessonId: '',
    nextLessonTitle: '',
    nextLessonRoute: '');

double contrast(Color a, Color b) {
  double luminance(Color color) {
    double channel(double c) =>
        c <= .04045 ? c / 12.92 : math.pow((c + .055) / 1.055, 2.4).toDouble();
    return .2126 * channel(color.r) +
        .7152 * channel(color.g) +
        .0722 * channel(color.b);
  }

  final first = luminance(a), second = luminance(b);
  return (math.max(first, second) + .05) / (math.min(first, second) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('brand, bundled typography, target sizes and readable token contrast',
      () {
    final theme = AppTheme.lightTheme;
    expect(theme.useMaterial3, isTrue);
    expect(theme.colorScheme.primary, const Color(0xFF293344));
    expect(theme.textTheme.bodyLarge!.fontFamily, 'BeVietnamPro');
    expect(theme.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
        greaterThanOrEqualTo(48));
    for (final area in LearningArea.values) {
      expect(contrast(area.foreground, area.background),
          greaterThanOrEqualTo(4.5));
    }
    for (final pair in [
      (AppTheme.onPrimary, AppTheme.primary),
      (AppTheme.onSurface, AppTheme.surface),
      (AppTheme.onSurfaceVariant, AppTheme.background),
      (AppTheme.tintGreenText, AppTheme.tintGreenBg),
      (AppTheme.tintAmberText, AppTheme.tintAmberBg),
      (AppTheme.tintIndigoText, AppTheme.tintIndigoBg),
      (AppTheme.tintPurpleText, AppTheme.tintPurpleBg),
      (AppTheme.error, AppTheme.surface),
    ]) {
      expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5),
          reason: '$pair');
    }
  });

  testWidgets('shared loading variants show only a centered accessible spinner',
      (tester) async {
    for (final loading in <Widget>[
      const CustomLoading(),
      const LoadingState(title: 'Hidden title', message: 'Hidden detail'),
      const LearningStatePanel(kind: LearningStateKind.refreshing),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: loading)));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(find.byType(Text), findsNothing);
      expect(tester.getCenter(find.byType(CircularProgressIndicator)),
          tester.getCenter(find.byType(Scaffold)));
      expect(
          tester
              .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator))
              .semanticsLabel,
          isNotEmpty);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'loading/disabled buttons cannot submit; error retry invokes the real callback',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
            body: ListView(children: [
          CustomButton(
              label: 'Đang lưu', loading: true, onPressed: () => calls++),
          const CustomButton(label: 'Không khả dụng', onPressed: null),
          LearningStatePanel(
              kind: LearningStateKind.error, onRetry: () => calls++),
        ]))));
    expect(
        tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNull);
    expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull);
    await tester.tap(find.text('Thử lại'));
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'module search filters actual destinations and has a working empty-state reset',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const LearningOverview()));
    await tester.enterText(find.byType(TextField), 'nonexistent-skill');
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy kỹ năng phù hợp'), findsOneWidget);
    await tester.ensureVisible(find.text('Thử lại'));
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    expect(find.text('Từ vựng'), findsOneWidget);
  });

  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(375, 812),
    const Size(430, 932),
    const Size(360, 800),
    const Size(390, 844),
    const Size(412, 915),
    const Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets(
          'foundations fit ${size.width}x${size.height} at text scale $scale',
          (tester) async {
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final views = <Widget>[
          const LearningOverview(),
          const AiCenterOverview(),
          const Scaffold(
              body: SingleChildScrollView(
                  padding: EdgeInsets.all(20),
                  child: HomeFoundation(
                      data: HomeSnapshot(
                          name: 'Người học tiếng Anh',
                          streak: 0,
                          roadmap: roadmap,
                          dueCount: 0)))),
          Scaffold(
              body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ProfileFoundation(
                      data: ProfileSnapshot(
                          user: UserProfileModel(
                              name:
                                  'Người học có tên dài để kiểm tra khả năng hiển thị',
                              email: null),
                          targetBand: 6.5,
                          streak: 0,
                          favoriteCount: 0,
                          activityDays: 0,
                          completedDecks: 0,
                          history: const [])))),
          const SurveyStartingPointScreen(),
          SurveyStepLayout(
              step: 1,
              title: titleForStep(1),
              description: descriptionForStep(1),
              options: const [
                {
                  'title':
                      'Mục tiêu học tập với nội dung tiếng Việt dài cần xuống dòng',
                  'subtitle':
                      'Long English and Vietnamese text should stay readable without clipping.',
                  'icon': Icons.school
                }
              ],
              selectedIndex: 0,
              onChanged: (_) {},
              onContinue: () {},
              saving: false),
        ];
        for (var index = 0; index < views.length; ++index) {
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: KeyedSubtree(key: ValueKey(index), child: views[index])));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'view $index');
        }
        await tester.ensureVisible(find.text('Tiếp tục'));
        await tester.pump();
        expect(find.text('Tiếp tục').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'AI actions remain truthful; empty profile never invents mastery or achievements',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const AiCenterOverview()));
    expect(find.text('AI Tutor'), findsOneWidget);
    expect(find.text('Theo thời gian học mỗi ngày'), findsOneWidget);
    expect(find.text('Theo mục tiêu và tiến độ học'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-overview-rag')), findsNothing);
    expect(find.textContaining('online'), findsNothing);
    // Source denial remains explicit inside the single Tutor conversation,
    // without the obsolete separate overview button or any ordinary fallback.
    final scope = UserScope.instance..selectForTesting('design-source-owner');
    addTearDown(() => scope.selectForTesting(null));
    var sourceChecks = 0, providerCalls = 0;
    final lookup = SharedCatalogLookupService.forTesting((body) async {
      sourceChecks++;
      expect(body['operation'], 'availability');
      return {'output': {'available': false}};
    }, scope);
    final gateway = AiGateway.forTesting(userId: () => scope.owner,
      transport: (_, __) async {
        providerCalls++;
        throw StateError('Source denial must not invoke ordinary chat');
      });
    final tutorRouter = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true, sharedLookup: lookup, testGateway: gateway,
      )),
    ]);
    addTearDown(tutorRouter.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: tutorRouter));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Học liệu StudyDeck: fixture');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Học liệu StudyDeck chưa khả dụng. Hãy thử lại.'), findsOneWidget);
    expect(sourceChecks, 1);
    expect(providerCalls, 0);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
            body: SingleChildScrollView(
                child: ProfileFoundation(
                    data: ProfileSnapshot(
                        user: UserProfileModel(name: 'Fixture'),
                        targetBand: 6.5,
                        streak: 0,
                        favoriteCount: 0,
                        activityDays: 0,
                        completedDecks: 0,
                        history: const []))))));
    expect(find.text('280'), findsNothing);
    expect(find.textContaining('68%'), findsNothing);
    expect(find.text('Mục tiêu học tập'), findsOneWidget);
    expect(find.text('Band 6.5'), findsOneWidget);
    expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);
    expect(find.text('Chuỗi ngày học'), findsNothing);
    expect(find.text('Ngày hoạt động'), findsNothing);
  });

  testWidgets(
      'shared controls have labelled 48dp tap targets and keyboard focus',
      (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const LearningOverview()));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
      'profile activity drilldown marks only the supplied saved dates',
      (tester) async {
    // Use a completed calendar month so the fixture stays valid year-round,
    // including January and the first days of a month.
    final now = DateTime.now();
    final month = DateTime(now.year, now.month - 1);
    String key(int day) =>
        StudyCalendarDates.key(DateTime(month.year, month.month, day));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
            body: SingleChildScrollView(
                child: ProfileFoundation(
                    data: ProfileSnapshot(
                        user: UserProfileModel(name: 'Fixture'),
                        targetBand: 6.5,
                        streak: 0,
                        favoriteCount: 0,
                        activityDays: 2,
                        completedDecks: 0,
                        history: const [],
                        studyDates: {key(10), key(12)}))))));
    final stat = find.byTooltip('Xem lịch học');
    await tester.ensureVisible(stat);
    await tester.pumpAndSettle();
    await tester.tap(stat);
    await tester.pumpAndSettle();
    final sheet = find.byType(StudyCalendarSheet);
    expect(sheet, findsOneWidget);
    Finder inSheet(Finder finder) =>
        find.descendant(of: sheet, matching: finder);

    await tester.tap(inSheet(find.byTooltip('Tháng trước')));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Tháng ${month.month}/${month.year}')),
        findsOneWidget);
    expect(inSheet(find.text('2 ngày học trong tháng')), findsOneWidget);
    final flame = find.byIcon(Icons.local_fire_department_outlined);
    expect(inSheet(flame), findsNWidgets(2));
    for (final day in [10, 11, 12]) {
      final cell = inSheet(find.byKey(ValueKey('study-day-${key(day)}')));
      expect(cell, findsOneWidget);
      expect(find.descendant(of: cell, matching: find.text('$day')),
          findsOneWidget);
      expect(find.descendant(of: cell, matching: flame),
          day == 11 ? findsNothing : findsOneWidget);
    }
    final close = inSheet(find.byTooltip('Đóng'));
    await tester.ensureVisible(close);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'four tabs fit compact scaled layouts; Android back returns Home and details pop normally',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [320.0, 360.0, 390.0, 412.0]) {
      tester.view.physicalSize = Size(width, 800);
      final router = GoRouter(routes: [
        StatefulShellRoute.indexedStack(
            builder: (_, __, shell) => MobileScaffold(navigationShell: shell),
            branches: [
              for (final path in ['/', '/learning', '/ai', '/profile'])
                StatefulShellBranch(routes: [
                  GoRoute(
                      path: path,
                      builder: (_, __) => Scaffold(body: Text('body:$path')))
                ])
            ]),
        GoRoute(
            path: '/detail',
            builder: (_, __) => const Scaffold(body: Text('detail'))),
      ]);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!)));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      await tester.tap(find.text('Học tập'));
      await tester.pumpAndSettle();
      expect(find.text('body:/learning'), findsOneWidget);
      unawaited(router.push('/detail'));
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('body:/learning'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('body:/'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });
}
