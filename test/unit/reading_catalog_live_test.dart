// Opt-in real public Cloud reads only; no attempts, answers or learner writes.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';

void main() {
  test('live Reading has all 11 tests 33 passages and 440 public questions',
      () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
    try {
      final service = ReadingCatalogService(client: client);
      final items = await service.listTests();
      final source =
          jsonDecode(File('assets/data/reading_tests.json').readAsStringSync())
              as List;
      expect(items.map((t) => t.id).toSet(),
          source.map((t) => t['testId']).toSet());
      var passages = 0, questions = 0;
      for (final item in items) {
        final actual = await service.loadTest(item);
        final original = source.singleWhere((t) => t['testId'] == item.id);
        passages += actual.length;
        for (final passage in actual) {
          final src = (original['passages'] as List)
              .singleWhere((p) => p['youpassId'] == passage.id);
          expect(passage.html, src['contentHtml']);
          expect(passage.questions.length, (src['questions'] as List).length);
          questions += passage.questions.length;
          for (final question in passage.questions) {
            expect(question.containsKey('correct_answer'), false);
            expect(question.containsKey('explanation'), false);
          }
        }
      }
      expect(passages, 33);
      expect(questions, 440);
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_READING_READ'),
      timeout: const Timeout(Duration(minutes: 3)));
}
