import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('presentation-fixture');
  });

  const home = HomeSnapshot(
    name: 'Người học với tên hiển thị dài',
    streak: 0,
    dueCount: 0,
    roadmap: RoadmapDailyGoalSummary(
      studyTime: DailyStudyTime(goalMinutes: 15),
      completedLessons: 0,
      subtitle: '',
      nextLessonId: '',
      nextLessonTitle: '',
      nextLessonRoute: '/learning',
    ),
  );
  final screens = <String, Widget Function()>{
    'Learning': () => const LearningOverview(),
    'AI': () => const AiCenterOverview(),
    'Home': () => const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: HomeFoundation(data: home),
          ),
        ),
  };

  for (final width in [320.0, 390.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final screen in screens.entries) {
        testWidgets('${screen.key} fits $width with text scale $scale',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: screen.value(),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (screen.key == 'Learning') {
            await tester.enterText(find.byType(TextField), 'khong-co-hoc-lieu');
            await tester.pumpAndSettle();
            expect(find.text('Không tìm thấy kỹ năng phù hợp'), findsOneWidget);
            await tester.ensureVisible(find.text('Thử lại'));
            await tester.tap(find.text('Thử lại'));
            await tester.pumpAndSettle();
            expect(find.text('IELTS'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
