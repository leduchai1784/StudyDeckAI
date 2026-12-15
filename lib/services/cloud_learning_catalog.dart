import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';

/// Public owner-authorized demo content. Never reads or writes learner records.
/// Existing asset IDs and deck order are carried intact inside lesson payloads.
class CloudLearningCatalog {
  CloudLearningCatalog({SupabaseClient? client, this.pageSize = 10})
      : _client = client;

  static final instance = CloudLearningCatalog();
  static const enabled =
      bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true);
  static const prefix = 'studydeck.catalog.v1.';
  final SupabaseClient? _client;
  final int pageSize;
  final _cache = <String, List<Map<String, dynamic>>>{};

  SupabaseClient get client => _client ?? SupabaseService.instance.client;

  void clearCache() => _cache.clear();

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
