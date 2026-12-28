// Explicit opt-in: public read-only catalog lookup, no learner/provider writes.
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';

void main() {
  test('q6 resolves an existing public Cloud past-simple subtopic', () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
    try {
      final catalog = CloudLearningCatalog(client: client);
      final state = EntryCheckState(
          formId: EntryCheckForms.ten.id,
          status: EntryCheckStatus.completed,
          answers: {
            for (final q in EntryCheckForms.ten.questions)
              q.id: q.id == 'q6' ? 'a' : q.correctChoiceId,
          });
      final result = await EntryCheckRecommender(catalog: catalog.load)
          .suggest(state, priority: PracticePriority.grammar);
      expect(result, isNotNull);
      expect(result!.lesson.route, '/grammar/lesson');
      expect(result.reason, contains('câu 6'));
      final extra = result.lesson.extra! as Map;
      final rows = await catalog.load('grammar');
      final lesson = rows.singleWhere((row) => row['id'] == result.lesson.id);
      final subtopic = (lesson['subtopics']
          as List)[extra['initialSubtopicIndex'] as int] as Map;
      expect(subtopic['title'], result.lesson.title);
      expect(extra['initialSubtopicId'], subtopic['id']);
      expect(result.lesson.title.toLowerCase(), contains('quá khứ đơn'));
      // Public catalog IDs/titles only; no key/token/learner information.
      // ignore: avoid_print
      print(
          'ENTRY_CHECK_PUBLIC_MATCH ${result.lesson.id} / ${extra['initialSubtopicIndex']} / ${result.lesson.title}');
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_ENTRY_CHECK_CATALOG'),
      timeout: const Timeout(Duration(seconds: 45)));
}
