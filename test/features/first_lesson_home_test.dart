import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scenario in [
      'preferred',
      'continuing',
      'due',
      'default',
      'warmup',
      'empty'
    ]) {
      testWidgets('Home $scenario action at ${width.toInt()} dp', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var returns = 0;
        final router = GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, __) => Scaffold(
                      body: SingleChildScrollView(
                          child: HomeFoundation(
                              onActivityReturned: () async {
                                returns++;
                              },
                              data: HomeSnapshot(
                    streak: 0,
                    dueCount:
                        (scenario == 'due' || scenario == 'continuing') ? 2 : 0,
                    continuingDeck: scenario == 'continuing' ? 'A1' : null,
                    continuingIndex: scenario == 'continuing' ? 7 : 0,
                    warmup: scenario == 'warmup',
                    firstLesson: scenario == 'default' || scenario == 'empty'
                        ? null
                        : const FirstLessonSuggestion(
                            id: 'fixture-grammar',
                            title: 'Existing grammar fixture',
                            route: '/grammar/lesson',
                            extra: {'lessonId': 'fixture-grammar'}),
                    entryCheckReason: null,
                    roadmap: RoadmapDailyGoalSummary(
                        targetLessons:
                            scenario == 'warmup' || scenario == 'empty' ? 0 : 1,
                        completedLessons: 0,
                        remainingLessons: 1,
                        progressPercent: 0,
                        timeGoalLabel: '15 phút',
                        subtitle: '',
                        nextLessonId: '',
                        nextLessonTitle: '',
                        nextLessonRoute: '/learning'),
                  ))))),
          GoRoute(
              path: '/grammar/lesson',
              builder: (_, state) =>
                  Text('Selected ${(state.extra as Map)['lessonId']}')),
          GoRoute(
              path: '/flashcard-review',
              builder: (_, state) =>
                  Text('Cards ${(state.extra as Map)['mode']} at '
                      '${(state.extra as Map)['startIndex']}')),
          GoRoute(
              path: '/learning',
              builder: (_, __) => const Text('Default catalog')),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(
            MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.4 : 1),
                  ),
                  child: child!,
                ),
            ));
        await tester.pumpAndSettle();
        if (scenario == 'warmup') {
          expect(find.text('Thử một bài khởi động'), findsOneWidget);
          expect(find.text('Tự chọn bài'), findsOneWidget);
          expect(find.text('15 phút/ngày'), findsNothing);
        }
        expect(tester.takeException(), isNull);
        final action = switch (scenario) {
          'continuing' => 'Học tiếp',
          'due' => 'Ôn ngay',
          'preferred' || 'warmup' => 'Học bài này',
          _ => 'Chọn bài',
        };
        expect(find.text('2 thẻ đến hạn'),
            scenario == 'continuing' ? findsOneWidget : findsNothing);
        if (scenario == 'due') {
          expect(find.textContaining('2 thẻ đến hạn'), findsOneWidget);
        }
        await tester.ensureVisible(find.text(action));
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        expect(
            find.text(switch (scenario) {
              'preferred' || 'warmup' => 'Selected fixture-grammar',
              'continuing' => 'Cards study at 7',
              'due' => 'Cards smart_review at 0',
              _ => 'Default catalog'
            }),
            findsOneWidget);
        if (scenario != 'default' && scenario != 'empty') {
          expect(router.canPop(), isTrue);
          router.pop();
          await tester.pumpAndSettle();
          expect(returns, 1);
          expect(find.text(action), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
