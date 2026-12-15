// Explicit opt-in, read-only Cloud verification against sxrbxlsuuqidjrpgzxwb.
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/services/listening_service.dart';

void main() {
  test(
    'live Supabase listening catalog loads 42 tests, 220 dictations, 43 IPA categories',
    () async {
      final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
      final service = ListeningService(client: client, pageSize: 200);
      try {
        final tests = await service.fetchTests();
        expect(tests.length, 42);
        expect(
          tests.where((t) => t.bookSeries != null).length,
          41,
        );

        final cam10 = tests.firstWhere((t) => t.id == 'cam10_test1');
        final cam10Detail = await service.fetchTestDetail(cam10);
        expect(cam10Detail.sections.length, 4);
        expect(cam10Detail.totalQuestions, 40);

        final dictations = await service.fetchDictationExercises();
        expect(dictations.length, 220);
        final sampleDict =
            dictations.firstWhere((d) => d.id == 'dict_ielts_01');
        final dictDetail = await service.fetchDictationDetail(sampleDict);
        expect(dictDetail.sentences.length, 15);
        expect(dictDetail.sentences.length, sampleDict.totalSentences);

        final ipa = await service.fetchIpaCategories();
        expect(ipa.length, 43);
        final totalIpaQuestions =
            ipa.fold<int>(0, (sum, c) => sum + c.questions.length);
        expect(totalIpaQuestions, 408);
      } finally {
        await client.dispose();
      }
    },
    skip: !const bool.fromEnvironment('LIVE_CATALOG_READ'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
