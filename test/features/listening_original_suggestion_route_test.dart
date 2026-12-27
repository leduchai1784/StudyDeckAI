import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';

void main() {
  test('explicit Listening selects the bundled script practice without invented time', () async {
    final result = await RecommendationService().suggest(
      roadmapSkills: {'listening'}, studyMinutes: 5,
    );
    expect(result?.lesson.id, ListeningOriginalPractice.id);
    expect(result?.lesson.route, '/listening/studydeck-practice');
    expect(result?.lesson.title, contains('40 câu'));
    expect(result?.lesson.title, contains('Bản đọc máy'));
    expect(result?.reason, isNot(contains('5 phút')));
    expect(result?.reason, isNot(contains('Band')));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final switchOwner in [false,true]) {
        testWidgets('original Listening suggestion opens exact source $width dark=$dark switch=$switchOwner',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          final scope = UserScope.instance..selectForTesting('listener-a');
          addTearDown(() => scope.selectForTesting(null));
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
          addTearDown(tester.view.reset);
          final result = await RecommendationService().suggest(
            roadmapSkills: {'listening'}, studyMinutes: 5,
          );
          final lesson = result!.lesson;
          final route = userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == lesson.route);
          final router = GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home fixture'))),
            route,
          ]);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          router.push<void>(lesson.route, extra: lesson.extra);
          if (switchOwner) scope.selectForTesting('listener-b');
          await tester.pumpAndSettle();
          expect(find.byType(ListeningTestScreen), findsOneWidget);
          if (switchOwner) {
            expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'), findsOneWidget);
            expect(find.text('Bản đọc máy có sẵn'), findsNothing);
          } else {
            expect(find.text('Luyện nghe StudyDeck'), findsOneWidget);
            expect(find.text('Bản đọc máy có sẵn'), findsOneWidget);
            expect(find.text('Có chấm'), findsOneWidget);
            // The source must be heard before inputs become available.
            final field = find.byKey(const ValueKey('reference-answer-0:0'));
            if (field.evaluate().isEmpty) {
              await tester.scrollUntilVisible(field, 140,
                  scrollable: find.byType(Scrollable).first);
            }
            expect(tester.widget<TextField>(field).enabled, isFalse);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
