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
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';

import 'catalog_fixture.dart';

void main() {
  final source = (jsonDecode(
    File('assets/data/grammar_lessons.json').readAsStringSync(),
  ) as List)
      .cast<Map<String, dynamic>>();
  final reference = source.firstWhere(
    (lesson) => lesson['category'] == 'reference' && lesson['partNumber'] == 1,
  );
  useCatalogFixture(grammarLessons: [reference]);
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Grammar catalog owner before destination mount $width dark=$dark',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          SharedPreferences.setMockInitialValues({});
          UserScope.instance.selectForTesting('grammar-owner-a');
          addTearDown(() => UserScope.instance.selectForTesting(null));
          GrammarLessonsRepository.instance.clearCache();
          final router = GoRouter(
            initialLocation: '/learning/grammar',
            routes: userRoutes,
          );
          addTearDown(router.dispose);
          await tester.runAsync(() async {
            await GrammarLessonsRepository.instance.getAllLessons();
            await tester.pumpWidget(
              MaterialApp.router(
                theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.5)),
                  child: child!,
                ),
              ),
            );
          });
          await settle(tester);
          final group = find.byKey(const ValueKey('grammar-part-1'));
          await tester.ensureVisible(group);
          await tester.tap(group);
          await settle(tester);
          final lesson = find.byKey(
            ValueKey('grammar-lesson-${reference['id']}'),
          );
          await tester.ensureVisible(lesson);
          await tester.tap(lesson);
          UserScope.instance.selectForTesting('grammar-owner-b');
          await settle(tester);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/grammar/lesson');
          expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget,
              reason:
                  'Route from A must not open B lesson. Visible theory/exercise tabs: ${find.text('Lý thuyết').evaluate().length}/${find.text('Bài tập').evaluate().length}.');
          expect(find.text('Lý thuyết'), findsNothing);
          expect(find.text('Bài tập'), findsNothing);
          await tester.tap(find.byTooltip('Quay lại'));
          await settle(tester);
          expect(find.byType(CourseListScreen), findsOneWidget);
          // B can deliberately open its own lesson after the catalog refresh.
          if (group.evaluate().isNotEmpty) {
            await tester.ensureVisible(group);
            await tester.tap(group);
            await settle(tester);
          }
          await tester.ensureVisible(lesson);
          await tester.tap(lesson);
          await settle(tester);
          expect(find.text('Lý thuyết'), findsOneWidget);
          expect(find.text('Bài tập'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
