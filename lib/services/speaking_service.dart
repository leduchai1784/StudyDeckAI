import 'dart:convert';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/network/supabase_service.dart';

/// Public nested Speaking content; never touches recordings or learner data.
class SpeakingService {
  SpeakingService({SupabaseClient? client}) : _client = client;
  final SupabaseClient? _client;
  SupabaseClient get client => _client ?? SupabaseService.instance.client;
  static const enabled =
      kReleaseMode || bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true);
  static const topic = 'studydeck.catalog.v1.speaking_forecast';
  static const inventories = {
    'speaking_forecast_part1_compulsory.json': 2,
    'speaking_forecast_part1.json': 44,
    'speaking_forecast_part2_3.json': 66,
  };
  Future<Map<String, List<dynamic>>>? _pending;
  Map<String, List<dynamic>>? _cache;
  void clearCache() {
    _cache = null;
  }

  Future<Map<String, List<dynamic>>> loadForecast() {
    if (_cache != null) return Future.value(_cache);
    return _pending ??= _load().whenComplete(() => _pending = null);
  }

  /// Current coverage must not trust the shared Learning screen cache or
  /// pending request. Recheck the same authorized reference publication
  /// after the bounded complete catalogue read, without updating that cache.
  Future<Map<String, List<dynamic>>> loadFreshReferenceForecast() =>
      _load(verifyPublication: true);

  Future<Map<String, List<dynamic>>> _load({
    bool verifyPublication = false,
  }) async {
    final courses = await client
        .from('courses')
        .select('id,description')
        .eq('topic', topic)
        .limit(2);
    if (courses.length != 1) {
      throw const FormatException('Speaking release unavailable');
    }
    final release = jsonDecode(courses.single['description'] as String) as Map;
    if (release['format'] != 'studydeck.catalog.release.v1' ||
        release['state'] != 'ready' ||
        release['lesson_count'] != 112 ||
        release['question_count'] != 576) {
      throw const FormatException('Speaking release is incomplete');
    }
    if (verifyPublication) {
      final hashes = release['source_hashes'];
      final digest = RegExp(r'^[a-f0-9]{64}$');
      if (release['scope'] != 'reference_topics_no_scores_or_forecast_guarantee' ||
          release['authorization'] !=
              'owner_requested_speaking_continuation_after_content_ownership_confirmation_20261215' ||
          hashes is! Map || hashes.length != inventories.length ||
          !inventories.keys.every((key) =>
              hashes[key] is String && digest.hasMatch(hashes[key] as String))) {
        throw const FormatException('Speaking reference publication unavailable');
      }
    }
    final result = {for (final name in inventories.keys) name: <dynamic>[]};
    final seen = <String>{};
    var index = 0, questions = 0;
    for (var offset = 0; offset < 112; offset += 20) {
      final rows = await client
          .from('lessons')
          .select('order_index,content')
          .eq('course_id', courses.single['id'])
          .order('order_index', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + 19);
      if (rows.length != (112 - offset < 20 ? 112 - offset : 20)) {
        throw const FormatException('Incomplete Speaking page');
      }
      for (final row in rows) {
        final envelope = jsonDecode(row['content'] as String) as Map;
        final file = envelope['source_file'];
        final payload = envelope['payload'] as Map<String, dynamic>;
        final prefix = switch (file) {
          'speaking_forecast_part1_compulsory.json' =>
            'speaking_p1_compulsory_',
          'speaking_forecast_part1.json' => 'speaking_p1_t',
          'speaking_forecast_part2_3.json' => 'speaking_p23_t',
          _ => throw const FormatException('Unknown Speaking source'),
        };
        final id = '$prefix${payload['topicNumber']}';
        if (envelope['format'] != 'studydeck.catalog.lesson.v1' ||
            envelope['kind'] != 'speaking_forecast_topic' ||
            envelope['external_id'] != id ||
            !seen.add(id) ||
            row['order_index'] != index++) {
          throw const FormatException('Invalid Speaking identity/order');
        }
        if ((payload['topicTitle'] as String).trim().isEmpty) {
          throw const FormatException('Missing Speaking title');
        }
        final prompts = file == 'speaking_forecast_part2_3.json'
            ? [payload['topicTitle'], ...payload['part3Questions'] as List]
            : payload['questions'] as List;
        if (prompts.isEmpty ||
            prompts.any((q) => q is! String || q.trim().isEmpty)) {
          throw const FormatException('Missing Speaking question');
        }
        if (file == 'speaking_forecast_part2_3.json' &&
            ((payload['cueCardPrompts'] as List).isEmpty ||
                (payload['cueCardPrompts'] as List)
                    .any((q) => q is! String || q.trim().isEmpty))) {
          throw const FormatException('Missing Speaking cue card');
        }
        questions += prompts.length;
        result[file]!.add(payload);
      }
    }
    if (questions != 576 ||
        inventories.entries.any((e) => result[e.key]!.length != e.value)) {
      throw const FormatException('Invalid Speaking inventory');
    }
    if (verifyPublication) {
      final current = await client
          .from('courses')
          .select('id,description')
          .eq('topic', topic)
          .limit(2);
      if (current.length != 1 ||
          current.single['id'] != courses.single['id'] ||
          current.single['description'] != courses.single['description']) {
        throw const FormatException('Speaking publication changed during verification');
      }
      return result;
    }
    return _cache = result;
  }
}
