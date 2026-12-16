// Explicit opt-in, public read-only Cloud check. No learner/provider requests.
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/models/vocabulary_completeness.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

void main() {
  test('all cleaned CEFR and IELTS topics can open the existing flashcards',
      () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    try {
      final catalog = CloudLearningCatalog(client: client);
      final levels = await catalog.combinedCefrPage();
      expect(levels.totalTopics, 6);
      final counts = <int>[];
      for (final summary in levels.items) {
        final topic = await catalog.vocabularyTopic(summary);
        expect(topic['catalog_preview'], false, reason: summary.title);
        final words = (topic['words'] as List).cast<Map<String, dynamic>>();
        expect(words.every(isCompleteCefrWord), true);
        expect(words.every((w) => w['review_status'] == 'approved'), true);
        counts.add(words.length);
      }
      expect(counts, [40, 120, 214, 80, 30, 30]);
      var offset = 0, topics = 0, words = 0;
      while (true) {
        final page = await catalog
            .vocabularyPage(VocabularyCollection.expandedTopic, offset: offset);
        for (final summary in page.items) {
          final topic = await catalog.vocabularyTopic(summary);
          expect(topic['catalog_preview'], false, reason: summary.title);
          expect(topic['catalog_owner_approved'], true);
          final values = (topic['words'] as List).cast<Map<String, dynamic>>();
          expect(values, isNotEmpty);
          expect(values.every(isCompleteCefrWord), true);
          expect(values.every((w) => w['review_status'] == 'approved'), true);
          words += values.length;
          topics++;
        }
        if (page.nextOffset == null) break;
        offset = page.nextOffset!;
      }
      expect(topics, 19);
      expect(words, 380);
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_CATALOG_READ'),
      timeout: const Timeout(Duration(minutes: 3)));
}
