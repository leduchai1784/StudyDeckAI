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

  Future<List<Map<String, dynamic>>> load(String namespace) async {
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
        release['state'] != 'ready') {
      throw const FormatException('Catalog release is not ready.');
    }
    final expectedCount = release['lesson_count'] as int;
    if (expectedCount < 1 || expectedCount > 1000) {
      throw const FormatException('Invalid catalog inventory.');
    }
    final payloads = <Map<String, dynamic>>[];
    final seen = <Object>{};
    for (var offset = 0; offset < expectedCount; offset += pageSize) {
      final rows = await client
          .from('lessons')
          .select('content,order_index')
          .eq('course_id', courses.single['id'])
          .order('order_index', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      for (final row in rows) {
        final envelope =
            jsonDecode(row['content'] as String) as Map<String, dynamic>;
        final payload = envelope['payload'] as Map<String, dynamic>;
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
        payloads.add(payload);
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
}
