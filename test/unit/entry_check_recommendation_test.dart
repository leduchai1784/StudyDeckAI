import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';

EntryCheckState completed({Set<String> wrong = const {}}) {
  final form = EntryCheckForms.ten;
  return EntryCheckState(
      formId: form.id,
      status: EntryCheckStatus.completed,
      currentIndex: form.questions.length - 1,
      answers: {
        for (final q in form.questions)
          q.id: wrong.contains(q.id)
              ? q.choices.firstWhere((c) => c.id != q.correctChoiceId).id
              : q.correctChoiceId
      });
}

Map<String, dynamic> grammar(String id, String title,
        {int minutes = 15, List<String> subtopics = const []}) =>
    {
      'id': id,
      'title': title,
      'durationMinutes': minutes,
      'subtopics': [
        for (final title in subtopics) {'title': title}
      ],
    };

const fallback = FirstLessonSuggestion(
    id: 'catalog-reading-1',
    title: 'A real reading fixture',
    route: '/reading');

void main() {
  test('wrong q6 opens actual grammar lesson at past-simple subtopic',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (kind) async => kind == 'grammar'
            ? [
                grammar('grammar-a2', 'Grammar A2', subtopics: [
                  'Present simple',
                  'Past simple',
                  'Future forms'
                ])
              ]
            : [],
        firstLesson: FirstLessonService(load: (_) async => null));
    final result = await recommender.suggest(completed(wrong: {'q6'}));
    expect(result!.lesson.id, 'grammar-a2');
    expect(result.lesson.route, '/grammar/lesson');
    expect(result.lesson.title, 'Past simple');
    expect(result.lesson.extra,
        {'lessonId': 'grammar-a2', 'initialSubtopicIndex': 1});
    expect(result.reason, contains('câu 6'));
    expect(result.reason, contains('Past simple'));
  });

  test('a matching wrong topic in chosen priority precedes earlier wrong topic',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (kind) async => kind == 'grammar'
            ? [
                grammar('grammar-a2', 'Grammar A2', subtopics: ['Quá khứ đơn'])
              ]
            : [
                {
                  'id': 'everyday-words',
                  'title': 'Everyday objects',
                  'words': [
                    {'title': 'umbrella', 'review_status': 'approved'}
                  ]
                }
              ],
        firstLesson: FirstLessonService(load: (_) async => null));
    final grammarResult = await recommender.suggest(
        completed(wrong: {'q1', 'q6'}),
        priority: PracticePriority.grammar);
    expect(grammarResult!.lesson.id, 'grammar-a2');
    final vocabularyResult = await recommender.suggest(
        completed(wrong: {'q1', 'q6'}),
        priority: PracticePriority.vocabulary);
    expect(vocabularyResult!.lesson.id, 'everyday-words');
    expect(vocabularyResult.lesson.route, '/ielts-topic');
  });

  test('missing matching topic returns genuine setup fallback without q6 claim',
      () async {
    final seen = <PracticePriority>[];
    final recommender = EntryCheckRecommender(
        catalog: (_) async => [grammar('grammar-a1', 'Present simple')],
        firstLesson: FirstLessonService(load: (priority) async {
          seen.add(priority);
          return fallback;
        }));
    final result = await recommender.suggest(completed(wrong: {'q6'}),
        priority: PracticePriority.reading);
    expect(result!.lesson, same(fallback));
    expect(seen, [PracticePriority.reading]);
    expect(result.reason, contains('học liệu hiện có'));
    expect(result.reason, isNot(contains('câu 6')));
  });

  test('empty catalogs and absent fallback return null rather than fake lesson',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => null));
    expect(
        await recommender.suggest(completed(wrong: {'q6'}),
            priority: PracticePriority.grammar),
        isNull);
  });

  test('offline matching catalog can still use existing setup fallback',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (_) async => throw StateError('offline fixture'),
        firstLesson: FirstLessonService(load: (_) async => fallback));
    final result = await recommender.suggest(completed(wrong: {'q6'}),
        priority: PracticePriority.grammar);
    expect(result!.lesson, same(fallback));
    expect(result.reason, contains('học liệu hiện có'));
  });

  test('all correct uses setup fallback without inventing a weak topic',
      () async {
    var calls = 0;
    final seen = <PracticePriority>[];
    final recommender = EntryCheckRecommender(catalog: (_) async {
      calls++;
      return [];
    }, firstLesson: FirstLessonService(load: (priority) async {
      seen.add(priority);
      return fallback;
    }));
    final result = await recommender.suggest(completed(),
        priority: PracticePriority.reading);
    expect(result!.lesson, same(fallback));
    expect(result.reason, contains('đúng toàn bộ'));
    expect(seen, [PracticePriority.reading]);
    expect(calls, 0);
  });

  test('half wrong uses setup fallback instead of narrow diagnosis', () async {
    var calls = 0;
    final recommender = EntryCheckRecommender(
        catalog: (_) async {
          calls++;
          return [grammar('past-simple', 'Past simple')];
        },
        firstLesson: FirstLessonService(load: (_) async => fallback));
    final result = await recommender.suggest(
        completed(wrong: {'q1', 'q2', 'q3', 'q4', 'q6'}),
        priority: PracticePriority.reading);
    expect(result!.lesson, same(fallback));
    expect(result.reason, contains('chưa đủ'));
    expect(calls, 0);
  });

  test('grammar setup chooses actual duration metadata nearest available time',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (_) async => [
              grammar('long', 'Long topic', minutes: 35),
              grammar('short', 'Short topic', minutes: 5),
              grammar('medium', 'Medium topic', minutes: 15),
            ],
        firstLesson: FirstLessonService(load: (_) async => null));
    final short = await recommender.suggest(completed(),
        priority: PracticePriority.grammar, studyMinutes: 5);
    final long = await recommender.suggest(completed(),
        priority: PracticePriority.grammar, studyMinutes: 30);
    expect(short!.lesson.id, 'short');
    expect(long!.lesson.id, 'long');
    expect(
        short.lesson.extra, {'lessonId': 'short', 'initialSubtopicIndex': 0});
    expect(short.reason, contains('thiết lập'));
  });

  test('deferred attempt never diagnoses partial answers as weaknesses',
      () async {
    final seen = <PracticePriority>[];
    final recommender = EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (priority) async {
          seen.add(priority);
          return fallback;
        }));
    final result = await recommender.suggest(
        EntryCheckState(
            formId: EntryCheckForms.ten.id,
            status: EntryCheckStatus.deferred,
            answers: {'q6': 'a'}),
        priority: PracticePriority.reading);
    expect(result!.lesson, same(fallback));
    expect(result.reason, contains('chưa làm'));
    expect(seen, [PracticePriority.reading]);
  });

  test('pending vocabulary content cannot become a matched recommendation',
      () async {
    final recommender = EntryCheckRecommender(
        catalog: (_) async => [
              {
                'id': 'pending-words',
                'title': 'Pending',
                'words': [
                  {'title': 'umbrella', 'review_status': 'pending_review'}
                ]
              },
              {
                'id': 'preview-words',
                'title': 'Preview',
                'catalog_preview': true,
                'words': [
                  {'title': 'umbrella'}
                ]
              },
            ],
        firstLesson: FirstLessonService(load: (_) async => null));
    expect(
        await recommender.suggest(completed(wrong: {'q1'}),
            priority: PracticePriority.vocabulary),
        isNull);
  });
}
