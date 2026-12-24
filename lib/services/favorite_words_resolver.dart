import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/storage/user_scope.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../features/skills/reading/data/reading_sample_words.dart';
import '../models/edu_word.dart';
import '../models/vocabulary_catalog.dart';
import 'cloud_learning_catalog.dart';
import 'flashcard_progress_service.dart';

/// A favorite ID has no persisted source namespace. Only a uniquely located
/// current card can be rendered or opened; its source identity stays in memory.
class FavoriteWordMatch {
  const FavoriteWordMatch(this.word, this.source);
  final EduWord word;
  final String source;

  bool matchesSelection(FavoriteWordMatch selected) =>
      word.id == selected.word.id &&
      source == selected.source &&
      word.title == selected.word.title &&
      word.displayMeaning == selected.word.displayMeaning;
}

typedef _TopicIndex = ({
  VocabularyCollection collection,
  int offset,
  String externalId,
});

class FavoriteWordsResolver {
  FavoriteWordsResolver(
    this.progress,
    this.lease, {
    this.catalogFactory,
    this.loadLocalCatalog,
  });

  final FlashcardProgressService progress;
  final UserLease lease;
  final CloudLearningCatalog Function()? catalogFactory;
  final Future<List<Map<String, dynamic>>> Function()? loadLocalCatalog;

  /// No schedule, checkpoint, favorite or catalog writes. Cloud bulk payloads
  /// are an ID index only; approved/current topics supply rendered word text.
  Future<List<FavoriteWordMatch>> resolve(Set<int> wanted) async {
    lease.validate();
    if (wanted.isEmpty) return const [];
    final seen = <int>{};
    final matches = <int, FavoriteWordMatch>{};
    final topics = <int, _TopicIndex>{};

    bool unique(int id) {
      if (!wanted.contains(id)) return false;
      if (seen.add(id)) return true;
      // A second occurrence rules out both regardless of source approval.
      matches.remove(id);
      topics.remove(id);
      return false;
    }

    for (final word in await progress.getCustomWords()) {
      if (unique(word.id)) {
        matches[word.id] =
            FavoriteWordMatch(word, 'private:${word.customDeckId ?? ''}');
      }
    }
    lease.validate();
    for (final word in ReadingSampleWords.words) {
      unique(word.id); // Historical sample stars are collision evidence only.
    }

    if (loadLocalCatalog != null || !CloudLearningCatalog.enabled) {
      final local = await (loadLocalCatalog?.call() ?? _bundledCatalog());
      lease.validate();
      for (final (offset, topic) in local.indexed) {
        final playable = _playable(topic);
        for (final row in (topic['words'] as List).cast<Map<String, dynamic>>()) {
          final word = EduWord.fromJson(row);
          if (unique(word.id) && playable) {
            matches[word.id] =
                FavoriteWordMatch(word, 'bundled:${topic['id'] ?? offset}');
          }
        }
      }
    } else {
      // A fresh catalog rechecks current release and review rows. Open and
      // expansion sources participate only in ambiguity detection, as before
      // this screen may not activate study from their raw index.
      final catalog = catalogFactory?.call() ?? CloudLearningCatalog();
      final collections = [
        VocabularyCollection.cefr,
        VocabularyCollection.ieltsLegacy,
        VocabularyCollection.ieltsOpen,
        VocabularyCollection.expandedTopic,
        VocabularyCollection.expandedCefr,
      ];
      final indexes = await Future.wait([
        catalog.load('cefr'),
        catalog.load('ielts_legacy'),
        catalog.load('ielts_open'),
        catalog.expandedTopicPreview(),
        catalog.expandedCefrPreview(),
      ]);
      lease.validate();
      for (final (index, collection) in collections.indexed) {
        for (final (offset, topic) in indexes[index].indexed) {
          final externalId = topic['id'] as String;
          for (final row in (topic['words'] as List).cast<Map<String, dynamic>>()) {
            final id = row['id'] as int;
            if (!unique(id)) continue;
            if (collection == VocabularyCollection.cefr ||
                collection == VocabularyCollection.ieltsLegacy) {
              topics[id] = (
                collection: collection,
                offset: offset,
                externalId: externalId,
              );
            }
          }
        }
      }
      final grouped = <_TopicIndex, Set<int>>{};
      for (final entry in topics.entries) {
        grouped.putIfAbsent(entry.value, () => <int>{}).add(entry.key);
      }
      for (final entry in grouped.entries) {
        lease.validate();
        final index = entry.key;
        final page =
            await catalog.vocabularyPage(index.collection, offset: index.offset);
        if (page.items.isEmpty) {
          throw const FormatException('Favorite topic is unavailable');
        }
        final summary = page.items.first;
        final topic = await catalog.vocabularyTopic(summary);
        lease.validate();
        if (summary.orderIndex != index.offset ||
            summary.collection != index.collection ||
            topic['id'] != index.externalId ||
            topic['catalog_collection'] != summary.collection.name ||
            topic['catalog_lesson_id'] != summary.lessonId ||
            topic['catalog_course_id'] != summary.courseId) {
          throw const FormatException('Favorite topic changed');
        }
        if (!_playable(topic) ||
            (summary.previewOnly && topic['catalog_owner_approved'] != true)) {
          continue;
        }
        final detailIds = <int>{};
        for (final row in (topic['words'] as List).cast<Map<String, dynamic>>()) {
          final id = row['id'];
          if (id is! int || !detailIds.add(id)) {
            throw const FormatException('Favorite topic has duplicate IDs');
          }
          if (!entry.value.contains(id)) continue;
          final word = EduWord.fromJson(row);
          matches[word.id] = FavoriteWordMatch(
            word,
            '${summary.collection.name}:${summary.lessonId}:${index.externalId}',
          );
        }
      }
    }
    lease.validate();
    return [
      for (final id in wanted)
        if (matches[id] case final match?) match,
    ];
  }

  bool _playable(Map<String, dynamic> topic) =>
      !isVocabularyTopicPreview(topic) &&
      (topic['words'] as List).every((row) =>
          row['review_status'] == null ||
          const {'approved', 'ready'}.contains(row['review_status']));

  Future<List<Map<String, dynamic>>> _bundledCatalog() async {
    final base =
        jsonDecode(await rootBundle.loadString('assets/data/eduwords.json'));
    final topics =
        jsonDecode(await rootBundle.loadString('assets/data/ielts_topics.json'))
            as List;
    return [
      {'words': base is Map ? base['data'] : base},
      ...topics.cast<Map<String, dynamic>>(),
    ];
  }
}
