import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';

const reading = FirstLessonSuggestion(
  id: 'reading-1',
  title: 'Reading fixture',
  route: '/reading?test=reading-1',
);
const speaking = FirstLessonSuggestion(
  id: 'speaking-1',
  title: 'Speaking fixture',
  route: '/speaking/practice',
);

Map<String, Object?> grammar(String id, Object? minutes) => {
      'id': id,
      'title': 'Grammar $id',
      'durationMinutes': minutes,
    };

void main() {
  test('resume and due review suppress catalog lookups', () async {
    var calls = 0;
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async {
          calls++;
          return [grammar('g1', 10)];
        },
        firstLesson: FirstLessonService(
          load: (_) async {
            calls++;
            return reading;
          },
        ),
      ),
    );
    expect(await service.suggest(hasContinuing: true), isNull);
    expect(await service.suggest(dueCount: 3), isNull);
    expect(calls, 0);
  });

  test('selected skill beats an exam-goal default', () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('g1', 10)],
        firstLesson: FirstLessonService(
          load: (priority) async =>
              priority == PracticePriority.reading ? reading : null,
        ),
      ),
    );
    final result = await service.suggest(
      goal: 'Luyện thi chứng chỉ quốc tế',
      priority: PracticePriority.reading,
    );
    expect(result?.lesson, same(reading));
    expect(result!.reason, contains('chưa làm bài đầu vào'));
  });

  test('exam goal uses real duration, not unknown metadata', () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [
          grammar('unknown', null),
          grammar('bad-type', '10'),
          grammar('short', 5),
          grammar('long', 15),
        ],
      ),
    );
    final result = await service.suggest(
      goal: 'Luyện thi chứng chỉ quốc tế',
      studyMinutes: 10,
    );
    // Both known durations are five minutes away; stable ID breaks the tie.
    expect(result?.lesson.extra, {
      'lessonId': 'long',
      'initialSubtopicIndex': 0,
    });
  });

  test('unsupported duration does not rank or invent a duration', () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('first', 15), grammar('other', 60)],
      ),
    );
    final result = await service.suggest(
      priority: PracticePriority.grammar,
      studyMinutes: 60,
    );
    expect(result?.lesson.id, 'first');
  });

  test(
    'offline or unavailable preference picks first real fallback stably',
    () async {
      final service = RecommendationService(
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(
            load: (priority) async {
              if (priority == PracticePriority.vocabulary) {
                throw StateError('catalog unavailable');
              }
              if (priority == PracticePriority.speaking) {
                await Future<void>.delayed(const Duration(milliseconds: 5));
                return speaking;
              }
              return priority == PracticePriority.reading ? reading : null;
            },
          ),
        ),
      );
      for (var i = 0; i < 2; i++) {
        final result = await service.suggest(
          priority: PracticePriority.vocabulary,
        );
        expect(result?.lesson, same(speaking));
      }
    },
  );

  test('a deferred attempt contributes no weak-topic diagnosis', () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        firstLesson: FirstLessonService(load: (_) async => reading),
      ),
    );
    final result = await service.suggest(
      entryCheck: EntryCheckState(
        formId: EntryCheckForms.ten.id,
        status: EntryCheckStatus.deferred,
        answers: {'q6': 'a'},
      ),
      priority: PracticePriority.reading,
    );
    expect(result?.lesson, same(reading));
    expect(result!.reason, isNot(contains('câu 6')));
  });

  test('an empty catalog does not suggest a synthetic lesson', () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => null),
      ),
    );
    expect(await service.suggest(), isNull);
  });
}
