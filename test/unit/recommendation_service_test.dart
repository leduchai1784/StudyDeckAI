import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_review_recommendation.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/ielts_starter_resolver.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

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
  test('Reading and Listening have no bundled automatic starter', () async {
    for (final skill in ['reading', 'listening']) {
      final result = await RecommendationService().suggest(
        roadmapSkills: {skill},
        studyMinutes: 5,
      );
      expect(result, isNull);
    }
  });

  test('retired lesson callbacks never override a current eligible catalog result', () async {
    const removed = [
      '/reading/studydeck-practice',
      '/reading/studydeck-typed-practice',
      '/listening/studydeck-practice',
      '/grammar/studydeck-practice',
      '/dictation/studydeck-practice',
    ];
    for (final route in removed) {
      final stale = EntryCheckRecommendation(
        FirstLessonSuggestion(id: 'old-source', title: 'Old source', route: route),
        'Old receipt',
      );
      final service = RecommendationService(
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(load: (priority) async => reading),
        ),
        practiceReviewWithListening: (_, __, ___, ____, _____) async => stale,
      );
      final result = await service.suggest(roadmapSkills: {'reading'});
      expect(result?.lesson, same(reading));
      expect(isBundledPracticeRoute(route), isTrue);
    }
  });

  _testIpaReviewEvidence();

  group('explicit IELTS starter routing', () {
    late UserScope scope;
    late IeltsStarterResolver starter;
    late VocabularyTopicSummary selectedTopic;
    var pages = 0, topics = 0;
    setUp(() {
      scope = UserScope.forTesting();
      scope.selectForTesting('ielts-starter-fixture');
      pages = topics = 0;
      final release = jsonEncode({
        'format': 'studydeck.catalog.release.v1',
        'state': 'ready',
        'lesson_count': 1,
      });
      selectedTopic = VocabularyTopicSummary(
        collection: VocabularyCollection.ieltsLegacy,
        courseId: 'legacy-course',
        lessonId: 'legacy-lesson',
        title: 'Education fixture',
        orderIndex: 0,
        releaseDescription: release,
      );
      starter = IeltsStarterResolver(
        scope: scope,
        readPage: (offset) async {
          pages++;
          expect(offset, 0);
          return VocabularyCatalogPage(
            items: [selectedTopic],
            totalTopics: 1,
            nextOffset: null,
            releaseDescription: release,
          );
        },
        readTopic: (summary) async {
          topics++;
          expect(summary, same(selectedTopic));
          return {
            'id': 'IELTS_EDUCATION_FIXTURE',
            'title': selectedTopic.title,
            'catalog_collection': selectedTopic.collection.name,
            'catalog_course_id': selectedTopic.courseId,
            'catalog_lesson_id': selectedTopic.lessonId,
            'catalog_preview': false,
            'words': [
              {'id': 1, 'title': 'Fixture', 'viword': 'Nghĩa fixture'}
            ],
          };
        },
      );
    });
    tearDown(() => scope.dispose());

    test('IELTS-only uses exact starter, not stale survey or CEFR lookup', () async {
      var supportedReads = 0;
      final service = RecommendationService(
        ieltsStarter: starter,
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(load: (_) async {
            supportedReads++;
            return reading;
          }),
        ),
      );
      final result = await service.suggest(
        priority: PracticePriority.reading,
        roadmapSkills: {'ielts'},
        studyMinutes: 5,
      );
      expect(result?.lesson.id, 'IELTS_EDUCATION_FIXTURE');
      expect(result?.lesson.route, '/ielts-topic');
      expect(result?.lesson.extra, same(selectedTopic));
      expect(result?.reason, contains('từ vựng IELTS'));
      expect(result?.reason, isNot(contains('5 phút')));
      expect(supportedReads, 0);
      expect(pages, 1);
      expect(topics, 1);
    });

    test('no explicit IELTS, genuine resume and due skip starter reads', () async {
      final service = RecommendationService(
        ieltsStarter: starter,
        recommender: EntryCheckRecommender(firstLesson:
          FirstLessonService(load: (_) async => reading)),
      );
      expect(await service.suggest(roadmapSkills: {'ipa'}), isNull);
      expect((await service.suggest(roadmapSkills: {'reading'}))?.lesson,
          same(reading));
      expect(await service.suggest(
          roadmapSkills: {'ielts'}, hasContinuing: true), isNull);
      expect(await service.suggest(
          roadmapSkills: {'ielts'}, dueCount: 1), isNull);
      expect(pages, 0);
      expect(topics, 0);
    });

    test('recent qualifying review keeps precedence without starter lookup', () async {
      final review = EntryCheckRecommendation(
        FirstLessonSuggestion(
          id: 'IELTS_EDUCATION_FIXTURE',
          title: selectedTopic.title,
          route: '/ielts-topic',
          extra: selectedTopic,
        ),
        'Gợi ý ôn theo lượt đã lưu.',
      );
      final service = RecommendationService(
        ieltsStarter: starter,
        practiceReview: (allowed, grammar, reading) async {
          expect(allowed, {VocabularyPracticeKind.ielts});
          expect(grammar, isFalse);
          expect(reading, isFalse);
          return review;
        },
      );
      expect(await service.suggest(roadmapSkills: {'ielts'}), same(review));
      expect(pages, 0);
    });

    test('supported selected skill is preferred; IELTS is fallback if no result', () async {
      var allowReading = true;
      final calls = <PracticePriority>[];
      final service = RecommendationService(
        ieltsStarter: starter,
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(load: (priority) async {
            calls.add(priority);
            return allowReading ? reading : null;
          }),
        ),
      );
      final skills = {'reading', 'ielts'};
      expect((await service.suggest(roadmapSkills: skills))?.lesson, same(reading));
      expect(calls, [PracticePriority.reading]);
      expect(pages, 0);
      allowReading = false;
      expect((await service.suggest(roadmapSkills: skills))?.lesson.extra,
          same(selectedTopic));
      expect(calls, [PracticePriority.reading, PracticePriority.reading]);
      expect(pages, 1);
    });

    test('old owner selection cannot start IELTS after a delayed supported lookup', () async {
      final entered = Completer<void>();
      final held = Completer<FirstLessonSuggestion?>();
      final service = RecommendationService(
        ieltsStarter: starter,
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(load: (_) {
            entered.complete();
            return held.future;
          }),
        ),
      );
      final lookup = service.suggest(roadmapSkills: {'reading', 'ielts'});
      await entered.future;
      scope.selectForTesting('new-owner');
      scope.selectForTesting('ielts-starter-fixture');
      held.complete(null);
      expect(await lookup, isNull);
      expect(pages, 0);
      expect(topics, 0);
    });

    test('exhausted supported fallback budget cannot start new IELTS lookup', () async {
      final held = Completer<FirstLessonSuggestion?>();
      final service = RecommendationService(
        ieltsStarter: starter,
        recommender: EntryCheckRecommender(
          maxWait: const Duration(milliseconds: 40),
          firstLesson: FirstLessonService(load: (_) => held.future),
        ),
      );
      expect(await service.suggest(roadmapSkills: {'reading', 'ielts'}), isNull);
      held.complete(null);
      await Future<void>.delayed(Duration.zero);
      expect(pages, 0);
      expect(topics, 0);
    });
  });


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

  test('stalled entry-check grammar stops all later matching and fallback',
      () async {
    final pending = Completer<List<Map<String, dynamic>>>();
    var catalogCalls = 0;
    var fallbackCalls = 0;
    final form = EntryCheckForms.ten;
    final check = EntryCheckState(
      formId: form.id,
      status: EntryCheckStatus.completed,
      currentIndex: form.questions.length - 1,
      answers: {
        for (final question in form.questions)
          question.id: const {'q5', 'q6'}.contains(question.id)
              ? question.choices
                  .firstWhere((choice) => choice.id != question.correctChoiceId)
                  .id
              : question.correctChoiceId,
      },
    );
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        maxWait: const Duration(milliseconds: 100),
        catalog: (_) {
          catalogCalls++;
          return pending.future;
        },
        firstLesson: FirstLessonService(load: (_) async {
          fallbackCalls++;
          return reading;
        }),
      ),
    );

    expect(await service.suggest(entryCheck: check), isNull);
    expect(catalogCalls, 1);
    expect(fallbackCalls, 0);
    // In-flight reads may finish, but their result must not start another
    // request or turn into a late recommendation.
    pending.complete([grammar('late', 10)]);
    await Future<void>.delayed(Duration.zero);
    expect(catalogCalls, 1);
    expect(fallbackCalls, 0);
  });

  test('stalled first lesson stops cross-skill fallback after shared budget',
      () async {
    final pending = Completer<FirstLessonSuggestion?>();
    final picked = <PracticePriority>[];
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        maxWait: const Duration(milliseconds: 100),
        firstLesson: FirstLessonService(load: (priority) {
          picked.add(priority);
          return priority == PracticePriority.vocabulary
              ? pending.future
              : Future.value(reading);
        }),
      ),
    );

    expect(await service.suggest(priority: PracticePriority.vocabulary), isNull);
    expect(picked, [PracticePriority.vocabulary]);
    pending.complete(null);
    await Future<void>.delayed(Duration.zero);
    expect(picked, [PracticePriority.vocabulary]);
  });

  test('known first fallback does not wait for a lower-ranked catalog', () async {
    const first = FirstLessonSuggestion(
      id: 'grammar-first',
      title: 'Grammar fixture',
      route: '/grammar/lesson',
    );
    final lower = Completer<FirstLessonSuggestion?>();
    final picked = <PracticePriority>[];
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        maxWait: const Duration(seconds: 3),
        firstLesson: FirstLessonService(load: (priority) {
          picked.add(priority);
          return switch (priority) {
            PracticePriority.grammar => Future.value(first),
            PracticePriority.writing => lower.future,
            _ => Future<FirstLessonSuggestion?>.value(null),
          };
        }),
      ),
    );
    final pending = service.suggest(priority: PracticePriority.vocabulary);
    try {
      final result = await pending.timeout(const Duration(seconds: 1));
      expect(result?.lesson, same(first));
      expect(lower.isCompleted, isFalse);
      expect(picked, [
        PracticePriority.vocabulary,
        PracticePriority.grammar,
        PracticePriority.listening,
        PracticePriority.speaking,
        PracticePriority.reading,
        PracticePriority.writing,
      ]);
    } finally {
      // The unused, already-started lower catalog can fail after return.
      // Its future must still be handled by the service.
      lower.completeError(StateError('late catalog unavailable'));
      await pending;
      await Future<void>.delayed(Duration.zero);
    }
  });

  test('fast later fallback cannot overtake an earlier ranked catalog', () async {
    const first = FirstLessonSuggestion(
      id: 'grammar-first',
      title: 'Grammar fixture',
      route: '/grammar/lesson',
    );
    final earlier = Completer<FirstLessonSuggestion?>();
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        firstLesson: FirstLessonService(load: (priority) {
          return switch (priority) {
            PracticePriority.grammar => earlier.future,
            PracticePriority.reading => Future.value(reading),
            _ => Future<FirstLessonSuggestion?>.value(null),
          };
        }),
      ),
    );
    var returned = false;
    final pending = service
        .suggest(priority: PracticePriority.vocabulary)
        .whenComplete(() {
          returned = true;
        });
    try {
      await Future<void>.delayed(Duration.zero);
      expect(returned, isFalse);
      earlier.complete(first);
      expect((await pending)?.lesson, same(first));
    } finally {
      if (!earlier.isCompleted) earlier.complete(null);
      await pending;
    }
  });

  test('shared deadline still abstains if earlier fallback never resolves',
      () async {
    final earlier = Completer<FirstLessonSuggestion?>();
    final picked = <PracticePriority>[];
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        maxWait: const Duration(milliseconds: 100),
        firstLesson: FirstLessonService(load: (priority) {
          picked.add(priority);
          return switch (priority) {
            PracticePriority.grammar => earlier.future,
            PracticePriority.reading => Future.value(reading),
            _ => Future<FirstLessonSuggestion?>.value(null),
          };
        }),
      ),
    );
    try {
      expect(await service.suggest(priority: PracticePriority.vocabulary),
          isNull);
      expect(picked.length, 6);
      expect(picked.toSet().length, 6);
    } finally {
      if (!earlier.isCompleted) earlier.complete(null);
      await Future<void>.delayed(Duration.zero);
      expect(picked.length, 6);
    }
  });

  test('fast catalog error leaves time for a valid selected-module fallback',
      () async {
    final picked = <PracticePriority>[];
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => throw StateError('catalog unavailable'),
        firstLesson: FirstLessonService(load: (priority) async {
          picked.add(priority);
          return priority == PracticePriority.reading ? reading : null;
        }),
      ),
    );

    final result =
        await service.suggest(roadmapSkills: {'grammar', 'reading'});
    expect(result?.lesson, same(reading));
    expect(picked, [PracticePriority.grammar, PracticePriority.reading]);
  });

  test('explains an explicit available Grammar priority without an AI or duration claim',
      () async {
    final result = await RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('grm-fixture', 364)],
      ),
    ).suggest(
      roadmapSkills: {'grammar'},
      studyMinutes: 30,
    );
    expect(result?.lesson.id, 'grm-fixture');
    expect(result?.lesson.route, '/grammar/lesson');
    expect(result?.reason, 'Theo ưu tiên Ngữ pháp của bạn; bạn chưa làm bài đầu vào.');
    expect(result?.reason, isNot(contains('30 phút')));
  });

  test('does not claim a selected priority when its module falls back',
      () async {
    final result = await RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(
            load: (priority) async =>
                priority == PracticePriority.reading ? reading : null),
      ),
    ).suggest(priority: PracticePriority.speaking);
    expect(result?.lesson, same(reading));
    expect(result?.reason, isNot(contains('Theo ưu tiên')));
  });

  test('shared vocabulary route needs a CEFR identity to explain CEFR priority',
      () async {
    for (final collection in [
      VocabularyCollection.cefr,
      VocabularyCollection.ieltsLegacy,
    ]) {
      final summary = VocabularyTopicSummary(
        collection: collection,
        courseId: 'fixture-course',
        lessonId: 'fixture-lesson',
        title: 'Fixture vocabulary',
        orderIndex: 0,
        releaseDescription: 'fixture release',
      );
      final result = await RecommendationService(
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(
            load: (_) async => FirstLessonSuggestion(
                id: 'fixture-lesson', title: summary.title,
                route: '/ielts-topic', extra: summary),
          ),
        ),
      ).suggest(roadmapSkills: {'cefr'});
      expect(result?.lesson.extra, same(summary));
      expect(result?.reason.contains('Theo ưu tiên Từ vựng'),
          collection.isCefr);
    }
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
    expect(result.reason, contains('Theo ưu tiên Đọc'));
  });

  test(
    'saved roadmap skill beats stale survey and old assessment errors',
    () async {
      final picked = <PracticePriority>[];
      const listening = FirstLessonSuggestion(
        id: 'listening-fixture',
        title: 'Listening',
        route: '/listening',
      );
      final recommender = RecommendationService(
        recommender: EntryCheckRecommender(
          catalog: (_) async => [grammar('wrong-topic', 10)],
          firstLesson: FirstLessonService(
            load: (p) async {
              picked.add(p);
              return p == PracticePriority.listening ? listening : reading;
            },
          ),
        ),
      );
      final form = EntryCheckForms.ten;
      final check = EntryCheckState(
        formId: form.id,
        status: EntryCheckStatus.completed,
        currentIndex: form.questions.length - 1,
        answers: {
          for (final q in form.questions)
            q.id: q.id == 'q6'
                ? q.choices.firstWhere((c) => c.id != q.correctChoiceId).id
                : q.correctChoiceId,
        },
      );
      final result = await recommender.suggest(
        entryCheck: check,
        priority: PracticePriority.reading,
        studyMinutes: 30,
        roadmapSkills: {'listening'},
      );
      expect(result?.lesson, same(listening));
      expect(picked, [PracticePriority.listening]);
    },
  );

  test(
    'saved multi-skill filter tries only selected supported modules',
    () async {
      final picked = <PracticePriority>[];
      final recommender = RecommendationService(
        recommender: EntryCheckRecommender(
          catalog: (_) async => [],
          firstLesson: FirstLessonService(
            load: (p) async {
              picked.add(p);
              return p == PracticePriority.reading ? reading : null;
            },
          ),
        ),
      );
      final result = await recommender.suggest(
        priority: PracticePriority.writing,
        roadmapSkills: {'reading', 'listening', 'ipa'},
      );
      expect(result?.lesson, same(reading));
      expect(result?.reason, contains('Theo ưu tiên Đọc'));
      expect(result?.reason, isNot(contains('ưu tiên Viết')));
      expect(picked, [PracticePriority.listening, PracticePriority.reading]);
      picked.clear();
      expect(
        await recommender.suggest(roadmapSkills: {'ipa'}),
        isNull,
      );
      expect(picked, isEmpty);
    },
  );

  test(
    'clearing roadmap skills does not restore stale survey priority',
    () async {
      final picked = <PracticePriority>[];
      final recommender = RecommendationService(
        recommender: EntryCheckRecommender(
          firstLesson: FirstLessonService(
            load: (p) async {
              picked.add(p);
              return reading;
            },
          ),
        ),
      );
      expect(
        (await recommender.suggest(
          priority: PracticePriority.reading,
          roadmapSkills: {},
        ))
            ?.lesson,
        same(reading),
      );
      expect(picked, [PracticePriority.vocabulary]);
    },
  );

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

  test('actual daily remainder is a soft rank hint, not the configured total',
      () async {
    const time = DailyStudyTime(
      milliseconds: 1340000, goalMinutes: 30);
    expect(time.remainingMinutes, 8);
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('whole-goal', 30), grammar('short', 8)],
      ),
    );
    final result = await service.suggest(
        priority: PracticePriority.grammar,
        studyMinutes: 30,
        remainingMinutes: time.remainingMinutes);
    expect(result?.lesson.id, 'short');
  });

  test('no measured goal and invalid remaining hints keep configured ranking',
      () async {
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('first-short', 5), grammar('target', 15)],
      ),
    );
    for (final hint in <int?>[null, -1, 31]) {
      final result = await service.suggest(
        priority: PracticePriority.grammar,
        studyMinutes: 15,
        remainingMinutes: hint,
      );
      expect(result?.lesson.id, 'target');
    }
    expect(
      const DailyStudyTime(milliseconds: 1799999, goalMinutes: 30)
          .remainingMinutes,
      1,
    );
    expect(
      const DailyStudyTime(milliseconds: 1800000, goalMinutes: 30)
          .remainingMinutes,
      0,
    );
  });

  test('goal already met preserves a next lesson and disables time ranking',
      () async {
    const time = DailyStudyTime(
      milliseconds: 1801000, goalMinutes: 30);
    expect(time.remainingMinutes, 0);
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [grammar('first-long', 120), grammar('short', 30)],
      ),
    );
    final result = await service.suggest(
        priority: PracticePriority.grammar,
        studyMinutes: 30,
        remainingMinutes: time.remainingMinutes);
    expect(result?.lesson.id, 'first-long');
  });

  test('remaining time never excludes shorter or longer valid lessons',
      () async {
    expect(const DailyStudyTime(goalMinutes: 30).remainingMinutes, 30);
    expect(const DailyStudyTime().remainingMinutes, isNull);
    for (final (id, duration, remaining) in [
      ('two-minute', 2, 30),
      ('long-lesson', 120, 1),
    ]) {
      final service = RecommendationService(
        recommender: EntryCheckRecommender(
          catalog: (_) async => [grammar(id, duration)],
        ),
      );
      expect((await service.suggest(
        priority: PracticePriority.grammar,
        studyMinutes: 30,
        remainingMinutes: remaining,
      ))?.lesson.id, id);
    }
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

void _testIpaReviewEvidence() {
  const published = IpaMinimalPairCategory(
    id: 'pair-ae-e',
    soundPairTitle: '/æ/ – /e/',
    wordPairLabel: 'bad / bed',
    description: '',
    questions: [
      IpaQuestion(
        id: 'bad-bed',
        wordA: 'bad',
        ipaA: '/bæd/',
        wordB: 'bed',
        ipaB: '/bed/',
        targetWord: 'bad',
      ),
    ],
  );
  final scope = UserScope.instance;
  final now = DateTime.utc(2026, 12, 20);
  IpaPracticeAttempt attempt(
    String id, {
    String? parent,
    String answer = 'bed',
    String target = 'bad',
    String question = 'bad-bed',
    String category = 'pair-ae-e',
    int ageDays = 0,
    bool complete = true,
  }) {
    final date = now.subtract(Duration(days: ageDays));
    return IpaPracticeAttempt(
      id: id,
      categoryId: category,
      questionIds: [question],
      answers: {question: answer},
      targetWords: {question: target},
      cursor: 0,
      startedAt: date.subtract(const Duration(minutes: 1)),
      completedAt: complete ? date : null,
      parentId: parent,
    );
  }

  group('IPA practice evidence', () {
    setUp(() => scope.selectForTesting('owner-a'));
    tearDown(() => scope.selectForTesting(null));

    IpaMinimalPairCategory? suggest(
      List<IpaPracticeAttempt> attempts, {
      UserLease? lease,
      List<IpaMinimalPairCategory> pairs = const [published],
    }) =>
        selectIpaReviewPair(
          lease: lease ?? scope.capture(),
          ownerAttempts: attempts,
          publishedPairs: pairs,
          now: now,
        );

    test('suggests the real pair without exposing a proficiency score', () {
      expect(suggest([attempt('wrong')]), same(published));
    });

    test('guest and switched account cannot reuse a recommendation', () {
      final previous = scope.capture();
      scope.selectForTesting('owner-b');
      expect(suggest([attempt('wrong')], lease: previous), isNull);
      scope.selectForTesting(null);
      expect(suggest([attempt('wrong')]), isNull);
    });

    test('ignores retries, in-progress, stale and future attempts', () {
      expect(
        suggest([
          attempt('retry', parent: 'original'),
          attempt('draft', complete: false),
          attempt('stale', ageDays: 15),
          attempt('future', ageDays: -1),
        ]),
        isNull,
      );
    });

    test('rejects absent or ambiguous pairs and mismatched responses', () {
      expect(suggest([attempt('not-published', category: 'unknown')]), isNull);
      expect(suggest([attempt('moved', question: 'old-question')]), isNull);
      expect(suggest([attempt('changed-target', target: 'bed')]), isNull);
      expect(suggest([attempt('invalid-answer', answer: 'buzz')]), isNull);
      expect(
        suggest([attempt('ambiguous')], pairs: [published, published]),
        isNull,
      );
    });

    test('newer correct original suppresses the old incorrect one', () {
      final earlier = attempt('earlier', ageDays: 1);
      final later = attempt('later', answer: 'bad');
      expect(suggest([earlier, later]), isNull);
      expect(suggest([later, earlier]), isNull);
    });
  });
}
