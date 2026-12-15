import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';

void main() {
  test('live Writing retains both owner datasets and exact reference content',
      () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
    try {
      final repository = WritingCatalogRepository(client: client, pageSize: 7);
      final prompts = await repository.load('writing_prompts');
      expect(prompts, [for (final p in WritingMockData.prompts) p.toJson()]);
      final models = await repository.getPrompts();
      expect(models.length, 9);
      expect(models.every((p) => p.viewsCount == 0), isTrue);
      final expected = <dynamic>[];
      for (var step = 1; step <= 5; step++) {
        expected.addAll(jsonDecode(
            File('assets/data/writing_translation_buoc$step.json')
                .readAsStringSync()) as List);
      }
      final actual = await repository.load('writing_translation');
      expect(actual, expected);
      final translations =
          WritingTranslationRepository(catalog: repository, useCloud: true);
      final counts = <int>[];
      var total = 0;
      for (var step = 1; step <= 5; step++) {
        final rows = await translations.getExercisesByStep(step);
        counts.add(rows.length);
        total += rows.fold(0, (int n, r) => n + r.sentences.length);
      }
      expect(counts, [8, 15, 15, 10, 3]);
      expect(total, 1713);
      final firstId = actual.first['exercise_id'] as String;
      expect(
          (await translations.getExerciseById(firstId))?.exerciseId, firstId);
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_WRITING_READ'),
      timeout: const Timeout(Duration(minutes: 2)));
}
