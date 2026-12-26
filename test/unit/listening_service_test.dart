import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/services/listening_service.dart';

void main() {
  SupabaseClient buildMockClient(
    Future<Object> Function(http.Request request) handler,
  ) {
    return SupabaseClient(
      'https://listening-test.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((req) async {
        try {
          final result = await handler(req);
          return http.Response(
            jsonEncode(result),
            200,
            request: req,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        } on http.Response catch (resp) {
          return resp;
        }
      }),
    );
  }

  group('approved IPA recommendation catalog', () {
    final question = <String, Object>{
      'id': 'question-1',
      'category_id': 'pair-1',
      'word_a': 'bad',
      'ipa_a': '/bæd/',
      'word_b': 'bed',
      'ipa_b': '/bed/',
      'target_word': 'bad',
      'review_status': 'approved',
    };
    final row = <String, Object>{
      'id': 'pair-1',
      'sound_pair_title': '/æ/ – /e/',
      'total_questions': 1,
      'review_status': 'approved',
      'ipa_questions': [question],
    };

    test('requires both approval filters and does not cache a revoked pair',
        () async {
      var requests = 0;
      final client = buildMockClient((request) async {
        expect(request.url.path, endsWith('/ipa_categories'));
        expect(request.url.queryParameters['id'], 'eq.pair-1');
        expect(request.url.queryParameters['review_status'], 'eq.approved');
        expect(request.url.queryParameters['ipa_questions.review_status'],
            'eq.approved');
        return ++requests == 1 ? [row] : [];
      });
      final service = ListeningService(client: client);
      final first = await service.fetchApprovedIpaReviewPair('pair-1');
      expect(first?.id, 'pair-1');
      expect(first?.questions.single.id, 'question-1');
      expect(await service.fetchApprovedIpaReviewPair('pair-1'), isNull);
      expect(requests, 2);
    });

    test('rejects pending, partial, ambiguous or inconsistent responses',
        () async {
      final rejected = [
        [{...row, 'review_status': 'pending', 'catalog_access': 'reference'}],
        [{...row, 'total_questions': 2}],
        [{...row, 'id': 'other-pair'}],
        [row, row],
        [
          {
            ...row,
            'ipa_questions': [
              {...question, 'review_status': 'pending'}
            ],
          }
        ],
        [
          {
            ...row,
            'ipa_questions': [
              {...question, 'category_id': 'other-pair'}
            ],
          }
        ],
      ];
      for (final response in rejected) {
        final client = buildMockClient((_) async => response);
        final service = ListeningService(client: client);
        expect(await service.fetchApprovedIpaReviewPair('pair-1'), isNull);
      }
    });

    test('missing approval column fails closed with no reference fallback',
        () async {
      var requests = 0;
      final client = buildMockClient((request) async {
        requests++;
        throw http.Response(
          '{"message":"column review_status does not exist","code":"42703"}',
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = ListeningService(client: client);
      expect(await service.fetchApprovedIpaReviewPair('pair-1'), isNull);
      expect(requests, 1);
    });
  });


  group('catalog part metadata', () {
    const tests = ['cam17_test2', 'cam17_test4'];
    test('reads only selected book part identities once; missing stays unknown', () async {
      var requests = 0;
      final service = ListeningService(client: buildMockClient((req) async {
        requests++;
        expect(req.url.path, endsWith('/listening_sections'));
        expect(req.url.queryParameters['select'], 'test_id,part_number');
        expect(req.url.queryParameters['test_id'], contains('cam17_test2'));
        expect(req.url.queryParameters['test_id'], contains('cam17_test4'));
        expect(req.url.queryParameters['limit'], '9');
        return [
          {'test_id': 'cam17_test2', 'part_number': 2},
          {'test_id': 'cam17_test2', 'part_number': 1},
        ];
      }));
      expect(await service.fetchCatalogParts(tests), {'cam17_test2': [1, 2]});
      expect(requests, 1);
      expect(await service.fetchCatalogParts(['duplicate', 'duplicate']), isEmpty);
      expect(await service.fetchCatalogParts(['']), isEmpty);
      expect(requests, 1);
    });

    test('bad duplicate/number affects only that test, not valid siblings', () async {
      final service = ListeningService(client: buildMockClient((_) async => [
        {'test_id': 'cam17_test2', 'part_number': 1},
        {'test_id': 'cam17_test2', 'part_number': 1},
        {'test_id': 'cam17_test2', 'part_number': 9},
        {'test_id': 'cam17_test4', 'part_number': 3},
      ]));
      expect(await service.fetchCatalogParts(tests), {'cam17_test4': [3]});
    });

    test('foreign identities, unexpected projection, oversized response or error fail closed', () async {
      for (final response in [
        [
          {'test_id': 'foreign', 'part_number': 1},
          {'test_id': 'cam17_test2', 'part_number': 1},
        ],
        [
          {'test_id': 'cam17_test2', 'part_number': 1, 'unexpected': true},
        ],
        [
          for (var n = 0; n < 9; n++)
            {'test_id': 'cam17_test2', 'part_number': 1},
        ],
      ]) {
        final service = ListeningService(client: buildMockClient((_) async => response));
        expect(await service.fetchCatalogParts(tests), isEmpty);
      }
      final service = ListeningService(client: buildMockClient((req) async {
        throw http.Response('{"message":"unavailable"}', 503, request: req);
      }));
      expect(await service.fetchCatalogParts(tests), isEmpty);
    });
  });

  test('paginates listening tests and loads sections and questions on demand',
      () async {
    var testRequests = 0;
    final testsRows = [
      {
        'id': 'cam10_test1',
        'title': 'Cambridge 10 Test 1',
        'subtitle': 'Part 1 - 4',
        'book_series': 10,
        'band_target': 'Band 6.0 - 7.5',
        'duration_minutes': 30,
        'total_questions': 2,
        'is_published': true,
      },
      {
        'id': 'cam10_test2',
        'title': 'Cambridge 10 Test 2',
        'subtitle': 'Part 1 - 4',
        'book_series': 10,
        'band_target': 'Band 6.0 - 7.5',
        'duration_minutes': 30,
        'total_questions': 1,
        'is_published': true,
      },
      {
        'id': 'cam20_test1',
        'title': 'Cambridge 20 Test 1',
        'subtitle': 'Part 1 - 4',
        'book_series': 20,
        'band_target': 'Band 6.5 - 8.0',
        'duration_minutes': 30,
        'total_questions': 1,
        'is_published': true,
      },
    ];

    final client = buildMockClient((req) async {
      final offset = int.parse(req.url.queryParameters['offset'] ?? '0');
      final limit = int.parse(req.url.queryParameters['limit'] ?? '10');
      if (req.url.path.endsWith('/listening_tests')) {
        testRequests++;
        return testsRows.skip(offset).take(limit).toList();
      }
      if (req.url.path.endsWith('/listening_sections')) {
        expect(req.url.queryParameters['select'],
            isNot(contains('full_transcript')));
        return [
          {
            'id': 'cam10_test1_part1',
            'test_id': 'cam10_test1',
            'part_number': 1,
            'section_title': 'Part 1',
            'section_instruction': 'ONE WORD ONLY',
            'audio_url': 'https://cdn.example.com/cam10_t1_p1.mp3',
            'full_transcript': 'Hello Miller.',
          }
        ].skip(offset).take(limit).toList();
      }
      if (req.url.path.endsWith('/listening_questions')) {
        final select = req.url.queryParameters['select']!;
        for (final key in [
          'correct_answer',
          'alternative_answers',
          'explanation',
          'transcript_evidence'
        ]) {
          expect(select, isNot(contains(key)));
        }
        return [
          {
            'id': 'cam10_test1_part1_q1',
            'section_id': 'cam10_test1_part1',
            'question_number': 1,
            'question_type': 'gapFill',
            'question_text': 'Customer name: [1]',
            'options': null,
            'correct_answer': 'Miller',
            'alternative_answers': ['miller'],
            'explanation': 'Name given.',
            'audio_timestamp_seconds': 12,
            'transcript_evidence': 'Hello Miller.',
          },
          {
            'id': 'cam10_test1_part1_q2',
            'section_id': 'cam10_test1_part1',
            'question_number': 2,
            'question_type': 'matching',
            'question_text': 'Match region: Asia',
            'options': ['A. forts', 'B. animals'],
            'correct_answer': 'B',
            'alternative_answers': ['animals'],
            'explanation': 'Local animals.',
            'audio_timestamp_seconds': 24,
            'transcript_evidence': 'models of animals.',
          },
        ].skip(offset).take(limit).toList();
      }
      return [];
    });

    final service = ListeningService(client: client, pageSize: 2);
    final tests = await service.fetchTests();
    expect(tests.length, 3);
    expect(testRequests, 2); // 2 + 1 across two pages
    expect(tests.first.bookSeries, 10);
    expect(tests.first.totalQuestions, 2);
    expect(tests.first.sections, isEmpty);

    // Cached second call makes zero extra HTTP requests
    await service.fetchTests();
    expect(testRequests, 2);

    final detail = await service.fetchTestDetail(tests.first);
    expect(detail.sections.length, 1);
    expect(detail.sections.first.questions.length, 2);
    expect(detail.sections.first.questions[1].type, QuestionType.matching);
    expect(detail.sections.first.questions[0].correctAnswer, isEmpty);
    expect(detail.sections.first.fullTranscript, isEmpty);
  });

  test('paginates dictation exercises, lazy sentences, and IPA pairs',
      () async {
    final client = buildMockClient((req) async {
      final offset = int.parse(req.url.queryParameters['offset'] ?? '0');
      final limit = int.parse(req.url.queryParameters['limit'] ?? '10');
      if (req.url.path.endsWith('/dictation_exercises')) {
        return [
          {
            'id': 'dict_01',
            'title': 'IELTS: Robots',
            'band_level': 'Band 6.5 - 7.5',
            'source_topic': 'Technology',
            'category': 'ielts_speaking',
            'description': 'Robots practice',
            'duration_minutes': 3,
            'total_sentences': 2,
            'difficulty_tier': 'Dễ',
          },
        ].skip(offset).take(limit).toList();
      }
      if (req.url.path.endsWith('/dictation_sentences')) {
        return [
          {'sentence_number': 1, 'target_text': 'First study sentence.'},
          {'sentence_number': 2, 'target_text': 'Second study sentence.'},
        ].skip(offset).take(limit).toList();
      }
      if (req.url.path.endsWith('/ipa_categories')) {
        return [
          {
            'id': 'pair_01',
            'sound_pair_title': '/iː/ - /ɪ/',
            'word_pair_label': 'sheep / ship',
            'sound_type': 'vowel',
            'description': 'Long vs short i',
            'total_questions': 1,
          },
        ].skip(offset).take(limit).toList();
      }
      if (req.url.path.endsWith('/ipa_questions')) {
        return [
          {
            'id': 'pair_01_q1',
            'category_id': 'pair_01',
            'word_a': 'sheep',
            'ipa_a': '/ʃiːp/',
            'meaning_a': 'con cừu',
            'word_b': 'ship',
            'ipa_b': '/ʃɪp/',
            'meaning_b': 'con tàu',
            'target_word': 'sheep',
            'example_sentence': 'Look at that white sheep.',
          },
        ].skip(offset).take(limit).toList();
      }
      return [];
    });

    final service = ListeningService(client: client, pageSize: 1);
    final dictList = await service.fetchDictationExercises();
    expect(dictList.length, 1);
    expect(dictList.first.totalSentences, 2);
    expect(dictList.first.difficultyTier, 'Dễ');

    final dictation = await service.fetchDictationDetail(dictList.first);
    expect(dictation.sentences.length, 2);
    expect(dictation.sentences.first.targetText, 'First study sentence.');

    final ipa = await service.fetchIpaCategories();
    expect(ipa.length, 1);
    expect(ipa.first.soundType, IpaSoundType.vowel);
    expect(ipa.first.questions.length, 1);
    expect(ipa.first.questions.first.isTargetWordA(), isTrue);
  });

  test('rejects empty server test sections without silent fallback', () async {
    final client = buildMockClient((req) async => []);
    final service = ListeningService(client: client);
    const summary = ListeningTest(
      id: 'missing_test',
      title: 'Missing',
      subtitle: '',
      bandTarget: 'Band 6.0',
      durationMinutes: 30,
      sections: [],
    );
    await expectLater(
      service.fetchTestDetail(summary),
      throwsA(isA<FormatException>()),
    );
  });
}
