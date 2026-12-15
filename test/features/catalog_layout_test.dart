import 'catalog_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_hub_screen.dart';

void main() {
  useCatalogFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('catalog-layout-owner');
  });

  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(375, 812),
    Size(430, 932),
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(800, 1280),
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      Future<void> mount(WidgetTester tester, Widget screen) async {
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          await GrammarLessonsRepository.instance.getAllLessons();
          await EduwordsService().fetchWordsByLevel();
          await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: screen,
          ));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await tester.pumpAndSettle();
      }

      testWidgets('Grammar catalog and empty search $size scale $scale',
          (tester) async {
        await mount(tester, const CourseListScreen());
        expect(tester.takeException(), isNull, reason: 'grammar catalog');
        await tester.tap(find.text('Nâng Cao (Band 7+)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'advanced grammar');
        await tester.tap(find.text('Toàn Tập (25 Chủ Đề)'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'no-results-ui-check');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'empty search');
        await tester.tap(find.byTooltip('Xóa từ khóa'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Từ Loại & Cấu Tạo Từ').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'selected grammar part');
      });

      testWidgets('IELTS and CEFR catalog $size scale $scale', (tester) async {
        await mount(tester, const LearningRoadmapScreen(initialTab: 'cefr'));
        expect(tester.takeException(), isNull, reason: 'catalog levels');
      });

      for (final hub in <String, Widget>{
        'listening': const ListeningHubScreen(),
        'reading': const ReadingHubScreen(),
        'speaking': const SpeakingHubScreen(),
        'writing': const WritingHubScreen(),
      }.entries) {
        testWidgets('${hub.key} hub $size scale $scale', (tester) async {
          await mount(tester, hub.value);
          expect(tester.takeException(), isNull, reason: '${hub.key} hub');
          if (hub.key == 'reading') {
            await tester.enterText(
                find.byType(TextField), 'no-results-ui-check');
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull,
                reason: 'reading empty search');
            await tester.enterText(find.byType(TextField), 'Cam');
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull,
                reason: 'reading search results');
          }
        });
      }
    }
  }
}
