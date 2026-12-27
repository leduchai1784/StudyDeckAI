import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  test('production vocabulary adapter suggests a current playable topic reference',
      () async {
    final result =
        await FirstLessonService().suggest(PracticePriority.vocabulary);
    expect(result, isNotNull);
    expect(result!.route, '/ielts-topic');
    expect(result.extra, isA<VocabularyTopicSummary>());
    final summary = result.extra as VocabularyTopicSummary;
    expect(result.id, summary.cefrLevel);
    expect(summary.lessonId, 'combined-cefr-${result.id}');
    // The shared fixture includes pending expanded A1–B2; these must not
    // bypass the canonical preview gate just because base raw words exist.
    expect(result.id, anyOf('C1', 'C2'));
    final topic = await CloudLearningCatalog().vocabularyTopic(summary);
    expect(topic['words'], isNotEmpty);
    expect(isVocabularyTopicPreview(topic), isFalse);
  });
  test('selected IELTS vocabulary can start a real playable topic without prior scores',
      () async {
    UserScope.instance.selectForTesting('ielts-starter-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    // The fixture serves the actual bundled IELTS legacy source through
    // production PostgREST summary and detail contracts, not a fake rank.
    final catalog = CloudLearningCatalog();
    final page = await catalog.vocabularyPage(VocabularyCollection.ieltsLegacy);
    final first = page.items.first;
    final expected = await catalog.vocabularyTopic(first);
    expect(expected['words'], isNotEmpty);
    expect(isVocabularyTopicPreview(expected), isFalse);

    final result = await RecommendationService().suggest(
      priority: PracticePriority.reading,
      roadmapSkills: {'ielts'},
      studyMinutes: 5,
    );
    expect(result, isNotNull);
    final lesson = result!.lesson;
    expect(lesson.route, '/ielts-topic');
    expect(lesson.id, expected['id']);
    expect(lesson.title, expected['title']);
    expect(lesson.extra, isA<VocabularyTopicSummary>());
    final summary = lesson.extra as VocabularyTopicSummary;
    expect(summary.collection, VocabularyCollection.ieltsLegacy);
    expect(summary.lessonId, first.lessonId);
    expect(summary.courseId, first.courseId);
    expect(summary.orderIndex, first.orderIndex);
    expect(summary.releaseDescription, first.releaseDescription);
    expect(summary.cefrLevel, isNull);
    expect(result.reason, contains('từ vựng IELTS'));
    expect(result.reason, isNot(contains('5 phút')));
    expect(result.reason, isNot(contains('Band')));
  });

  test('production grammar adapter passes real lesson ID to shared route',
      () async {
    final result = await FirstLessonService().suggest(PracticePriority.grammar);
    expect(result, isNotNull);
    expect(result!.route, '/grammar/lesson');
    expect((result.extra as Map)['lessonId'], result.id);
  });
}
