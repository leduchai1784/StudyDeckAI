import '../core/storage/user_scope.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../features/skills/reading/data/reading_sample_words.dart';
import '../models/edu_word.dart';
import '../models/vocabulary_catalog.dart';
import 'cloud_learning_catalog.dart';
import 'eduwords_service.dart';
import 'flashcard_progress_service.dart';

/// Resolve the existing SM2 order without rewriting saved IDs or answers.
/// A fresh catalog keeps approval decisions local to this opening of the queue.
Future<List<EduWord>> smartReviewQueue(
  FlashcardProgressService progress,
  UserLease lease,
) async {
  lease.validate(writing: true);
  if (!CloudLearningCatalog.enabled) {
    final grouped = await EduwordsService().fetchWordsByLevel();
    final due = await progress.getGlobalDueFlashcardsSummary(
        groupedWords: grouped, strict: true);
    lease.validate(writing: true);
    return due.totalDueCount == 0 ? [] : due.dueWords;
  }

  final due = await progress.getGlobalDueFlashcardsSummary(strict: true);
  final ids = due.orderedIds.toSet();
  if (ids.isEmpty) return [];
  final eligible = <int, EduWord>{};
  for (final word in [
    ...await progress.getCustomWords(),
    ...ReadingSampleWords.words
  ]) {
    if (ids.contains(word.id)) eligible[word.id] = word;
  }
  final catalog = CloudLearningCatalog();
  final catalogIds = ids.difference(eligible.keys.toSet());
  // A historical due ID has no namespace. A second catalog match must
  // invalidate the first, even if only one topic is currently playable.
  final seen = <int>{};
  for (final collection in [
    VocabularyCollection.cefr,
    VocabularyCollection.ieltsLegacy,
    VocabularyCollection.ieltsOpen,
  ]) {
    if (catalogIds.isEmpty) break;
    lease.validate(writing: true);
    // The bulk payload is only an index. Never render its text or grant
    // access from its source review_status or release readiness.
    final index = await catalog.load(collection.namespace);
    for (final (offset, raw) in index.indexed) {
      final matches = <int>{};
      for (final row in raw['words'] as List) {
        final id = row['id'] as int;
        if (!catalogIds.contains(id)) continue;
        if (!seen.add(id)) {
          eligible.remove(id);
          matches.remove(id);
          continue;
        }
        matches.add(id);
      }
      if (matches.isEmpty) continue;
      lease.validate(writing: true);
      final page = await catalog.vocabularyPage(collection, offset: offset);
      final summary = page.items.first;
      final topic = await catalog.vocabularyTopic(summary);
      lease.validate(writing: true);
      if (topic['id'] != raw['id']) {
        throw const FormatException('Vocabulary topic changed');
      }
      // Match topic entry: only preview collections require an explicit
      // owner grant. Any pending/rejected sibling blocks the whole topic.
      if ((summary.previewOnly && topic['catalog_owner_approved'] != true) ||
          isVocabularyTopicPreview(topic)) {
        continue;
      }
      for (final row in (topic['words'] as List).cast<Map<String, dynamic>>()) {
        if (matches.contains(row['id'])) {
          final word = EduWord.fromJson(row);
          eligible[word.id] = word;
        }
      }
    }
  }
  lease.validate(writing: true);
  final cards = [
    for (final id in due.orderedIds)
      if (eligible[id] case final word?) word
  ];
  if (cards.isEmpty) {
    throw const FormatException('Due cards unavailable');
  }
  return cards;
}
