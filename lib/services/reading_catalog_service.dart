import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/network/supabase_service.dart';
import '../features/skills/reading/models/cloud_reading_models.dart';

/// Public reading material only. No attempt, answer key or learner writes.
class ReadingCatalogService {
  ReadingCatalogService({SupabaseClient? client}) : _client = client;
  final SupabaseClient? _client;
  SupabaseClient get client => _client ?? SupabaseService.instance.client;
  static const category = 'owner_reading_preview_v1';
  static const pageSize = 20;

  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async {
    if (offset < 0) throw ArgumentError.value(offset, 'offset');
    final rows = await client
        .from('reading_tests')
        .select('id,title,book_series,test_number,total_questions')
        .eq('category', category)
        .order('book_series', ascending: true)
        .order('test_number', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + pageSize - 1);
    return rows.map(ReadingCatalogItem.fromJson).toList();
  }

  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async {
    // Recheck release identity on detail, including callers with route extras.
    final eligible = await client
        .from('reading_tests')
        .select('id')
        .eq('id', test.id)
        .eq('category', category)
        .limit(1);
    if (eligible.length != 1) {
      throw const FormatException('Reading is unavailable');
    }
    final passages = await client
        .from('reading_passages')
        .select('id,title,part_number,content_html')
        .eq('test_id', test.id)
        .order('part_number', ascending: true);
    if (passages.length != 3 ||
        passages.indexed.any((p) => p.$2['part_number'] != p.$1 + 1)) {
      throw const FormatException('Incomplete reading passages');
    }
    final ids = passages.map((p) => p['id'] as String).toList();
    final questions = await client
        .from('reading_questions')
        .select('id,passage_id,question_number,question_type,question_text,'
            'group_id,group_html,question_html,block_config')
        .inFilter('passage_id', ids)
        .order('question_number', ascending: true);
    final seen = <String>{};
    if (questions.length != test.questionCount ||
        questions.indexed.any((q) =>
            q.$2['question_number'] != q.$1 + 1 ||
            !seen.add(q.$2['id'] as String) ||
            !ids.contains(q.$2['passage_id'])) ||
        !_isPublic(questions)) {
      throw const FormatException('Invalid public reading questions');
    }
    return [
      for (final passage in passages)
        ReadingCatalogPassage(
          id: passage['id'] as String,
          title: passage['title'] as String,
          part: passage['part_number'] as int,
          html: passage['content_html'] as String,
          questions:
              questions.where((q) => q['passage_id'] == passage['id']).toList(),
        )
    ];
  }

  static bool _isPublic(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key
            .toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
            .toLowerCase();
        if (const {
              'answer',
              'answers',
              'correctanswer',
              'correctanswers',
              'correctindex',
              'answerkey',
              'explanation',
              'explanations',
              'solution',
              'solutions'
            }.contains(key) ||
            !_isPublic(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_isPublic);
    }
    return true;
  }
}
