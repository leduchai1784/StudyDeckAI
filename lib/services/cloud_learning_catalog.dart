import '../core/storage/user_scope.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';


/// Only current, fully reviewed, playable source card identities.
class CurrentVocabularyDeck {
  CurrentVocabularyDeck({
    required this.deckId,
    required Set<int> wordIds,
    this.collection,
    this.lessonId,
  }) : wordIds = Set.unmodifiable(wordIds);

  final String deckId;
  final Set<int> wordIds;
  // Combined CEFR is keyed by its canonical level; IELTS keeps exact source.
  final VocabularyCollection? collection;
  final String? lessonId;
}

class _CoverageTopic {
  const _CoverageTopic(this.collection, this.lessonId, this.payload, this.bindings);
  final VocabularyCollection collection;
  final String lessonId;
  final Map<String, dynamic> payload;
  final Map<int, String> bindings;
}

/// Public owner-authorized demo content. Never reads or writes learner records.
/// Existing asset IDs and deck order are carried intact inside lesson payloads.
class CloudLearningCatalog {
  CloudLearningCatalog(
      {SupabaseClient? client,
      this.pageSize = 10,
      this.maxCachedTopics = 2,
      this.maxCachedWords = 1000})
      : _client = client;

  static final instance = CloudLearningCatalog();
  static const enabled =
      kReleaseMode || bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true);
  static const prefix = 'studydeck.catalog.v1.';
  final SupabaseClient? _client;
  final int pageSize;
  final int maxCachedTopics;
  final int maxCachedWords;
  final _cache = <String, List<Map<String, dynamic>>>{};
  final _topicCache = <String, Map<String, dynamic>>{};
  final _topicRequests = <String, Future<Map<String, dynamic>>>{};
  int _generation = 0;

  int get cachedTopicCount => _topicCache.length;
  int get cachedWordCount => _topicCache.values
      .fold(0, (count, topic) => count + (topic['words'] as List).length);

  SupabaseClient get client => _client ?? SupabaseService.instance.client;

  void clearCache() {
    _generation++;
    _cache.clear();
    _topicCache.clear();
    _topicRequests.clear();
  }

  Future<Map<String, dynamic>> _vocabularyRelease(
      VocabularyCollection collection,
      {String? courseId}) async {
    var request = client
        .from('courses')
        .select('id,description')
        .eq('topic', '$prefix${collection.namespace}');
    if (courseId != null) request = request.eq('id', courseId);
    final rows = await request.limit(2);
    if (rows.length != 1 ||
        rows.single['id'] is! String ||
        rows.single['description'] is! String) {
      throw const FormatException('Vocabulary release is unavailable.');
    }
    final description = rows.single['description'] as String;
    final Object? release = jsonDecode(description);
    if (release is! Map<String, dynamic> ||
        release['format'] != 'studydeck.catalog.release.v1' ||
        release['state'] !=
            (collection.pendingRelease ? 'pending_review' : 'ready') ||
        release['lesson_count'] is! int ||
        (release['lesson_count'] as int) < 0 ||
        (release['lesson_count'] as int) > 1000 ||
        (courseId != null && rows.single['id'] != courseId)) {
      throw const FormatException('Invalid vocabulary release.');
    }
    return {
      'id': rows.single['id'],
      'description': description,
      'count': release['lesson_count']
    };
  }

  /// Actual PostgREST metadata paging on existing public tables. No words/content
  /// are selected. This is not the proposed server ContentRef/cursor resolver.
  Future<VocabularyCatalogPage> vocabularyPage(VocabularyCollection collection,
      {int offset = 0}) async {
    if (pageSize < 1 || pageSize > 50 || offset < 0) {
      throw ArgumentError('Invalid vocabulary page');
    }
    final generation = _generation;
    final release = await _vocabularyRelease(collection);
    final count = release['count'] as int;
    if (offset > count) throw const FormatException('Page exceeds release');
    final courseId = release['id'] as String;
    final description = release['description'] as String;
    final rows = offset == count
        ? <Map<String, dynamic>>[]
        : await client
            .from('lessons')
            .select('id,title,order_index')
            .eq('course_id', courseId)
            .order('order_index', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
    final expected = (count - offset).clamp(0, pageSize);
    if (rows.length != expected) {
      throw const FormatException('Truncated catalog page');
    }
    final seen = <String>{};
    final items = <VocabularyTopicSummary>[];
    for (final row in rows) {
      if (row['id'] is! String ||
          (row['id'] as String).isEmpty ||
          !seen.add(row['id'] as String) ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          row['order_index'] != offset + items.length) {
        throw const FormatException('Invalid or duplicate catalog summary');
      }
      items.add(VocabularyTopicSummary(
          collection: collection,
          courseId: courseId,
          lessonId: row['id'] as String,
          title: row['title'] as String,
          orderIndex: row['order_index'] as int,
          releaseDescription: description));
    }
    if (generation != _generation) {
      throw StateError('Catalog request invalidated');
    }
    return VocabularyCatalogPage(
        items: items,
        totalTopics: count,
        nextOffset:
            offset + items.length < count ? offset + items.length : null,
        releaseDescription: description);
  }

  Future<Map<String, dynamic>> vocabularyTopic(
      VocabularyTopicSummary summary) async {
    final lease = UserScope.instance.capture();
    final ownerGeneration = lease.generation;
    final key =
        summary.sources.isEmpty
            ? '$ownerGeneration:${summary.collection.name}:${summary.lessonId}:${summary.releaseDescription}'
            : jsonEncode([
                'combined', ownerGeneration, summary.cefrLevel, summary.releaseDescription,
                for (final source in summary.sources)
                  [source.collection.name, source.courseId, source.lessonId,
                    source.title, source.orderIndex, source.releaseDescription],
              ]);
    final pending = _topicRequests[key];
    if (pending != null) {
      final topic = await pending;
      lease.validate();
      return topic;
    }
    final generation = _generation;
    final task = summary.sources.isEmpty
        ? _fetchVocabularyTopic(summary, key, generation)
        : _mergeCefrTopics(summary, generation, lease);
    _topicRequests[key] = task;
    try {
      final topic = await task;
      lease.validate();
      return topic;
    } finally {
      if (identical(_topicRequests[key], task)) _topicRequests.remove(key);
    }
  }

  Future<Map<String, dynamic>> _mergeCefrTopics(
      VocabularyTopicSummary summary, int generation, UserLease lease) async {
    final level = summary.cefrLevel;
    if (!cefrLevels.contains(level) ||
        summary.sources.length > 2 ||
        summary.sources.any((s) =>
            !s.collection.isCefr ||
            s.sources.isNotEmpty ||
            !_levelInTitle(s.title).contains(level))) {
      throw const FormatException('Invalid combined CEFR reference');
    }
    final topics = <Map<String, dynamic>>[];
    for (final source in summary.sources) {
      lease.validate();
      topics.add(await vocabularyTopic(source));
    }
    for (final source in summary.sources) {
      lease.validate();
      final release = await _vocabularyRelease(source.collection,
          courseId: source.courseId);
      if (release['description'] != source.releaseDescription) {
        throw const FormatException('CEFR release changed while merging');
      }
    }
    if (generation != _generation) {
      throw StateError('Catalog request invalidated');
    }
    return _freezeVocabulary(mergeCompleteCefrTopics(level!, topics))
        as Map<String, dynamic>;
  }

  static Set<String> _levelInTitle(String title) =>
      RegExp(r'\b(A1|A2|B1|B2|C1|C2)\b')
          .allMatches(title)
          .map((match) => match.group(1)!)
          .toSet();

  /// Combines source references only; no word payloads are downloaded here.
  Future<VocabularyCatalogPage> combinedCefrPage({int offset = 0}) async {
    if (offset < 0 || offset > cefrLevels.length) {
      throw ArgumentError('Invalid CEFR offset');
    }
    final generation = _generation;
    final grouped = <String, List<VocabularyTopicSummary>>{};
    final releases = <String, String>{};
    for (final collection in [
      VocabularyCollection.cefr,
      VocabularyCollection.expandedCefr
    ]) {
      var sourceOffset = 0;
      final seen = <String>{};
      while (true) {
        final page = await vocabularyPage(collection, offset: sourceOffset);
        final previous = releases[collection.namespace];
        if (previous != null && previous != page.releaseDescription) {
          throw const FormatException('CEFR release changed during paging');
        }
        releases[collection.namespace] = page.releaseDescription;
        for (final item in page.items) {
          final levels = _levelInTitle(item.title);
          if (levels.length != 1 || !seen.add(item.lessonId)) {
            throw const FormatException('Invalid CEFR level summary');
          }
          final group = grouped.putIfAbsent(levels.single, () => []);
          if (group.any((source) => source.collection == collection)) {
            throw const FormatException('Duplicate CEFR source level');
          }
          group.add(item);
        }
        if (page.nextOffset == null) break;
        if (page.nextOffset! <= sourceOffset) {
          throw const FormatException('Invalid CEFR source cursor');
        }
        sourceOffset = page.nextOffset!;
      }
    }
    if (generation != _generation) {
      throw StateError('Catalog request invalidated');
    }
    final levels = cefrLevels.where(grouped.containsKey).toList();
    if (offset > levels.length) {
      throw const FormatException('CEFR page changed');
    }
    final release = jsonEncode(releases);
    final end = (offset + pageSize).clamp(0, levels.length);
    return VocabularyCatalogPage(
        items: [
          for (var i = offset; i < end; i++)
            VocabularyTopicSummary(
                collection: VocabularyCollection.cefr,
                courseId: 'combined-cefr',
                lessonId: 'combined-cefr-${levels[i]}',
                title: 'CEFR ${levels[i]}',
                orderIndex: i,
                releaseDescription: release,
                cefrLevel: levels[i],
                sources: List.unmodifiable(grouped[levels[i]]!))
        ],
        totalTopics: levels.length,
        nextOffset: end < levels.length ? end : null,
        releaseDescription: release);
  }

  Future<Map<String, dynamic>> _fetchVocabularyTopic(
      VocabularyTopicSummary summary, String key, int generation) async {
    final release = await _vocabularyRelease(summary.collection,
        courseId: summary.courseId);
    if (release['description'] != summary.releaseDescription ||
        summary.orderIndex < 0 ||
        summary.orderIndex >= (release['count'] as int)) {
      throw const FormatException('Release changed; reload the catalog');
    }
    if (generation != _generation) {
      throw StateError('Catalog request invalidated');
    }
    final cached = _topicCache.remove(key);
    // Owner approvals can change independently of the release description.
    // Recheck approved topics when reopened instead of caching authorization.
    if (cached != null && cached['catalog_owner_approved'] != true) {
      _topicCache[key] = cached;
      return cached;
    }
    final rows = await client
        .from('lessons')
        .select('id,course_id,order_index,content')
        .eq('id', summary.lessonId)
        .eq('course_id', summary.courseId)
        .limit(2);
    if (rows.length != 1 ||
        rows.single['id'] != summary.lessonId ||
        rows.single['course_id'] != summary.courseId ||
        rows.single['order_index'] != summary.orderIndex ||
        rows.single['content'] is! String) {
      throw const FormatException('Topic identity mismatch');
    }
    final Object? envelope = jsonDecode(rows.single['content'] as String);
    final Object? payload = envelope is Map ? envelope['payload'] : null;
    if (envelope is! Map ||
        envelope['format'] != 'studydeck.catalog.lesson.v1' ||
        envelope['kind'] != 'vocabulary_topic' ||
        payload is! Map<String, dynamic> ||
        payload['id'] is! String ||
        (payload['id'] as String).isEmpty ||
        envelope['external_id'] != payload['id'] ||
        payload['title'] != summary.title ||
        payload['words'] is! List) {
      throw const FormatException('Topic payload identity mismatch');
    }
    final ids = <int>{};
    for (final word in payload['words'] as List) {
      if (word is! Map<String, dynamic> ||
          word['id'] is! int ||
          !ids.add(word['id'] as int) ||
          (!summary.collection.isCefr && word['title'] is! String)) {
        throw const FormatException('Invalid or duplicate topic word');
      }
    }
    final visiblePayload =
        summary.collection.isCefr ? completeCefrTopic(payload) : payload;
    final reviewedWords = await _reviewedTopicWords(
        summary.lessonId, envelope['vocabulary_bindings'], visiblePayload);
    final words = reviewedWords ?? visiblePayload['words'] as List;
    final ownerApproved = reviewedWords != null &&
        words.isNotEmpty &&
        words.every((word) => word['review_status'] == 'approved');
    final pendingWord = words.any((word) => const [
          'pending',
          'pending_review',
          'rejected'
        ].contains(word['review_status']));
    final topic = _freezeVocabulary({
      ...visiblePayload,
      'words': words,
      'catalog_owner_approved': ownerApproved,
      'catalog_collection': summary.collection.name,
      'catalog_preview': (summary.previewOnly && !ownerApproved) || pendingWord,
      'catalog_lesson_id': summary.lessonId,
      'catalog_course_id': summary.courseId,
      // This is the exact release already checked before/after the detail
      // read, not a review approval or permission manufactured by the client.
      'catalog_release_fingerprint':
          sha256.convert(utf8.encode(summary.releaseDescription)).toString(),
    }) as Map<String, dynamic>;
    final latest = await _vocabularyRelease(summary.collection,
        courseId: summary.courseId);
    if (latest['description'] != summary.releaseDescription) {
      throw const FormatException('Release changed while loading topic');
    }
    if (generation != _generation) {
      throw StateError('Catalog request invalidated');
    }
    final wordCount = (topic['words'] as List).length;
    if (maxCachedTopics > 0 && wordCount <= maxCachedWords) {
      _topicCache[key] = topic;
      while (_topicCache.length > maxCachedTopics ||
          cachedWordCount > maxCachedWords) {
        _topicCache.remove(_topicCache.keys.first);
      }
    }
    return topic;
  }

  /// Read review decisions from server-owned rows; source JSON is provenance,
  /// not the current owner approval. Missing bindings never unlock a preview.
  Future<List<Map<String, dynamic>>?> _reviewedTopicWords(String lessonId,
      Object? rawBindings, Map<String, dynamic> payload) async {
    if (rawBindings is! List) return null;
    final bindings = <int, String>{};
    final vocabularyIds = <String>{};
    for (final binding in rawBindings) {
      if (binding is! Map ||
          binding['original_id'] is! int ||
          binding['vocabulary_id'] is! String ||
          (binding['vocabulary_id'] as String).isEmpty ||
          bindings.containsKey(binding['original_id']) ||
          !vocabularyIds.add(binding['vocabulary_id'] as String)) {
        throw const FormatException('Invalid vocabulary review binding');
      }
      bindings[binding['original_id'] as int] =
          binding['vocabulary_id'] as String;
    }
    final words = (payload['words'] as List).cast<Map<String, dynamic>>();
    final requested = <String>[];
    for (final word in words) {
      final id = bindings[word['id']];
      if (id == null) {
        throw const FormatException('Missing vocabulary review binding');
      }
      requested.add(id);
    }
    final reviews = <String, String>{};
    for (var offset = 0; offset < requested.length; offset += 100) {
      final batch =
          requested.sublist(offset, (offset + 100).clamp(0, requested.length));
      final rows = await client
          .from('vocabulary')
          .select('id,review_status')
          .eq('lesson_id', lessonId)
          .inFilter('id', batch)
          .limit(batch.length);
      for (final row in rows) {
        if (row['id'] is! String ||
            !batch.contains(row['id']) ||
            reviews.containsKey(row['id']) ||
            !const ['approved', 'pending', 'rejected']
                .contains(row['review_status'])) {
          throw const FormatException('Invalid vocabulary review response');
        }
        reviews[row['id'] as String] = row['review_status'] as String;
      }
    }
    return [
      for (final word in words)
        {
          ...word,
          if (word.containsKey('review_status'))
            'source_review_status': word['review_status'],
          'review_status': word['review_status'] == 'rejected'
              ? 'rejected'
              : reviews[bindings[word['id']]] ?? 'pending',
        }
    ];
  }

  static Object? _freezeVocabulary(Object? value) {
    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.unmodifiable(
          value.map((key, item) => MapEntry(key, _freezeVocabulary(item))));
    }
    if (value is List) {
      return List<dynamic>.unmodifiable(value.map(_freezeVocabulary));
    }
    return value;
  }


  /// Bounded, read-only progress inventory. One batch per source page/review
  /// block; never read user rows, preload detail screens, or trust cached
  /// approval flags. An incomplete snapshot cannot become a denominator.
  Future<List<CurrentVocabularyDeck>> currentVocabularyDecks({
    required bool cefr,
  }) async {
    final lease = UserScope.instance.capture();
    final generation = _generation;
    void current() {
      lease.validate();
      if (generation != _generation) {
        throw StateError('Catalog request invalidated');
      }
    }

    final collections = cefr
        ? const [VocabularyCollection.cefr, VocabularyCollection.expandedCefr]
        : const [
            VocabularyCollection.ieltsLegacy,
            VocabularyCollection.ieltsOpen,
            VocabularyCollection.expandedTopic,
          ];
    const maxTopics = 100;
    const maxBindings = 2000;
    const lessonPageSize = 25;
    const reviewBatchSize = 100;
    final releases = <VocabularyCollection, Map<String, dynamic>>{};
    final topics = <_CoverageTopic>[];
    final requested = <String, String>{}; // vocabulary ID -> exact lesson ID
    final seenLessons = <String>{};
    var rawBindings = 0;
    var rawWordCount = 0;

    for (final collection in collections) {
      current();
      final release = await _vocabularyRelease(collection);
      current();
      releases[collection] = release;
      final count = release['count'] as int;
      if (topics.length + count > maxTopics) {
        throw const FormatException('Vocabulary coverage inventory exceeds bound');
      }
      final seenExternal = <String>{};
      for (var offset = 0; offset < count; offset += lessonPageSize) {
        final rows = await client
            .from('lessons')
            .select('id,course_id,title,order_index,content')
            .eq('course_id', release['id'])
            .order('order_index', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + lessonPageSize - 1);
        current();
        if (rows.length != (count - offset).clamp(0, lessonPageSize)) {
          throw const FormatException('Truncated vocabulary coverage page');
        }
        for (var i = 0; i < rows.length; i++) {
          final row = rows[i];
          final lesson = row['id'];
          final title = row['title'];
          if (lesson is! String ||
              lesson.isEmpty ||
              !seenLessons.add(lesson) ||
              title is! String ||
              title.trim().isEmpty ||
              row['course_id'] != release['id'] ||
              row['order_index'] != offset + i ||
              row['content'] is! String) {
            throw const FormatException('Invalid vocabulary coverage lesson');
          }
          final Object? envelope = jsonDecode(row['content'] as String);
          final Object? raw = envelope is Map ? envelope['payload'] : null;
          if (envelope is! Map ||
              envelope['format'] != 'studydeck.catalog.lesson.v1' ||
              envelope['kind'] != 'vocabulary_topic' ||
              raw is! Map<String, dynamic> ||
              raw['id'] is! String ||
              (raw['id'] as String).trim().isEmpty ||
              !seenExternal.add(raw['id'] as String) ||
              envelope['external_id'] != raw['id'] ||
              raw['title'] != title ||
              raw['words'] is! List ||
              envelope['vocabulary_bindings'] is! List) {
            throw const FormatException('Invalid vocabulary coverage payload');
          }
          final allIds = <int>{};
          for (final word in raw['words'] as List) {
            if (++rawWordCount > maxBindings ||
                word is! Map<String, dynamic> ||
                word['id'] is! int ||
                !allIds.add(word['id'] as int) ||
                (!collection.isCefr && word['title'] is! String)) {
              throw const FormatException('Invalid vocabulary coverage word');
            }
          }
          final bindings = <int, String>{};
          final boundIds = <String>{};
          for (final binding in envelope['vocabulary_bindings'] as List) {
            if (++rawBindings > maxBindings ||
                binding is! Map ||
                binding['original_id'] is! int ||
                !allIds.contains(binding['original_id']) ||
                binding['vocabulary_id'] is! String ||
                (binding['vocabulary_id'] as String).isEmpty ||
                bindings.containsKey(binding['original_id']) ||
                !boundIds.add(binding['vocabulary_id'] as String)) {
              throw const FormatException('Invalid vocabulary coverage binding');
            }
            bindings[binding['original_id'] as int] =
                binding['vocabulary_id'] as String;
          }
          final visible = collection.isCefr ? completeCefrTopic(raw) : raw;
          for (final word in visible['words'] as List) {
            final id = bindings[word['id']];
            if (id == null || requested.containsKey(id)) {
              throw const FormatException('Missing or duplicate vocabulary coverage binding');
            }
            requested[id] = lesson;
          }
          topics.add(_CoverageTopic(collection, lesson, visible, bindings));
        }
      }
    }
    final ids = requested.keys.toList(growable: false);
    final reviews = <String, String>{};
    for (var offset = 0; offset < ids.length; offset += reviewBatchSize) {
      final batch = ids.sublist(
          offset, (offset + reviewBatchSize).clamp(0, ids.length));
      final rows = await client
          .from('vocabulary')
          .select('id,lesson_id,review_status')
          .inFilter('id', batch)
          .limit(batch.length);
      current();
      for (final row in rows) {
        final id = row['id'];
        final status = row['review_status'];
        if (id is! String ||
            !batch.contains(id) ||
            row['lesson_id'] != requested[id] ||
            reviews.containsKey(id) ||
            !const ['approved', 'pending', 'rejected'].contains(status)) {
          throw const FormatException('Invalid vocabulary coverage review');
        }
        reviews[id] = status as String;
      }
      if (rows.length != batch.length) {
        throw const FormatException('Incomplete vocabulary coverage review');
      }
    }
    for (final collection in collections) {
      final old = releases[collection]!;
      final latest = await _vocabularyRelease(collection, courseId: old['id']);
      current();
      if (latest['description'] != old['description']) {
        throw const FormatException('Vocabulary coverage release changed');
      }
    }

    final result = <CurrentVocabularyDeck>[];
    final seenDecks = <String>{};
    final grouped = <String, List<Map<String, dynamic>>>{};
    final groupedCollections = <String, Set<VocabularyCollection>>{};
    void add(String key, Set<int> words, {
      VocabularyCollection? collection,
      String? lesson,
    }) {
      if (words.isEmpty) return;
      if (!seenDecks.add(key)) {
        throw const FormatException('Ambiguous current vocabulary deck');
      }
      result.add(CurrentVocabularyDeck(
          deckId: key, wordIds: words, collection: collection, lessonId: lesson));
    }

    for (final topic in topics) {
      final words = (topic.payload['words'] as List).cast<Map<String, dynamic>>();
      final approved = words.every((word) =>
          word['review_status'] != 'rejected' &&
          reviews[topic.bindings[word['id']]] == 'approved');
      final visible = {
        ...topic.payload,
        'catalog_preview': !approved ||
            (topic.collection.previewOnly && words.isEmpty),
        'catalog_lesson_id': topic.lessonId,
      };
      if (cefr) {
        final levels = _levelInTitle(visible['title'] as String);
        if (levels.length != 1) {
          throw const FormatException('Invalid CEFR coverage level');
        }
        if (!groupedCollections.putIfAbsent(levels.single, () => {}).add(topic.collection)) {
          throw const FormatException('Duplicate CEFR coverage source');
        }
        grouped.putIfAbsent(levels.single, () => []).add(visible);
      } else if (visible['catalog_preview'] != true) {
        add((visible['id'] as String).toUpperCase(),
            words.map((word) => word['id'] as int).toSet(),
            collection: topic.collection, lesson: topic.lessonId);
      }
    }
    if (cefr) {
      for (final entry in grouped.entries) {
        final combined = mergeCompleteCefrTopics(entry.key, entry.value);
        if (combined['catalog_preview'] != true) {
          add(entry.key, (combined['words'] as List)
              .map((word) => word['id'] as int).toSet());
        }
      }
    }
    current();
    return List.unmodifiable(result);
  }

  /// Owner-authorized read-only preview; never promotes a release to ready.
  Future<List<Map<String, dynamic>>> expandedTopicPreview() =>
      _load('expanded_topic', preview: true);

  Future<List<Map<String, dynamic>>> expandedCefrPreview() =>
      _load('expanded_cefr', preview: true);

  Future<List<Map<String, dynamic>>> load(String namespace) => _load(namespace);

  Future<List<Map<String, dynamic>>> _load(String namespace,
      {bool preview = false}) async {
    if (!const {'cefr', 'ielts_legacy', 'ielts_open', 'grammar'}
            .contains(namespace) &&
        !(preview &&
            const {'expanded_topic', 'expanded_cefr'}.contains(namespace))) {
      throw ArgumentError.value(namespace, 'namespace', 'Unsupported catalog');
    }
    if (_cache.containsKey(namespace)) return _cache[namespace]!;
    if (pageSize <= 0) throw ArgumentError.value(pageSize, 'pageSize');
    final courses = await client
        .from('courses')
        .select('id,description')
        .eq('topic', '$prefix$namespace')
        .limit(2);
    if (courses.length != 1) {
      throw const FormatException('Catalog release is unavailable.');
    }
    final release = jsonDecode(courses.single['description'] as String)
        as Map<String, dynamic>;
    if (release['format'] != 'studydeck.catalog.release.v1' ||
        release['state'] != (preview ? 'pending_review' : 'ready')) {
      throw const FormatException('Catalog release is not ready.');
    }
    final expectedCount = release['lesson_count'] as int;
    if (expectedCount < 1 || expectedCount > 1000) {
      throw const FormatException('Invalid catalog inventory.');
    }
    final payloads = <Map<String, dynamic>>[];
    final seen = <Object>{};
    for (var offset = 0; offset < expectedCount; offset += pageSize) {
      // Only the published vocabulary namespaces contain public word payloads.
      // Grammar must use the server projection that removes scoring material.
      final Object? response = namespace == 'grammar'
          ? await client.rpc('get_catalog_lessons', params: {
              'p_course_id': courses.single['id'],
              'p_offset': offset,
              'p_limit': pageSize,
            })
          : await client
              .from('lessons')
              .select('id,order_index,content')
              .eq('course_id', courses.single['id'])
              .order('order_index', ascending: true)
              .order('id', ascending: true)
              .range(offset, offset + pageSize - 1);
      if (response is! List) {
        throw const FormatException('Invalid public catalog page.');
      }
      final rows = response;
      for (final row in rows) {
        final envelope =
            jsonDecode(row['content'] as String) as Map<String, dynamic>;
        final payload = envelope['payload'] as Map<String, dynamic>;
        if (namespace == 'grammar' && !_isPublicGrammar(payload)) {
          throw const FormatException('Private scoring material in catalog.');
        }
        final expectedKind =
            namespace == 'grammar' ? 'grammar_lesson' : 'vocabulary_topic';
        if (envelope['format'] != 'studydeck.catalog.lesson.v1' ||
            envelope['kind'] != expectedKind ||
            envelope['external_id'] != payload['id'] ||
            !seen.add(payload['id'] as Object) ||
            row['order_index'] != payloads.length) {
          throw FormatException(
              'Catalog payload or order is invalid: $namespace, '
              'index ${row['order_index']}, expected ${payloads.length}.');
        }
        final visiblePayload =
            const {'cefr', 'expanded_cefr'}.contains(namespace)
                ? completeCefrTopic(payload)
                : payload;
        payloads.add(preview
            ? {...visiblePayload, 'catalog_preview': true}
            : visiblePayload);
      }
      if (rows.isEmpty) break;
    }
    if (payloads.length != expectedCount) {
      throw const FormatException('Catalog release is incomplete.');
    }
    _cache[namespace] = payloads;
    return payloads;
  }

  Future<List<Map<String, dynamic>>> ieltsTopics() async => [
        ...await load('ielts_legacy'),
        ...await load('ielts_open'),
      ];

  static bool _isPublicGrammar(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key
            .toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
            .toLowerCase();
        if (const {
              'correctindex',
              'correctanswer',
              'answerkey',
              'explanation',
              'fulltranscript',
              'transcriptevidence'
            }.contains(key) ||
            !_isPublicGrammar(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_isPublicGrammar);
    }
    return true;
  }
}
