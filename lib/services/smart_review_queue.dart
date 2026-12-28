import '../core/storage/user_scope.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../features/skills/reading/data/retired_reading_sample_ids.dart';
import '../models/edu_word.dart';
import '../models/vocabulary_catalog.dart';
import 'cloud_learning_catalog.dart';
import 'eduwords_service.dart';
import 'flashcard_progress_service.dart';

typedef _DueTopicIndex = ({
  VocabularyCollection collection,
  int offset,
  String externalId,
  Set<int> sourceIds,
});

Future<List<Map<String, dynamic>>> _dueIndex(
    CloudLearningCatalog catalog, VocabularyCollection collection,
    UserLease lease) async {
  // Preview releases use separate explicit index APIs, including the legitimate
  // empty release case. Page metadata never unlocks preview lesson content.
  if (collection == VocabularyCollection.expandedTopic ||
      collection == VocabularyCollection.expandedCefr) {
    final page = await catalog.vocabularyPage(collection);
    lease.validate(writing: true);
    if (page.totalTopics == 0) return const [];
    return collection == VocabularyCollection.expandedTopic
        ? catalog.expandedTopicPreview()
        : catalog.expandedCefrPreview();
  }
  return catalog.load(collection.namespace);
}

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
  final candidates = <int, _DueTopicIndex>{};
  // Saved IDs do not carry a source namespace. Any second match invalidates
  // both, even if one source is archived, private, or not playable.
  final seen = <int>{};
  bool unique(int id) {
    if (!ids.contains(id)) return false;
    if (seen.add(id)) return true;
    eligible.remove(id);
    candidates.remove(id);
    return false;
  }

  final personal = await progress.getCustomWords();
  lease.validate(writing: true);
  for (final word in personal) {
    if (unique(word.id)) eligible[word.id] = word;
  }
  for (final id in retiredReadingSampleWordIds) {
    // Retired IDs are collision evidence only, never current study content.
    // Keep historic due IDs untouched without retaining archived word text.
    unique(id);
  }

  final catalog = CloudLearningCatalog();
  // Scan every namespace before resolving any topic detail. An unapproved
  // sibling in a later collection can still make an old due ID ambiguous.
  for (final collection in VocabularyCollection.values) {
    lease.validate(writing: true);
    // The bulk payload is only an ID index. Never render its text or grant
    // access from a raw review status or release readiness.
    final index = await _dueIndex(catalog, collection, lease);
    lease.validate(writing: true);
    for (final (offset, raw) in index.indexed) {
      final sourceIds = <int>{};
      final matches = <int>{};
      for (final row in raw['words'] as List) {
        final id = row['id'] as int;
        sourceIds.add(id);
        if (unique(id)) {
          matches.add(id);
        } else {
          matches.remove(id);
        }
      }
      if (matches.isEmpty) continue;
      final source = (
        collection: collection,
        offset: offset,
        externalId: raw['id'] as String,
        sourceIds: sourceIds,
      );
      for (final id in matches) {
        candidates[id] = source;
      }
    }
  }

  final grouped = <_DueTopicIndex, Set<int>>{};
  for (final entry in candidates.entries) {
    grouped.putIfAbsent(entry.value, () => <int>{}).add(entry.key);
  }
  for (final entry in grouped.entries) {
    lease.validate(writing: true);
    final source = entry.key;
    final page = await catalog.vocabularyPage(source.collection,
        offset: source.offset);
    lease.validate(writing: true);
    if (page.items.isEmpty) {
      throw const FormatException('Due topic is unavailable');
    }
    final summary = page.items.first;
    final topic = await catalog.vocabularyTopic(summary);
    lease.validate(writing: true);
    if (summary.orderIndex != source.offset ||
        summary.collection != source.collection ||
        topic['id'] != source.externalId ||
        topic['catalog_collection'] != summary.collection.name ||
        topic['catalog_lesson_id'] != summary.lessonId ||
        topic['catalog_course_id'] != summary.courseId) {
      throw const FormatException('Due topic changed');
    }
    final words = (topic['words'] as List).cast<Map<String, dynamic>>();
    final detailIds = <int>{};
    for (final row in words) {
      if (row['id'] is! int || !detailIds.add(row['id'] as int)) {
        throw const FormatException('Due topic has invalid or duplicate IDs');
      }
    }
    if (detailIds.length != source.sourceIds.length ||
        !detailIds.containsAll(source.sourceIds)) {
      throw const FormatException('Due topic membership changed');
    }
    // Match topic entry: preview collections require explicit current owner
    // approval. A pending or rejected sibling blocks the whole topic.
    if ((summary.previewOnly && topic['catalog_owner_approved'] != true) ||
        isVocabularyTopicPreview(topic)) {
      continue;
    }
    for (final row in words) {
      if (entry.value.contains(row['id'])) {
        final word = EduWord.fromJson(row);
        eligible[word.id] = word;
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
