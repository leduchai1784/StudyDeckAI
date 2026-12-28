import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/network/supabase_service.dart';
import '../models/writing_model.dart';

/// Owner-published study material, not assessment keys or verified band scores.
class WritingCatalogRepository {
  WritingCatalogRepository({SupabaseClient? client, this.pageSize = 10})
      : _client = client;
  static final instance = WritingCatalogRepository();
  final SupabaseClient? _client;
  final int pageSize;
  final _cache = <String, List<Map<String, dynamic>>>{};
  final _pending = <String, Future<List<Map<String, dynamic>>>>{};
  SupabaseClient get client => _client ?? SupabaseService.instance.client;

  void clearCache() => _cache.clear();
  Future<List<WritingPrompt>> getPrompts() async =>
      (await load('writing_prompts')).map(WritingPrompt.fromJson).toList();

  /// A completion or current progress decision must not trust the catalogue
  /// cached at screen entry. Bypass shared pending/cache state and confirm
  /// the same publication descriptor after all bounded pages are read.
  Future<List<WritingPrompt>> getFreshPrompts() async {
    if (pageSize < 1 || pageSize > 50) {
      throw ArgumentError.value(pageSize, 'pageSize');
    }
    return (await _download('writing_prompts',
            cacheResult: false, verifyPublication: true))
        .map(WritingPrompt.fromJson).toList();
  }

  Future<List<Map<String, dynamic>>> load(String namespace) async {
    if (!const {'writing_prompts', 'writing_translation'}.contains(namespace)) {
      throw ArgumentError.value(namespace, 'namespace');
    }
    if (pageSize < 1 || pageSize > 50) {
      throw ArgumentError.value(pageSize, 'pageSize');
    }
    if (_cache.containsKey(namespace)) return _cache[namespace]!;
    if (_pending.containsKey(namespace)) return _pending[namespace]!;
    final future = _download(namespace);
    _pending[namespace] = future;
    try {
      return await future;
    } finally {
      _pending.remove(namespace);
    }
  }

  Future<List<Map<String, dynamic>>> _download(String namespace,
      {bool cacheResult = true, bool verifyPublication = false}) async {
    final courses = await client
        .from('courses')
        .select('id,description')
        .eq('topic', 'studydeck.catalog.v1.$namespace')
        .limit(2);
    if (courses.length != 1) {
      throw const FormatException('Writing release unavailable.');
    }
    final release = jsonDecode(courses.single['description'] as String)
        as Map<String, dynamic>;
    final count = release['lesson_count'];
    if (release['format'] != 'studydeck.catalog.release.v1' ||
        release['state'] != 'ready' ||
        release['usage'] != 'reference_study' ||
        count is! int ||
        count < 1 ||
        count > 1000) {
      throw const FormatException('Writing release not ready.');
    }
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var offset = 0; offset < count; offset += pageSize) {
      final rows = await client
          .from('lessons')
          .select('id,order_index,content')
          .eq('course_id', courses.single['id'])
          .order('order_index', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      for (final row in rows) {
        final envelope =
            jsonDecode(row['content'] as String) as Map<String, dynamic>;
        final payload = envelope['payload'] as Map<String, dynamic>;
        final id = payload['id'];
        if (envelope['format'] != 'studydeck.catalog.lesson.v1' ||
            envelope['kind'] != namespace ||
            envelope['external_id'] != id ||
            id is! String ||
            id.isEmpty ||
            !seen.add(id) ||
            row['order_index'] != result.length) {
          throw const FormatException('Invalid Writing content or order.');
        }
        result.add(payload);
      }
      if (rows.isEmpty) break;
    }
    if (result.length != count) {
      throw const FormatException('Incomplete Writing release.');
    }
    if (verifyPublication) {
      final current = await client.from('courses')
          .select('id,description')
          .eq('topic', 'studydeck.catalog.v1.$namespace')
          .limit(2);
      if (current.length != 1 ||
          current.single['id'] != courses.single['id'] ||
          current.single['description'] != courses.single['description']) {
        throw const FormatException('Writing publication changed during verification.');
      }
    }
    if (cacheResult) _cache[namespace] = result;
    return result;
  }
}
