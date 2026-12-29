import 'package:flutter/foundation.dart' show kReleaseMode;

import '../../core/storage/user_scope.dart';
import '../../models/edu_word.dart';
import '../../models/vocabulary_catalog.dart';
import '../../models/vocabulary_completeness.dart';
import '../../services/flashcard_progress_service.dart';
import '../../services/vocabulary_practice_source.dart';

bool isVocabularyTopicPreview(Map<String, dynamic> topic) =>
    topic['catalog_preview'] == true ||
    (topic['words'] as List).any(
      (word) => const [
        'pending',
        'pending_review',
        'rejected',
      ].contains(word['review_status']),
    );

/// The expanded topic import intentionally preserves pending source metadata.
/// Current bound owner approval of every word is what opens that exact topic,
/// not an expert/course-level approval. Do not apply this to legacy, Open,
/// rejected, unbound, mixed-review, or preview payloads.
bool isOwnerApprovedPendingExpandedTopic(
    Map<String, dynamic> topic, VocabularyCollection collection) {
  final words = topic['words'];
  return collection == VocabularyCollection.expandedTopic &&
      topic['catalog_collection'] == collection.name &&
      const {'pending', 'pending_review'}.contains(topic['review_status']) &&
      topic['catalog_owner_approved'] == true &&
      topic['catalog_preview'] == false &&
      words is List && words.isNotEmpty &&
      words.every((word) =>
          word is Map && word['review_status'] == 'approved');
}

/// In-memory, owner-bound deck payload produced after current topic review.
/// A raw list plus a current account lease is not a catalog launch proof.
class ReviewedVocabularyLaunch {
  ReviewedVocabularyLaunch._(this.deckId, this.lease, List<EduWord> words,
      this.sourceBinding) : words = List.unmodifiable(words);

  final String deckId;
  final UserLease lease;
  final List<EduWord> words;
  /// Null for older/fixture payloads without exact canonical release proof.
  final VocabularyPracticeSourceBinding? sourceBinding;
}

/// Used by the current approved catalog/roadmap producers, never by a legacy
/// route to authorize arbitrary caller words. Release builds also require
/// the catalog's exact lesson/course binding or the combined CEFR sources.
ReviewedVocabularyLaunch bindReviewedVocabularyTopic(
    Map<String, dynamic> topic, UserLease lease) {
  lease.validate();
  final id = topic['id'];
  final raw = (topic['words'] as List).cast<Map<String, dynamic>>();
  bool nonempty(Object? value) => value is String && value.trim().isNotEmpty;
  final collection = VocabularyCollection.values.where((value) =>
      value.name == topic['catalog_collection']).firstOrNull;
  final sourceBound = collection != null &&
      nonempty(topic['catalog_lesson_id']) &&
      nonempty(topic['catalog_course_id']);
  final sources = topic['catalog_source_topics'];
  final combinedBound = sources is List && sources.isNotEmpty &&
      sources.every((source) => source is Map &&
          nonempty(source['id']) &&
          nonempty(source['catalog_lesson_id']) &&
          nonempty(source['catalog_course_id']));
  if (id is! String || id.trim().isEmpty || raw.isEmpty ||
      isVocabularyTopicPreview(topic) ||
      (collection?.previewOnly == true &&
          topic['catalog_owner_approved'] != true) ||
      (kReleaseMode && !sourceBound && !combinedBound)) {
    throw const FormatException('Reviewed vocabulary source unavailable');
  }
  final words = raw.map(EduWord.fromJson).toList();
  if (words.any((word) => word.id <= 0 || word.title.trim().isEmpty) ||
      words.map((word) => word.id).toSet().length != words.length) {
    throw const FormatException('Invalid reviewed vocabulary membership');
  }
  final binding = VocabularyPracticeSourceBinding.fromTopic(topic);
  // A playable legacy/source shape may not yet supply v2 metadata. Keep
  // ordinary practice available without giving its score Hybrid provenance.
  // A supplied non-null proof must still match the exact displayed words.
  if (binding != null && !binding.matchesWords(words)) {
    throw const FormatException('Reviewed vocabulary identity changed');
  }
  lease.validate();
  return ReviewedVocabularyLaunch._(id, lease, words, binding);
}

Future<Map<String, dynamic>> prepareTopicFlashcardEntry(
  Map<String, dynamic> topic, {
  UserLease? lease,
}) async {
  // Capture before touching any progress or approved payload. A null input
  // retains the previous legacy/guest validation contract, but still binds
  // the route to the exact account generation that prepared these words.
  final sourceLease = lease ?? UserScope.instance.capture();
  sourceLease.validate(writing: lease != null);
  final id = topic['id'] as String;
  final rawWords = (topic['words'] as List).cast<Map<String, dynamic>>();
  if (rawWords.isEmpty || isVocabularyTopicPreview(topic)) {
    throw StateError('Vocabulary study is not available for this topic');
  }

  // Validate and bind the payload before writing a resume checkpoint.
  final launch = bindReviewedVocabularyTopic(topic, sourceLease);
  final words = launch.words;
  final wordIds = rawWords.map((word) => word['id'] as int).toList();
  final service = FlashcardProgressService();
  final progress = await service.getDeckProgress(id);
  sourceLease.validate(writing: lease != null);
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
  sourceLease.validate(writing: lease != null);
  return {
    'level': id,
    'levelTitle': topic['title'],
    'mode': 'study',
    'customWords': words,
    'reviewedVocabularyLaunch': launch,
    'sourceLease': sourceLease,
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
