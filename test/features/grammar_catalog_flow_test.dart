import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';

import 'catalog_fixture.dart';

const completedKey = 'studydeck_all_completed_lessons_v1';

void main() {
  final source = (jsonDecode(
          File('assets/data/grammar_lessons.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();
  final groups = [
    for (var part = 1; part <= 6; part++)
      source.firstWhere(
          (l) => l['category'] == 'reference' && l['partNumber'] == part),
  ];
  final advanced = source.firstWhere((l) => l['category'] == 'advanced');
  useCatalogFixture(grammarLessons: [...groups, advanced]);
  // The production bundle intentionally excludes this source corpus. Both
  // modes test the same representative repository-supplied catalog; local
  // mode injects it only into the test asset handler below.
  final visibleSource = [...groups, advanced];
  final firstId = groups.first['id'] as String;
  final advancedId = advanced['id'] as String;

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await settle(tester);
  }

  Future<GoRouter> open(WidgetTester tester, double width, double scale,
      {GlobalKey? captureKey, ThemeData? theme, bool guest = false}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(guest ? null : 'direct-grammar-$width-$scale');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    GrammarLessonsRepository.instance.clearCache();
    final actualLesson = userRoutes
        .whereType<GoRoute>()
        .singleWhere((r) => r.path == '/grammar/lesson');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const CourseListScreen()),
      actualLesson,
    ]);
    addTearDown(router.dispose);
    await tester.runAsync(() async {
      final capture = Platform.environment['GRAMMAR_FULL_CAPTURE_DIR'];
      if (capture != null && scale == 1) {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle
              .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      }
      if (!CloudLearningCatalog.enabled) {
        final messenger = tester.binding.defaultBinaryMessenger;
        const grammarAsset = 'assets/data/grammar_lessons.json';
        rootBundle.evict(grammarAsset);
        messenger.setMockMessageHandler('flutter/assets', (message) async {
          final asset = utf8.decode(message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ));
          if (asset != grammarAsset) return null;
          return ByteData.sublistView(utf8.encode(jsonEncode(visibleSource)));
        });
        addTearDown(() {
          messenger.setMockMessageHandler('flutter/assets', null);
          rootBundle.evict(grammarAsset);
        });
      }
      final loaded = await GrammarLessonsRepository.instance.getAllLessons();
      expect(loaded.length, visibleSource.length);
      await tester.pumpWidget(MaterialApp.router(
        theme: theme ?? AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: captureKey, child: child),
        ),
      ));
    });
    await settle(tester);
    return router;
  }

  Future<void> frame(
      WidgetTester tester, GlobalKey key, double width, String name) async {
    final capture = Platform.environment['GRAMMAR_FULL_CAPTURE_DIR'];
    if (capture == null) return;
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory(capture)..createSync(recursive: true);
        File('${dir.path}/${width.toInt()}-$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }


  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Grammar catalog launch retains owner before mount $width dark:$dark',
          (tester) async {
        final router = await open(tester, width, 1.5,
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme);
        await tap(tester, find.byKey(const ValueKey('grammar-part-1')));
        final entry = find.byKey(ValueKey('grammar-lesson-$firstId'));
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        UserScope.instance.selectForTesting('grammar-launch-owner-b');
        await settle(tester);
        expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
        expect(tester.widget<StudyTimeRoutePhase>(
            find.byType(StudyTimeRoutePhase)).active, isFalse);
        expect(await tester.runAsync(() => GrammarScoreRepository().readHistory()), isEmpty);
        expect(await tester.runAsync(() => GrammarStudyCheckpointRepository().load()), isNull);
        router.pop();
        await settle(tester);
        await tap(tester, entry);
        expect(find.text('Phiên đăng nhập đã thay đổi.'), findsNothing);
        expect(tester.widget<StudyTimeRoutePhase>(
            find.byType(StudyTimeRoutePhase)).active, isTrue);
        expect(await tester.runAsync(() => GrammarScoreRepository().readHistory()), isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Grammar catalog guest can intentionally enter public lesson',
      (tester) async {
    await open(tester, 320, 1.5, guest: true);
    await tap(tester, find.byKey(const ValueKey('grammar-part-1')));
    await tap(tester, find.byKey(ValueKey('grammar-lesson-$firstId')));
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsNothing);
    expect(tester.widget<StudyTimeRoutePhase>(
        find.byType(StudyTimeRoutePhase)).active, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (width, scale) in [
    (320.0, 1.0), (390.0, 1.0), (320.0, 1.5), (390.0, 1.5)
  ]) {
    testWidgets('compact Grammar catalog direct actual routes $width scale $scale',
        (tester) async {
      final key = GlobalKey();
      final router = await open(tester, width, scale, captureKey: key);
      Finder group(int n) => find.byKey(ValueKey('grammar-part-$n'));
      Finder lesson(String id) => find.byKey(ValueKey('grammar-lesson-$id'));
      final widths = <double>[];
      final heights = <double>[];
      for (var part = 1; part <= 6; part++) {
        expect(group(part), findsOneWidget);
        widths.add(tester.getSize(group(part)).width);
        heights.add(tester.getSize(group(part)).height);
        final entries = visibleSource
            .where((l) => l['category'] == 'reference' && l['partNumber'] == part);
        final total = entries.fold<int>(0,
            (sum, l) => sum + (l['questionCount'] as num).toInt());
        expect(find.descendant(
            of: group(part),
            matching: find.text('${entries.length} chủ đề • $total câu hỏi')),
            findsOneWidget);
        final bar = find.byKey(ValueKey('grammar-part-progress-$part'));
        if (CloudLearningCatalog.enabled) {
          expect(bar, findsNothing);
          expect(find.descendant(
              of: group(part), matching: find.text('Chưa xác minh tiến độ')),
              findsOneWidget);
        } else {
          expect(tester.widget<LinearProgressIndicator>(bar).value, 0);
        }
      }
      for (final w in widths) {
        expect(w, closeTo(widths.first, 0.01));
      }
      if (scale == 1) {
        for (final h in heights) {
          expect(h, closeTo(heights.first, 1));
        }
      }
      expect(tester.takeException(), isNull);
      if (scale == 1) await frame(tester, key, width, 'groups');

      await tap(tester, group(1));
      final row = lesson(firstId);
      expect(row, findsOneWidget);
      expect(find.textContaining('Bắt đầu học chuyên đề'), findsNothing);
      expect(find.text(groups.first['title'] as String), findsOneWidget);
      expect(find.textContaining('mục nhỏ'), findsWidgets);
      if (scale == 1) await frame(tester, key, width, 'group-lessons');
      // Two taps before a frame must not push duplicate lesson routes.
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.tap(row, warnIfMissed: false);
      await settle(tester);
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/grammar/lesson');
      expect(find.byType(GrammarLessonDetailScreen), findsOneWidget);
      expect(router.canPop(), isTrue);
      final detail = tester.widget<GrammarLessonDetailScreen>(
          find.byType(GrammarLessonDetailScreen));
      expect(detail.lessonId, firstId);
      expect(detail.initialSubtopicIndex, 0);
      router.pop();
      await settle(tester);
      expect(find.byTooltip('Quay lại 6 Phần lớn'), findsOneWidget);
      expect(lesson(firstId), findsOneWidget);
      await tap(tester, find.byTooltip('Quay lại 6 Phần lớn'));
      expect(group(1), findsOneWidget);

      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'dang thuc tu');
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      expect(lesson(firstId), findsOneWidget);
      await tap(tester, lesson(firstId));
      expect(tester.widget<GrammarLessonDetailScreen>(
          find.byType(GrammarLessonDetailScreen)).lessonId, firstId);
      router.pop();
      await settle(tester);
      expect(tester.widget<TextField>(search).controller!.text, 'dang thuc tu');
      expect(lesson(firstId), findsOneWidget);
      await tap(tester, find.byTooltip('Xóa từ khóa'));
      await tap(tester, find.text('Nâng Cao (Band 7+)'));
      expect(lesson(advancedId), findsOneWidget);
      expect(find.textContaining('Bắt đầu học chuyên đề'), findsNothing);
      if (scale == 1) await frame(tester, key, width, 'advanced');
      await tap(tester, lesson(advancedId));
      expect(tester.widget<GrammarLessonDetailScreen>(
          find.byType(GrammarLessonDetailScreen)).lessonId, advancedId);
      router.pop();
      await settle(tester);
      expect(lesson(advancedId), findsOneWidget);
      expect(find.byTooltip('Quay lại 6 Phần lớn'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('completion evidence and contrast $width $brightness',
      (tester) async {
    final theme = brightness == Brightness.dark
        ? AppTheme.darkTheme : AppTheme.lightTheme;
    final router = await open(tester, width, 1, theme: theme);
    void readable(Color foreground, Color background, double minimum) {
      final values = [foreground.computeLuminance(), background.computeLuminance()]..sort();
      expect((values.last + 0.05) / (values.first + 0.05),
          greaterThanOrEqualTo(minimum));
    }
    final part = find.byKey(const ValueKey('grammar-part-1'));
    final bar = find.byKey(const ValueKey('grammar-part-progress-1'));
    final count = visibleSource
        .where((l) => l['category'] == 'reference' && l['partNumber'] == 1)
        .length;
    if (CloudLearningCatalog.enabled) {
      expect(bar, findsNothing);
    } else {
      expect(tester.widget<LinearProgressIndicator>(bar).value, 0);
      expect(find.text('0/$count bài hoàn thành'), findsWidgets);
    }
    await tester.runAsync(() async {
      final storage = UserScopedStorage();
      await storage.run(() async =>
          (await storage.open()).setStringList(completedKey, [firstId]));
    });
    await tap(tester, part);
    await tap(tester, find.byKey(ValueKey('grammar-lesson-$firstId')));
    router.pop();
    await settle(tester);
    await tap(tester, find.byTooltip('Quay lại 6 Phần lớn'));
    if (CloudLearningCatalog.enabled) {
      // The local legacy completion ID is not server-verified in Cloud mode.
      expect(bar, findsNothing);
      expect(find.descendant(
          of: part, matching: find.text('Chưa xác minh tiến độ')), findsOneWidget);
    } else {
      final progress = tester.widget<LinearProgressIndicator>(bar);
      expect(progress.value, closeTo(1/count, 0.001));
      readable(progress.valueColor!.value!, progress.backgroundColor!, 3);
      await tap(tester, part);
      final completed = find.text('Đã xong');
      expect(completed, findsOneWidget);
      readable(tester.widget<Text>(completed).style!.color!,
          AppColors.of(tester.element(completed)).surface, 4.5);
      await tap(tester, find.byTooltip('Quay lại 6 Phần lớn'));
      expect(find.descendant(
          of: part, matching: find.text('1/$count bài hoàn thành')), findsOneWidget);
    }

    // Switch accounts while the same catalog widget stays mounted.
    UserScope.instance.selectForTesting('another-grammar-owner');
    await settle(tester);
    if (CloudLearningCatalog.enabled) {
      expect(bar, findsNothing);
    } else {
      expect(tester.widget<LinearProgressIndicator>(bar).value, 0);
    }
    // Corrupt local completion evidence must not hide the catalog or report 0.
    await tester.runAsync(() async {
      final storage = UserScopedStorage();
      await storage.run(() async =>
          (await storage.open()).setString(completedKey, 'invalid-fixture'));
    });
    await tap(tester, part);
    await tap(tester, find.byKey(ValueKey('grammar-lesson-$firstId')));
    router.pop();
    await settle(tester);
    await tap(tester, find.byTooltip('Quay lại 6 Phần lớn'));
    expect(bar, findsNothing);
    expect(find.descendant(
        of: part, matching: find.text('Chưa xác minh tiến độ')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
