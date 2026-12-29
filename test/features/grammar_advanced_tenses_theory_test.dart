import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';
import 'package:studydeck_ai/services/grammar_timebox_service.dart';

import 'catalog_fixture.dart';

void main() {
  final source = (jsonDecode(
          File('assets/data/grammar_lessons.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();
  final advanced = source.singleWhere((row) => row['id'] == 'b2_tenses_v2');
  final basic = source.singleWhere((row) => row['id'] == 'grm_06_tenses');
  final rawSubtopics =
      (advanced['subtopics'] as List).cast<Map<String, dynamic>>();
  useCatalogFixture(grammarLessons: [advanced, basic]);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
  }

  for (final (width, brightness, scale) in [
    (320.0, Brightness.light, 1.0),
    (390.0, Brightness.light, 1.0),
    (320.0, Brightness.dark, 1.5),
    (390.0, Brightness.dark, 1.0),
  ]) {
    testWidgets('Advanced Tenses exact source theory $width $brightness $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('advanced-tenses-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      GrammarLessonsRepository.instance.clearCache();
      addTearDown(GrammarLessonsRepository.instance.clearCache);
      final route = userRoutes
          .whereType<GoRoute>()
          .singleWhere((route) => route.path == '/grammar/lesson');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const CourseListScreen()),
        route,
      ]);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        final loaded = await GrammarLessonsRepository.instance
            .getLessonById('b2_tenses_v2');
        expect(loaded!.subtopics.length, 10);
        for (final (index, sub) in loaded.subtopics.indexed) {
          final raw = rawSubtopics[index];
          expect(sub.id, raw['id']);
          expect(sub.title, raw['title']);
          expect(sub.questions.length, 20);
          expect(hasGrammarTheory(sub), isFalse);
          expect(sub.questions.every((question) => !question.hasAnswerKey),
              isTrue);
        }
        await tester.pumpWidget(MaterialApp.router(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ));
      });
      await settle(tester);
      unawaited(router.push<void>('/grammar/lesson',
          extra: {'lessonId': 'b2_tenses_v2'}));
      await settle(tester);
      expect(find.byType(GrammarLessonDetailScreen), findsOneWidget);

      // The first source section really has no theory; do not fill it with
      // content from the separate foundation lesson or the next section.
      expect(find.text('Mục này chưa có nội dung lý thuyết.'), findsOneWidget);
      expect(find.textContaining('Đã xem 0/9'), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar-theory-end')), findsNothing);

      for (final section in rawSubtopics.skip(1)) {
        await tester.tap(find.text('Mục tiếp'));
        await settle(tester);
        final parts = (section['title'] as String)
            .split(' | ').map((part) => part.trim()).toList();
        expect(parts.length, greaterThan(1));
        expect(find.text(parts.first), findsWidgets);
        expect(find.text(section['title'] as String), findsNothing);
        expect(find.text('Mục này chưa có nội dung lý thuyết.'), findsNothing);
        for (final exactBody in parts.skip(1).where((part) => part.isNotEmpty)) {
          expect(find.text(exactBody), findsWidgets);
        }
        final end = find.byKey(const ValueKey('grammar-theory-end'));
        expect(end, findsOneWidget);
        await tester.ensureVisible(end);
        await settle(tester);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Sang bài tập'));
      await settle(tester);
      // Displaying source theory does not grant a scoring release.
      expect(find.text('Thử lại kiểm tra chấm điểm'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

