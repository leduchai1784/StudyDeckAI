import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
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
  test('production grammar adapter passes real lesson ID to shared route',
      () async {
    final result = await FirstLessonService().suggest(PracticePriority.grammar);
    expect(result, isNotNull);
    expect(result!.route, '/grammar/lesson');
    expect((result.extra as Map)['lessonId'], result.id);
  });
}
