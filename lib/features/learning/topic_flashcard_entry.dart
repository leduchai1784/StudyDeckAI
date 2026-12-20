import '../../core/storage/user_scope.dart';
import '../../models/edu_word.dart';
import '../../models/vocabulary_completeness.dart';
import '../../services/flashcard_progress_service.dart';

bool isVocabularyTopicPreview(Map<String, dynamic> topic) =>
    topic['catalog_preview'] == true ||
    (topic['words'] as List).any(
      (word) => const [
        'pending',
        'pending_review',
        'rejected',
      ].contains(word['review_status']),
    );

Future<Map<String, dynamic>> prepareTopicFlashcardEntry(
  Map<String, dynamic> topic, {
  UserLease? lease,
}) async {
  lease?.validate(writing: true);
  final id = topic['id'] as String;
  final rawWords = (topic['words'] as List).cast<Map<String, dynamic>>();
  if (rawWords.isEmpty || isVocabularyTopicPreview(topic)) {
    throw StateError('Vocabulary study is not available for this topic');
  }

  // Validate the payload before writing a resume checkpoint.
  final words = rawWords.map(EduWord.fromJson).toList();
  final wordIds = rawWords.map((word) => word['id'] as int).toList();
  final service = FlashcardProgressService();
  final progress = await service.getDeckProgress(id);
  lease?.validate(writing: true);
  var start = progress?.lastStudiedIndex ?? 0;
  if (progress?.lastViewedWordId case final wordId?) {
    final matched = wordIds.indexOf(wordId);
    start = matched < 0 ? 0 : matched;
  }
  start = start.clamp(0, words.length - 1);
  await service.saveDeckCheckpoint(
    id,
    wordIds: wordIds,
    index: start,
    title: topic['title'] as String?,
    catalogLessonId: topic['catalog_lesson_id'] as String?,
    catalogCollection:
        topic['catalog_collection'] as String? ??
        (cefrLevels.contains(id) ? 'cefr' : null),
  );
  lease?.validate(writing: true);
  return {
    'level': id,
    'levelTitle': topic['title'],
    'mode': 'study',
    'customWords': words,
    'startIndex': start,
  };
}

Future<Map<String, dynamic>> prepareTopicFlashcardRoute(
  Map<String, dynamic> topic, {
  UserLease? lease,
}) async {
  final arguments = await prepareTopicFlashcardEntry(topic, lease: lease);
  return {
    ...arguments,
    if (const {'ieltsLegacy', 'ieltsOpen', 'expandedTopic'}
        .contains(topic['catalog_collection']))
      'ieltsPractice': true,
  };
}
