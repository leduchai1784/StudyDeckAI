import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';
import '../models/vocabulary_catalog.dart';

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
      bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true);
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
            .order('order_index')
            .order('id')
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
    final key =
        '${summary.collection.name}:${summary.lessonId}:${summary.releaseDescription}';
    final pending = _topicRequests[key];
    if (pending != null) return pending;
    final generation = _generation;
    final task = _fetchVocabularyTopic(summary, key, generation);
    _topicRequests[key] = task;
    try {
      return await task;
    } finally {
      if (identical(_topicRequests[key], task)) _topicRequests.remove(key);
    }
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
    if (cached != null) {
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
          word['title'] is! String) {
        throw const FormatException('Invalid or duplicate topic word');
      }
    }
    final pendingWord = (payload['words'] as List).any((word) => const [
          'pending',
          'pending_review',
          'rejected'
        ].contains(word['review_status']));
    final topic = _freezeVocabulary({
      ...payload,
      'catalog_preview': summary.previewOnly || pendingWord,
      'catalog_lesson_id': summary.lessonId,
      'catalog_course_id': summary.courseId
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
        payloads.add(preview ? {...payload, 'catalog_preview': true} : payload);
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
