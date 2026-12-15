import 'catalog_fixture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

void main() {
  useCatalogFixture();
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GrammarLessonsRepository Tests', () {
    final repository = GrammarLessonsRepository.instance;

    setUp(() {
      repository.clearCache();
    });

    test('Loads all 31 grammar lessons from assets/data/grammar_lessons.json',
        () async {
      final lessons = await repository.getAllLessons();
      expect(lessons.length, 31);
    });

    test('Filters 25 reference lessons (Toàn tập 25 chủ đề)', () async {
      final refLessons = await repository.getReferenceLessons();
      expect(refLessons.length, 25);
      for (final l in refLessons) {
        expect(l.category, 'reference');
      }
    });

    test('Filters 6 advanced lessons (Nâng cao theo Band)', () async {
      final advLessons = await repository.getAdvancedLessons();
      expect(advLessons.length, 6);
      for (final l in advLessons) {
        expect(l.category, 'advanced');
      }
    });

    test('Finds lesson by ID and Slug', () async {
      final byId = await repository.getLessonById('grm_01_word_forms');
      expect(byId, isNotNull);
      expect(byId!.titleEn, 'Word Forms');
      expect(byId.theorySections, isNotEmpty);
      expect(byId.questions, isNotEmpty);

      final bySlug = await repository.getLessonById('grm-tenses');
      expect(bySlug, isNotNull);
      expect(bySlug!.titleEn, 'English Tenses');

      final notFound = await repository.getLessonById('non_existent_random_id');
      expect(notFound, isNull);
    });

    test('All lessons have valid theory sections and question banks', () async {
      final lessons = await repository.getAllLessons();
      for (final l in lessons) {
        expect(l.id, isNotEmpty);
        expect(l.slug, isNotEmpty);
        expect(l.title, isNotEmpty);
        expect(l.theorySections, isNotEmpty,
            reason: 'Lesson ${l.id} should have theorySections');
        expect(l.questions, isNotEmpty,
            reason: 'Lesson ${l.id} should have questions');

        for (final q in l.questions) {
          expect(q.id, isNotEmpty);
          expect(q.questionText, isNotEmpty);
          expect(q.options.length, greaterThanOrEqualTo(2),
              reason:
                  'Question ${q.id} in ${l.id} should have at least 2 options');
          if (CloudLearningCatalog.enabled) {
            expect(q.hasAnswerKey, isFalse);
            expect(q.correctIndex, -1);
            expect(q.explanation, isEmpty);
          } else {
            expect(q.correctIndex, inInclusiveRange(0, q.options.length - 1));
            expect(q.explanation, isNotEmpty);
          }
        }
      }
    });

    test('In-memory cache returns cached instance on subsequent calls',
        () async {
      final firstCall = await repository.getAllLessons();
      final secondCall = await repository.getAllLessons();
      expect(identical(firstCall, secondCall), isTrue);
    });

    test('Groups 25 reference lessons accurately into 6 official parts',
        () async {
      final grouped = await repository.getGroupedReferenceLessons();
      expect(grouped.keys.length, 6);
      expect(grouped.keys.toList()..sort(), [1, 2, 3, 4, 5, 6]);

      int totalGrouped = 0;
      for (int i = 1; i <= 6; i++) {
        final partLessons = grouped[i]!;
        expect(partLessons, isNotEmpty);
        totalGrouped += partLessons.length;
        for (final l in partLessons) {
          expect(l.partNumber, i);
          expect(l.partTitle, isNotNull);
        }
      }
      expect(totalGrouped, 25);
    });

    test(
        'Validates subtopics structure, theory tables and mixed review quizzes',
        () async {
      final lessons = await repository.getAllLessons();
      int grandTotalQuestions = 0;

      for (final l in lessons) {
        expect(l.subtopics, isNotEmpty,
            reason: 'Lesson ${l.id} must have subtopics');

        int lessonSubtopicQCount = 0;
        bool hasMixedReview = false;

        for (final sub in l.subtopics) {
          expect(sub.id, isNotEmpty);
          expect(sub.title, isNotEmpty);
          if (sub.isMixedReview) hasMixedReview = true;
          lessonSubtopicQCount += sub.questions.length;

          // Check theory tables structure
          for (final table in sub.theoryTables) {
            expect(table.headers, isNotEmpty);
            expect(table.rows, isNotEmpty);
          }
        }

        expect(lessonSubtopicQCount, l.questions.length,
            reason:
                'Subtopics questions sum must equal lesson questions in ${l.id}');
        if (hasMixedReview) {
          expect(l.subtopics.any((s) => s.isMixedReview), isTrue);
        }

        grandTotalQuestions += l.questions.length;
      }

      // 24 of 25 reference lessons have a dedicated mixed review subtopic
      final refLessons = lessons.where((l) => l.category == 'reference');
      final refWithMixed = refLessons
          .where((l) => l.subtopics.any((s) => s.isMixedReview))
          .length;
      expect(refWithMixed, 24);

      expect(grandTotalQuestions, 7246);
    });
  });
}
