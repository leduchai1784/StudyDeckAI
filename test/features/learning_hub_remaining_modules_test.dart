import 'catalog_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/create_flashcard_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/personal_decks_screen.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_practice_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';

void main() {
  useCatalogFixture();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('hub-audit-user-a');
    GrammarLessonsRepository.instance.clearCache();
  });

  testWidgets(
      'CambridgeTestsListScreen shows real question count and no fabricated view stats',
      (tester) async {
    const sampleTest = ListeningTest(
      id: 'cam10_test1',
      title: 'Cambridge 10 Test 1',
      subtitle: 'Part 1 - 4',
      bookSeries: 10,
      bandTarget: 'Band 6.0 - 7.5',
      durationMinutes: 30,
      declaredTotalQuestions: 40,
      sections: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const CambridgeTestsListScreen(
          volume: 10,
          tests: [sampleTest],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Test 1'), findsOneWidget);
    expect(find.text('40 câu hỏi'), findsOneWidget);
    expect(find.textContaining('lượt làm'), findsNothing);
    expect(find.textContaining('45.1k'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CourseListScreen does not render unverified local completion badges in Cloud mode',
      (tester) async {
    await tester.runAsync(() async {
      await GrammarLessonsRepository.instance.getAllLessons();
    });
    await RoadmapProgressService().recordLessonCompleted(
      'grm_01_word_forms',
      durationMinutes: 15,
      lessonTitle: 'Word Forms',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const CourseListScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Từ Loại & Cấu Tạo Từ'), findsOneWidget);
    await tester.tap(find.text('Từ Loại & Cấu Tạo Từ'));
    await tester.pumpAndSettle();

    expect(find.text('Đã xong'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'PersonalDecksScreen recovers from corrupt envelope and fails closed on A->B switch while create sheet is open',
      (tester) async {
    final ownerKey =
        'user:${Uri.encodeComponent('hub-audit-user-a')}:private:v1';
    SharedPreferences.setMockInitialValues({ownerKey: '{corrupt-json'});

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const PersonalDecksScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể tải danh sách bộ thẻ trên thiết bị.'),
      findsOneWidget,
    );

    SharedPreferences.setMockInitialValues({});
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể tải danh sách bộ thẻ trên thiết bị.'),
      findsNothing,
    );
    expect(find.text('Bộ thẻ của bạn'), findsOneWidget);

    // Open Create Deck sheet while owned by User A
    await tester.tap(find.text('Tạo Deck mới').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Retained A Deck');

    // Switch active account A -> B while retained sheet is open
    UserScope.instance.selectForTesting('hub-audit-user-b');
    await tester.pump();

    await tester.pumpAndSettle();

    // The stale lease now hides the private draft before another tap is
    // possible. Neither account must receive the retained unsubmitted deck.
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Tạo Bộ Thẻ Mới'), findsNothing);
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    final decksForB = await FlashcardProgressService().getCustomDecks();
    expect(decksForB.any((d) => d.name == 'Retained A Deck'), isFalse);
    UserScope.instance.selectForTesting('hub-audit-user-a');
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    final decksForA = await FlashcardProgressService().getCustomDecks();
    expect(decksForA.any((d) => d.name == 'Retained A Deck'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CreateFlashcardScreen resets submitting state on write error and fails closed on A->B switch without writing into B',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const CreateFlashcardScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Meticulous');
    await tester.enterText(fields.at(1), 'Tỉ mỉ, kỹ lưỡng');

    // 1. Corrupt private envelope right before submit
    final ownerKey =
        'user:${Uri.encodeComponent('hub-audit-user-a')}:private:v1';
    SharedPreferences.setMockInitialValues({ownerKey: '{corrupt-envelope'});

    final saveBtn = find.text('Lưu từ vựng');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(
      find.text('Chưa lưu được từ vựng. Kiểm tra bộ thẻ rồi thử lại.'),
      findsOneWidget,
    );
    // The failed storage refresh removes the submit control until a successful retry.
    expect(find.text('Không thể tải danh sách bộ thẻ trên thiết bị.'), findsOneWidget);
    expect(saveBtn, findsNothing);

    // Restore storage and retry without losing the original draft.
    SharedPreferences.setMockInitialValues({});
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(find.byType(TextFormField).first)
        .controller!.text, 'Meticulous');
    final submit = tester.widget<ElevatedButton>(
      find.byKey(const ValueKey('personal-word-save')),
    ).onPressed;
    expect(submit, isNotNull);

    // An already-captured callback must fail closed after an account switch.
    UserScope.instance.selectForTesting('hub-audit-user-b');
    await tester.pump();
    submit!();
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    expect(saveBtn, findsNothing);
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    final wordsForB = await FlashcardProgressService().getCustomWords();
    expect(wordsForB, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'WritingTranslationPracticeScreen handles corrupt local progress and fails closed on A->B switch without writing into B',
      (tester) async {
    final ownerKey =
        'user:${Uri.encodeComponent('hub-audit-user-a')}:private:v1';
    SharedPreferences.setMockInitialValues({ownerKey: '{corrupt-envelope'});

    const exercise = WritingTranslationExercise(
      id: 'buoc1-audit',
      exerciseId: 'buoc1-audit',
      title: 'Audit Translation',
      topic: WritingTranslationTopicInfo(
        en: 'Education',
        question: 'Translate basic sentences',
        taskType: 'Bước 1',
      ),
      bandTarget: 'Bước 1',
      step: 1,
      orderIndex: 1,
      sentences: [
        WritingTranslationSentence(
          vi: 'Học mỗi ngày.',
          hint: 'Study every day.',
          answer: 'Study every day.',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const WritingTranslationPracticeScreen(exercise: exercise),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Học mỗi ngày.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Capture a queued submission while A owns the route. Switching to B
    // must reject that submission before feedback or a persistence attempt.
    SharedPreferences.setMockInitialValues({});
    await tester.enterText(find.byType(TextField), 'Study every day.');
    await tester.pump();
    final submitBtn = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Gửi bản dịch',
    );
    expect(submitBtn, findsOneWidget);
    final submit = tester.widget<IconButton>(submitBtn).onPressed;
    expect(submit, isNotNull);

    UserScope.instance.selectForTesting('hub-audit-user-b');
    await tester.pump();
    submit!();
    await tester.pumpAndSettle();

    expect(find.text('Bản dịch tham khảo'), findsNothing);
    expect(find.text('Thử lưu lại'), findsNothing);
    final completedForB = await WritingTranslationRepository.instance
        .getCompletedSentenceIndices('buoc1-audit');
    expect(completedForB, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
