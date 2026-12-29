import '../core/storage/user_scope.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../models/edu_word.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';
import 'cloud_learning_catalog.dart';
import 'flashcard_progress_service.dart';

/// Resolve a normal Cloud resume through the current topic/owner review gate.
/// An old checkpoint may locate a topic but never grants access to its words.
Future<List<EduWord>> resolveCatalogStudyDeck(
  String deckId,
  FlashcardProgressService progress,
  UserLease lease,
) async => (await resolveCatalogStudyLaunch(deckId, progress, lease)).words;

/// The same current-source lookup can retain its typed launch proof for a
/// later original-round receipt; legacy list consumers keep their API.
Future<ReviewedVocabularyLaunch> resolveCatalogStudyLaunch(
  String deckId,
  FlashcardProgressService progress,
  UserLease lease,
) async {
  lease.validate(writing: true);
  final key = deckId.toUpperCase();
  final catalog = CloudLearningCatalog();
  final checkpoint = await progress.getDeckProgress(key);
  lease.validate(writing: true);
  final lessonId = checkpoint?.catalogLessonId;
  final collectionName = checkpoint?.catalogCollection;

  if (cefrLevels.contains(key)) {
    // The old no-customWords CEFR route was base-only. Combined CEFR routes
    // write catalog_collection=cefr without a lesson UUID; never fall back
    // to the base if that combined source is currently locked.
    if (collectionName == 'cefr' && lessonId == null) {
      return _combined(catalog, key, lease);
    }
    if (lessonId != null || collectionName != null) {
      if (collectionName != 'cefr' || lessonId == null || lessonId.isEmpty) {
        throw const FormatException('Invalid saved CEFR reference');
      }
      final summary = await _findLesson(
          catalog, VocabularyCollection.cefr, lessonId, lease);
      return _read(catalog, summary, key, lease, baseCefr: true);
    }

    final located = await _findIndexed(catalog, [VocabularyCollection.cefr],
        key, lease, baseCefr: true);
    final base = await _read(catalog, located.summary, key, lease,
        expectedExternalId: located.externalId, baseCefr: true);
    final storedIds = checkpoint?.contentWordIds;
    // All combined and material roadmap openings save current IDs. Missing
    // both reference and IDs is the old base-only contract (or a new deck).
    // Exact base IDs retain their original deck even if an expanded release
    // now exists. Never add expansion cards to this old base session.
    if (storedIds == null) {
      final stable = checkpoint?.lastViewedWordId;
      if (stable != null && !base.words.any((word) => word.id == stable)) {
        throw const FormatException('Saved CEFR card unavailable');
      }
      return base;
    }
    if (_sameMembership(storedIds, base.words.map((word) => word.id).toList())) {
      return base;
    }
    // A reference-less history with different IDs is ambiguous. Only accept
    // the combined source if the complete current membership proves that identity.
    // A pending combined source cannot unlock via this base lookup.
    final combined = await _combined(catalog, key, lease);
    if (!_sameMembership(storedIds, combined.words.map((word) => word.id).toList())) {
      throw const FormatException('Saved CEFR deck changed');
    }
    return combined;
  }

  if (lessonId != null || collectionName != null) {
    final collection = VocabularyCollection.values.where((value) =>
        !value.isCefr && value.name == collectionName).firstOrNull;
    if (lessonId == null || lessonId.isEmpty || collection == null) {
      throw const FormatException('Invalid saved vocabulary reference');
    }
    final summary = await _findLesson(catalog, collection, lessonId, lease);
    return _read(catalog, summary, key, lease);
  }

  // Pre-reference IELTS histories came from the original two collections.
  // Bulk payloads locate an exact external ID only, never playable content.
  final located = await _findIndexed(catalog, [
    VocabularyCollection.ieltsLegacy,
    VocabularyCollection.ieltsOpen,
  ], key, lease);
  return _read(catalog, located.summary, key, lease,
      expectedExternalId: located.externalId);
}

bool _sameMembership(List<int> a, List<int> b) =>
    a.length == b.length &&
    a.toSet().length == a.length &&
    b.toSet().length == b.length &&
    a.toSet().containsAll(b);

bool _sameExternalId(Object? id, String key, {bool baseCefr = false}) =>
    id is String &&
    (id.toUpperCase() == key ||
        (baseCefr && id.toUpperCase() == 'CEFR_$key'));

Future<ReviewedVocabularyLaunch> _combined(
    CloudLearningCatalog catalog, String key, UserLease lease) async {
  final page = await catalog.combinedCefrPage();
  lease.validate(writing: true);
  final matches = page.items.where((item) =>
      item.cefrLevel == key && item.lessonId == 'combined-cefr-$key');
  if (matches.length != 1) {
    throw const FormatException('Current CEFR deck unavailable');
  }
  return _read(catalog, matches.single, key, lease);
}

Future<ReviewedVocabularyLaunch> _read(CloudLearningCatalog catalog,
    VocabularyTopicSummary summary, String key, UserLease lease,
    {String? expectedExternalId, bool baseCefr = false}) async {
  lease.validate(writing: true);
  final topic = await catalog.vocabularyTopic(summary);
  lease.validate(writing: true);
  final externalId = topic['id'];
  if (!_sameExternalId(externalId, key, baseCefr: baseCefr) ||
      (expectedExternalId != null && externalId != expectedExternalId) ||
      (baseCefr && topic.containsKey('level') &&
          !_sameExternalId(topic['level'], key, baseCefr: true)) ||
      ((baseCefr || !summary.collection.isCefr) &&
          (topic['catalog_lesson_id'] != summary.lessonId ||
              topic['catalog_collection'] != summary.collection.name ||
              (summary.previewOnly &&
                  topic['catalog_owner_approved'] != true))) ||
      isVocabularyTopicPreview(topic) ||
      (topic['words'] as List).isEmpty) {
    throw const FormatException('Current vocabulary deck unavailable');
  }
  final words = (topic['words'] as List)
      .cast<Map<String, dynamic>>()
      .map(EduWord.fromJson)
      .toList();
  if (words.map((word) => word.id).toSet().length != words.length ||
      words.any((word) => word.title.trim().isEmpty)) {
    throw const FormatException('Invalid current vocabulary cards');
  }
  lease.validate(writing: true);
  return bindReviewedVocabularyTopic(topic, lease);
}

Future<({VocabularyTopicSummary summary, String externalId})> _findIndexed(
  CloudLearningCatalog catalog,
  List<VocabularyCollection> collections,
  String key,
  UserLease lease, {
  bool baseCefr = false,
}) async {
  ({VocabularyCollection collection, int offset, String externalId})? located;
  for (final collection in collections) {
    lease.validate(writing: true);
    final index = await catalog.load(collection.namespace);
    lease.validate(writing: true);
    for (final (offset, raw) in index.indexed) {
      final externalId = raw['id'];
      if (!_sameExternalId(externalId, key, baseCefr: baseCefr)) continue;
      if (located != null) {
        throw const FormatException('Ambiguous saved vocabulary deck');
      }
      located = (collection: collection, offset: offset,
          externalId: externalId as String);
    }
  }
  if (located == null) {
    throw const FormatException('Saved vocabulary deck unavailable');
  }
  final page = await catalog.vocabularyPage(located.collection,
      offset: located.offset);
  lease.validate(writing: true);
  if (page.items.isEmpty || page.items.first.orderIndex != located.offset) {
    throw const FormatException('Vocabulary deck changed');
  }
  return (summary: page.items.first, externalId: located.externalId);
}

Future<VocabularyTopicSummary> _findLesson(
    CloudLearningCatalog catalog,
    VocabularyCollection collection,
    String lessonId,
    UserLease lease) async {
  VocabularyTopicSummary? found;
  String? release;
  int? total;
  final seen = <String>{};
  var offset = 0;
  while (true) {
    lease.validate(writing: true);
    final page = await catalog.vocabularyPage(collection, offset: offset);
    lease.validate(writing: true);
    if ((release != null && release != page.releaseDescription) ||
        (total != null && total != page.totalTopics)) {
      throw const FormatException('Vocabulary release changed');
    }
    release = page.releaseDescription;
    total = page.totalTopics;
    for (final item in page.items) {
      if (item.orderIndex != seen.length ||
          item.releaseDescription != release ||
          !seen.add(item.lessonId)) {
        throw const FormatException('Invalid current vocabulary index');
      }
      if (item.lessonId == lessonId) found = item;
    }
    final next = page.nextOffset;
    if (next == null) {
      if (found == null || seen.length != total) {
        throw const FormatException('Saved vocabulary lesson unavailable');
      }
      return found;
    }
    if (next <= offset || next != seen.length) {
      throw const FormatException('Invalid vocabulary catalog cursor');
    }
    offset = next;
  }
}
