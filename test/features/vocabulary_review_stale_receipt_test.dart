import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

const _kind = VocabularyPracticeKind.cefr;
const _summary = VocabularyTopicSummary(
  courseId: 'combined-cefr',
  collection: VocabularyCollection.cefr,
  lessonId: 'combined-cefr-A1',
  title: 'CEFR A1 fixture',
  orderIndex: 0,
  cefrLevel: 'A1',
  releaseDescription: 'current-cefr-fixture',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final saveCleanReceipt in [false, true]) {
    test(
      saveCleanReceipt
          ? 'a newer clean A1 receipt suppresses review while the topic loads'
          : 'an unchanged missed A1 receipt still recommends the loaded topic',
      () async {
        SharedPreferences.setMockInitialValues({});
        final scope = UserScope.forTesting()..selectForTesting('fixture-owner');
        addTearDown(scope.dispose);
        final lease = scope.capture();
        final now = DateTime.utc(2026, 12, 29, 16);
        final repository = VocabularyPracticeScoreRepository(
          storage: UserScopedStorage(scope: scope),
        );
        await repository.record(VocabularyPracticeScore(
          attemptId: 'a1-missed',
          deckId: 'A1',
          kind: _kind,
          correct: 1,
          total: 5,
          completedAt: now.subtract(const Duration(minutes: 2)),
        ));

        final loadingTopic = Completer<void>();
        final topicResponse = Completer<Map<String, dynamic>>();
        final service = VocabularyReviewRecommendation(
          decks: const {},
          scope: scope,
          now: () => now,
          maxWait: const Duration(seconds: 15),
          readCefrPage: (offset) async {
            expect(offset, 0);
            return VocabularyCatalogPage(
              items: [_summary],
              totalTopics: 1,
              nextOffset: null,
              releaseDescription: _summary.releaseDescription,
            );
          },
          readTopic: (summary) {
            expect(summary, same(_summary));
            loadingTopic.complete();
            return topicResponse.future;
          },
        );

        final pending = service.suggest({_kind});
        try {
          // Reaching the topic read establishes that the old receipt was found.
          await loadingTopic.future.timeout(const Duration(seconds: 5));
          if (saveCleanReceipt) {
            await repository.record(VocabularyPracticeScore(
              attemptId: 'a1-clean',
              deckId: 'A1',
              kind: _kind,
              correct: 5,
              total: 5,
              completedAt: now,
            ));
          }
          final history = await repository.readHistory(_kind);
          expect(history.map((row) => row.correct),
              saveCleanReceipt ? [5, 1] : [1]);
          expect(history.every((row) => row.deckId == 'A1'), isTrue);
          expect(lease.isCurrent, isTrue);
        } finally {
          topicResponse.complete({
            'id': 'A1',
            'title': _summary.title,
            'catalog_lesson_id': _summary.lessonId,
            'catalog_collection': _summary.collection.name,
            'catalog_preview': false,
            'review_status': 'approved',
            'words': [
              for (var id = 1; id <= 5; id++)
                {'id': id, 'title': 'Word $id', 'viword': 'Từ $id'},
            ],
          });
        }

        final suggestion = await pending;
        if (saveCleanReceipt) {
          expect(suggestion, isNull,
              reason: 'A1 already has a 5/5 receipt. Returned: '
                  '${suggestion?.reason}');
        } else {
          expect(suggestion?.lesson.id, 'A1');
          expect(suggestion?.lesson.route, '/ielts-topic');
          expect(suggestion?.lesson.extra, same(_summary));
          expect(suggestion?.reason, contains('1/5'));
        }
      },
    );
  }
}
