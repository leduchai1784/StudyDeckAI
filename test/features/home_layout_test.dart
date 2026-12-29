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
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/entry_check_shortcut.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/study_time_goal_progress.dart';

const capture = bool.fromEnvironment('CAPTURE_HOME_UI');
const captureDir = String.fromEnvironment(
  'HOME_CAPTURE_DIR',
  defaultValue: 'build/home-visual-review',
);

HomeSnapshot snapshot({bool longTitle = false, UserLease? ownerLease,
    bool suggestionLoading = false}) => HomeSnapshot(
      ownerLease: ownerLease,
      suggestionLoading: suggestionLoading,
      name: longTitle ? 'Người học với tên hiển thị rất dài' : 'Hải',
      goal: 'Luyện thi IELTS',
      streak: 3,
      dueCount: 0,
      roadmap: const RoadmapDailyGoalSummary(
        studyTime: DailyStudyTime(milliseconds: 420000, goalMinutes: 30),
        completedLessons: 2,
        subtitle: '',
        nextLessonId: '',
        nextLessonTitle: '',
        nextLessonRoute: '/learning',
      ),
      firstLesson: longTitle
          ? const FirstLessonSuggestion(
              id: 'fixture-lesson',
              title: 'Bài học luyện tập với tiêu đề rất dài để kiểm tra giao diện',
              route: '/grammar/lesson',
              extra: {'lessonId': 'fixture-lesson'},
            )
          : null,
    );

GoRouter homeRouter(HomeSnapshot data, {Future<void> Function()? onReturn}) =>
    GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => LearningPage(
          title: 'Trang chủ',
          showAppBar: false,
          children: [
            HomeFoundation(data: data, onActivityReturned: onReturn),
          ],
        ),
      ),
      GoRoute(
        path: '/entry-check',
        builder: (_, __) => const Scaffold(body: Text('Fixture entry route')),
      ),
      GoRoute(
        path: '/grammar/lesson',
        builder: (_, __) => const Scaffold(body: Text('Fixture learning route')),
      ),
      GoRoute(
        path: '/learning',
        builder: (_, __) => const Scaffold(body: Text('Fixture learning route')),
      ),
    ]);

Future<void> pumpHome(
  WidgetTester tester,
  GoRouter router,
  double width, {
  double scale = 1,
  GlobalKey? captureKey,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: captureKey,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> saveCapture(
    WidgetTester tester, GlobalKey key, String name) async {
  if (!capture) return;
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory(captureDir)..createSync(recursive: true);
      await File('${directory.path}/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    if (!capture) return;
    final loader = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('Home settled fallback status and real catalog route '
            '${width.toInt()}dp dark=$dark scale=$scale', (tester) async {
          final router = homeRouter(snapshot());
          final shot = GlobalKey();
          await pumpHome(tester, router, width, captureKey: shot, dark: dark, scale: scale);
          // Capture even if RED confirms the previously blank state.
          await saveCapture(tester, shot,
              '${width.toInt()}-${dark ? 'dark' : 'light'}-${(scale * 100).round()}-settled-fallback');
          expect(find.text('Hôm nay học gì?'), findsOneWidget);
          expect(find.text('Chưa có đề xuất'), findsOneWidget);
          expect(find.textContaining('Đang tìm bài phù hợp'), findsNothing);
          expect(find.text('Học bài này'), findsNothing);
          expect(find.text('Học tiếp'), findsNothing);
          expect(find.text('Ôn ngay'), findsNothing);
          expect(find.text('Tự chọn bài'), findsNothing);
          final action = find.text('Chọn bài');
          expect(action, findsOneWidget);
          await tester.ensureVisible(action);
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/learning');
          expect(find.text('Fixture learning route'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Home pending suggestion is not the settled fallback',
      (tester) async {
    final router = homeRouter(snapshot(suggestionLoading: true));
    await pumpHome(tester, router, 320);
    expect(find.text('Chưa có đề xuất'), findsNothing);
    expect(find.textContaining('Đang tìm bài phù hợp'), findsOneWidget);
    expect(find.text('Chọn bài'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home verified lesson is not the settled fallback',
      (tester) async {
    final router = homeRouter(snapshot(longTitle: true));
    await pumpHome(tester, router, 390);
    expect(find.text('Chưa có đề xuất'), findsNothing);
    expect(find.text('Học bài này'), findsOneWidget);
    expect(find.text('Tự chọn bài'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
      testWidgets('Home over-goal compact summary $width dark=$dark scale=$scale',
          (tester) async {
        final boundary = GlobalKey();
        const data = HomeSnapshot(
          name: 'Nguyễn Văn An',
          goal: 'Xây nền tảng',
          streak: 1,
          dueCount: 0,
          continuingDeck: 'A1',
          roadmap: RoadmapDailyGoalSummary(
            studyTime: DailyStudyTime(milliseconds: 3180000, goalMinutes: 15),
            completedLessons: 0,
            subtitle: '',
            nextLessonId: '',
            nextLessonTitle: '',
            nextLessonRoute: '/learning',
          ),
        );
        final router = homeRouter(data);
        await pumpHome(tester, router, width, scale: scale, dark: dark,
            captureKey: boundary);
        final prefix = '${width.toInt()}-${dark ? "dark" : "light"}-${(scale * 100).toInt()}-over-goal';
        await saveCapture(tester, boundary, '$prefix-top');
        await tester.ensureVisible(find.byType(EntryCheckShortcut));
        await tester.pumpAndSettle();
        await saveCapture(tester, boundary, '$prefix-shortcuts');

        final heading = tester.widget<LearningPageHeader>(find.byType(LearningPageHeader));
        expect(heading.eyebrow, isNull);
        expect(heading.title, startsWith('Chào buổi'));
        expect(heading.title, endsWith(', An!'));
        expect(find.text('Bộ A1'), findsOneWidget);
        expect(find.text('Tiếp tục bộ thẻ đang học'), findsNothing);
        expect(find.text('53 phút'), findsOneWidget);
        expect(find.text('53/15 phút'), findsNothing);
        expect(find.text('Đã đạt mục tiêu 15 phút'), findsOneWidget);
        expect(find.text('Cộng dồn thời gian học trên thiết bị này.'), findsNothing);
        expect(find.text('Bài ngữ pháp hôm nay'), findsNothing);
        expect(find.text('0 bài'), findsNothing);
        expect(find.text('1 ngày'), findsOneWidget);
        expect(find.text('Chuỗi ngày học'), findsOneWidget);
        expect(find.byIcon(Icons.local_fire_department_outlined), findsOneWidget);
        final progress = find.descendant(
          of: find.byType(StudyTimeGoalProgress),
          matching: find.byType(LinearProgressIndicator),
        );
        expect(tester.widget<LinearProgressIndicator>(progress).value, 1);
        expect(data.roadmap.studyTime.milliseconds, 3180000);
        expect(tester.getRect(find.text('Học tiếp')).bottom,
            lessThan(tester.getRect(find.text('Hôm nay của bạn')).top));
        expect(tester.getRect(find.text('Chuỗi ngày học')).bottom,
            lessThan(tester.getRect(find.text('Tiếp nối việc học')).top));
        expect(find.byType(EntryCheckShortcut).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
      }
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('capture production Home widget at ${width.toInt()} dp',
        (tester) async {
      // This capture-only fixture also runs against the unmodified baseline.
      // It uses the real HomeFoundation and LearningPage, not a mock image.
      final key = GlobalKey();
      await pumpHome(tester, homeRouter(snapshot()), width, captureKey: key);
      expect(find.text('7/30 phút'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await saveCapture(tester, key, '${width.toInt()}-top');
      await tester.ensureVisible(find.byType(EntryCheckShortcut));
      await tester.pumpAndSettle();
      await saveCapture(tester, key, '${width.toInt()}-shortcuts');
      await tester.ensureVisible(find.byType(HomeNeedsReviewCard));
      await tester.pumpAndSettle();
      await saveCapture(tester, key, '${width.toInt()}-review');
      expect(find.text('Thử thách hôm nay'), findsNothing);
      expect(find.text('Luyện tình huống'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final order in ['entry twice', 'entry then lesson', 'lesson then entry']) {
      testWidgets('Home activity launch is single-flight: $order at ${width.toInt()} dp',
          (tester) async {
        var returned = 0;
        final router = homeRouter(snapshot(longTitle: true),
            onReturn: () async { returned++; });
        await pumpHome(tester, router, width, scale: 1.5);
        final entry = tester.widget<HubTile>(
          find.widgetWithText(HubTile, 'Kiểm tra đầu vào'),
        ).onTap!;
        final lesson = tester.widget<HubAction>(
          find.widgetWithText(HubAction, 'Học bài này'),
        ).onPressed;
        // Simulate two retained callbacks in one frame before GoRouter can
        // paint the new route. A tap on either Home activity must win once.
        final firstIsEntry = order != 'lesson then entry';
        if (firstIsEntry) {
          entry();
          if (order == 'entry twice') {
            entry();
          } else {
            lesson();
          }
        } else {
          lesson();
          entry();
        }
        await tester.pumpAndSettle();
        // Imperative GoRouter.push retains the underlying URI. Check the
        // visible destination and stack instead of that URI.
        expect(find.text(firstIsEntry ? 'Fixture entry route' : 'Fixture learning route'),
            findsOneWidget);
        expect(router.canPop(), isTrue);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path, '/');
        expect(find.byType(HomeFoundation), findsOneWidget);
        expect(router.canPop(), isFalse);
        expect(returned, 1);
        // The lock releases on the real return path, allowing a fresh launch.
        final fresh = find.text(firstIsEntry ? 'Học bài này' : 'Kiểm tra đầu vào');
        await tester.ensureVisible(fresh);
        await tester.tap(fresh);
        await tester.pumpAndSettle();
        expect(find.text(firstIsEntry ? 'Fixture learning route' : 'Fixture entry route'),
            findsOneWidget);
        expect(router.canPop(), isTrue);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(returned, 2);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Home retained Entry Check callback rejects stale owner at ${width.toInt()} dp',
        (tester) async {
      final scope = UserScope.instance;
      scope.selectForTesting('home-entry-owner-a');
      addTearDown(() => scope.selectForTesting(null));
      var returned = 0;
      final lease = scope.capture();
      final router = homeRouter(snapshot(ownerLease: lease),
          onReturn: () async { returned++; });
      await pumpHome(tester, router, width);
      final entry = tester.widget<HubTile>(
        find.widgetWithText(HubTile, 'Kiểm tra đầu vào'),
      ).onTap!;
      scope.selectForTesting('home-entry-owner-b');
      scope.selectForTesting('home-entry-owner-a');
      expect(lease.isCurrent, isFalse);
      entry();
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      expect(find.text('Fixture entry route'), findsNothing);
      expect(router.canPop(), isFalse);
      expect(returned, 0);
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('Home balanced shortcuts at ${width.toInt()} dp, scale $scale',
          (tester) async {
        var returned = 0;
        final router = homeRouter(snapshot(longTitle: scale > 1),
            onReturn: () async {
              returned++;
            });
        await pumpHome(tester, router, width, scale: scale);
        expect(find.text('7/30 phút'), findsOneWidget);
        expect(find.text('Khám phá học liệu'), findsNothing);
        expect(find.text('Khám phá học liệu và chọn nội dung bạn muốn học.'), findsNothing);
        expect(find.text('Bắt đầu với một bài học trong thư viện.'), findsNothing);
        expect(find.text('Tự chọn bài trong Học tập'), findsNothing);
        expect(find.text('Không gian AI'), findsNothing);
        expect(find.textContaining('30 phút/ngày'), findsOneWidget);
        final due = find.widgetWithText(HubTile, 'Chưa có thẻ đến hạn');
        final entry = find.widgetWithText(HubTile, 'Kiểm tra đầu vào');
        for (final tile in [due, entry]) {
          expect(tile, findsOneWidget);
        }
        final d = tester.getRect(due);
        final e = tester.getRect(entry);
        expect(d.width, closeTo(e.width, 0.01));
        if (scale == 1) {
          expect(d.top, closeTo(e.top, 0.01));
          expect(d.height, closeTo(e.height, 0.01));
          expect(e.left - d.right, closeTo(12, 0.01));
        } else {
          expect(d.left, closeTo(e.left, 0.01));
          expect(e.top - d.bottom, closeTo(12, 0.01));
        }
        expect(tester.takeException(), isNull);
        // The existing Home entry and its return callback still work.
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.text('Fixture entry route'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(returned, 1);
        // Generic destinations live in the shell; the contextual learning
        // action on Home still navigates to its existing route.
        final primary = find.text(scale > 1 ? 'Học bài này' : 'Chọn bài');
        await tester.ensureVisible(primary);
        await tester.tap(primary);
        await tester.pumpAndSettle();
        expect(find.text('Fixture learning route'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
