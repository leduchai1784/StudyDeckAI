import 'catalog_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_answer_option.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/flashcard/screens/deck_list_screen.dart';

void main() {
  useCatalogFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ui-consistency-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(375, 812),
    Size(430, 932),
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('Deck catalog, search empty and filter $size scale $scale',
          (tester) async {
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          debugPrint(details.toString());
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          if (CloudLearningCatalog.enabled) {
            await CloudLearningCatalog.instance.load('cefr');
            await CloudLearningCatalog.instance.ieltsTopics();
          }
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: const DeckListScreen()));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'deck list');
        await tester.enterText(find.byType(TextField), 'no-results-ui-check');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'empty search');
        await tester.tap(find.byTooltip('Bộ lọc nâng cao'));
        await tester.pumpAndSettle();
        expect(find.text('Áp dụng'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'filter sheet');
      });
      testWidgets(
          'Grammar theory, exercise and locked answer $size scale $scale',
          (tester) async {
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          debugPrint(details.toString());
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester
            .runAsync(() => GrammarLessonsRepository.instance.getAllLessons());
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const GrammarLessonDetailScreen(lessonId: 'grm_01_word_forms'),
        ));
        await tester.pumpAndSettle();
        final theoryError = tester.takeException();
        if (theoryError is FlutterError) {
          debugPrint(theoryError.toString(minLevel: DiagnosticLevel.hidden));
        }
        expect(theoryError, isNull, reason: 'theory');
        await tester.ensureVisible(find.textContaining('Luyện tập (').first);
        await tester.tap(find.textContaining('Luyện tập (').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'exercise');
        final first = find.byType(GrammarAnswerOption).first;
        await tester.ensureVisible(first);
        await tester.tap(first);
        await tester.pumpAndSettle();
        expect(tester.widget<GrammarAnswerOption>(first).answered,
            !CloudLearningCatalog.enabled);
        expect(tester.widget<GrammarAnswerOption>(first).selected, isTrue);
        if (CloudLearningCatalog.enabled) {
          expect(find.textContaining('Đáp án chính xác là:'), findsNothing);
          expect(find.text('Nộp bài'), findsOneWidget);
        }
        expect(tester.takeException(), isNull, reason: 'answer feedback');
      });
    }
  }
}
