import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';

void main() {
  for (final switchOwner in [false, true]) {
    testWidgets('recommended original Reading uses actual practice route; switch=$switchOwner',
        (tester) async {
      final scope = UserScope.instance..selectForTesting('reading-a');
      addTearDown(() => scope.selectForTesting(null));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final result = await RecommendationService().suggest(
        roadmapSkills: {'reading'}, studyMinutes: 5,
      );
      final lesson = result!.lesson;
      final route = userRoutes.whereType<GoRoute>()
          .singleWhere((route) => route.path == lesson.route);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home fixture'))),
        route,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      // Push first, then switch before the next frame to test the captured
      // recommendation lease rather than just checking a route-time owner.
      router.push<void>(lesson.route, extra: lesson.extra);
      if (switchOwner) scope.selectForTesting('reading-b');
      await tester.pumpAndSettle();
      if (switchOwner) {
        expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
        expect(find.text('A library for bicycles'), findsNothing);
      } else {
        expect(find.byType(ReadingOriginalPracticeScreen), findsOneWidget);
        expect(find.text('A library for bicycles'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('reading-original-questions')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('reading-original-answer-0-1')));
        await tester.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          await tester.tap(find.text('Câu tiếp'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Nộp bài'));
        await tester.pumpAndSettle();
        expect(find.text('Còn 5 câu bỏ trống.'), findsOneWidget);
        await tester.tap(find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
        await tester.pumpAndSettle();
        expect(find.text('Đúng 1/6 câu'), findsOneWidget);
        expect(find.textContaining('không quy đổi điểm IELTS'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
