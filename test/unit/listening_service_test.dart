import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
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
          if (result is http.Response) return result;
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

  group('current Dictation system-TTS text source snapshot', () {
    const exerciseId = 'dict-current';
    const summary = <String, Object>{
      'id': exerciseId, 'total_sentences': 2,
    };
    final rows = <Map<String, Object?>>[
      {
        'id': 101, 'exercise_id': exerciseId, 'sentence_number': 1,
        'target_text': 'First study sentence.', 'time_start': null, 'time_end': null,
      },
      {
        'id': 102, 'exercise_id': exerciseId, 'sentence_number': 2,
        'target_text': 'Second study sentence.', 'time_start': 0, 'time_end': 3.5,
      },
    ];
    http.Response result(http.Request request, List<Object> values, {int? count}) =>
        http.Response(jsonEncode(values), 200, request: request, headers: {
          'content-type': 'application/json',
          'content-range': values.isEmpty
              ? '*/${count ?? 0}' : '0-${values.length - 1}/${count ?? values.length}',
        });
    UserScope owner() {
      final scope = UserScope.forTesting()..selectForTesting('dictation-owner');
      addTearDown(scope.dispose);
      return scope;
    }
    DictationExercise detail(List<Map<String, Object?>> values) =>
        DictationExercise.fromJson({
          ...summary,
          'title': 'Fixture practice',
          'sentences': values,
        });

    test('fresh exact source rows, private immutable binding, target/ID revision',
        () async {
      var metadataCalls = 0;
      var textCalls = 0;
      var current = rows;
      final service = ListeningService(client: buildMockClient((request) async {
        expect(request.headers['prefer'], contains('count=exact'));
        if (request.url.path.endsWith('/dictation_exercises')) {
          metadataCalls++;
          expect(request.url.queryParameters['id'], 'eq.$exerciseId');
          expect(request.url.queryParameters['select'], 'id,total_sentences');
          expect(request.url.queryParameters['limit'], '2');
          return result(request, [summary]);
        }
        expect(request.url.path, endsWith('/dictation_sentences'));
        textCalls++;
        expect(request.url.queryParameters['exercise_id'], 'eq.$exerciseId');
        expect(request.url.queryParameters['select'],
            'id,exercise_id,sentence_number,target_text,time_start,time_end');
        expect(request.url.queryParameters['limit'], '3');
        expect(request.url.queryParameters['order'], contains('sentence_number.asc'));
        expect(request.url.queryParameters['order'], contains('id.asc'));
        return result(request, current);
      }));
      final lease = owner().capture();
      final dynamic api = service;
      final dynamic first = await api.fetchCurrentDictationTextSnapshot(exerciseId, lease);
      expect(first.exerciseId, exerciseId);
      expect(first.rowIds, [101, 102]);
      expect(first.fingerprint, matches(RegExp(r'^[a-f0-9]{64}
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
)));
      expect(identical(first.lease, lease), isTrue);
      expect(first.matchesExercise(detail(rows)), isTrue);
      expect(() => first.rowIds.add(103), throwsUnsupportedError);

      current = [{...rows.first, 'id': 201}, rows.last];
      final dynamic changedId = await api.fetchCurrentDictationTextSnapshot(exerciseId, lease);
      expect(changedId.fingerprint, isNot(first.fingerprint));
      expect(changedId.matchesExercise(detail(rows)), isFalse);
      expect(changedId.matchesExercise(detail(current)), isTrue);
      current = [rows.first, {...rows.last, 'target_text': 'Changed source sentence.'}];
      final dynamic changedText = await api.fetchCurrentDictationTextSnapshot(exerciseId, lease);
      expect(changedText.fingerprint, isNot(first.fingerprint));
      expect(changedText.matchesExercise(detail(rows)), isFalse);
      expect(metadataCalls, 3);
      expect(textCalls, 3);
      // A stale owner cannot use the prior binding, even after re-login.
      lease.scope.selectForTesting('other');
      lease.scope.selectForTesting('dictation-owner');
      expect(changedText.matchesExercise(detail(current)), isFalse);
    });

    test('rejects malformed/absent metadata before requesting sentence text', () async {
      for (final response in <List<Object>>[
        [],
        [summary, summary],
        [{...summary, 'id': 'other-exercise'}],
        [{...summary, 'total_sentences': 0}],
        [{...summary, 'total_sentences': 501}],
        [{...summary, 'total_sentences': 2.5}],
        [{...summary, 'unexpected': true}],
      ]) {
        var requests = 0;
        final service = ListeningService(client: buildMockClient((request) async {
          requests++;
          expect(request.url.path, endsWith('/dictation_exercises'));
          return result(request, response);
        }));
        final dynamic api = service;
        await expectLater(
          api.fetchCurrentDictationTextSnapshot(exerciseId, owner().capture()),
          throwsA(isA<FormatException>()),
        );
        expect(requests, 1);
      }
    });

    test('rejects incomplete/foreign/reordered/duplicate or malformed exact rows',
        () async {
      for (final response in <List<Object>>[
        [rows.first],
        [...rows, {...rows.last, 'id': 103, 'sentence_number': 3}],
        [rows.last, rows.first],
        [rows.first, {...rows.last, 'id': 101}],
        [rows.first, {...rows.last, 'id': 0}],
        [rows.first, {...rows.last, 'id': 9007199254740992}],
        [rows.first, {...rows.last, 'sentence_number': 1}],
        [rows.first, {...rows.last, 'exercise_id': 'other-exercise'}],
        [rows.first, {...rows.last, 'target_text': '...'}],
        [rows.first, {...rows.last, 'time_start': -1}],
        [rows.first, {...rows.last, 'time_start': 4}],
        [rows.first, {...rows.last, 'audio_url': 'not requested'}],
      ]) {
        final service = ListeningService(client: buildMockClient((request) async =>
            request.url.path.endsWith('/dictation_exercises')
                ? result(request, [summary]) : result(request, response)));
        final dynamic api = service;
        await expectLater(
          api.fetchCurrentDictationTextSnapshot(exerciseId, owner().capture()),
          throwsA(isA<FormatException>()),
        );
      }
    });

    test('rejects server count mismatch even if two visible rows look complete',
        () async {
      final service = ListeningService(client: buildMockClient((request) async =>
          request.url.path.endsWith('/dictation_exercises')
              ? result(request, [summary]) : result(request, rows, count: 3)));
      final dynamic api = service;
      await expectLater(
        api.fetchCurrentDictationTextSnapshot(exerciseId, owner().capture()),
        throwsA(isA<FormatException>()),
      );
    });

    for (final duringText in [false, true]) {
      test('stale A→B→A source request cannot return snapshot (text=$duringText)',
          () async {
        final entered = Completer<void>();
        final release = Completer<void>();
        var requests = 0;
        final scope = owner();
        final lease = scope.capture();
        final service = ListeningService(client: buildMockClient((request) async {
          requests++;
          final metadata = request.url.path.endsWith('/dictation_exercises');
          if (metadata != duringText) {
            entered.complete();
            await release.future;
          }
          return result(request, metadata ? [summary] : rows);
        }));
        final dynamic api = service;
        final pending = api.fetchCurrentDictationTextSnapshot(exerciseId, lease);
        final failure = expectLater(pending, throwsA(isA<UserScopeException>()));
        await entered.future;
        scope.selectForTesting('other');
        scope.selectForTesting('dictation-owner');
        release.complete();
        await failure;
        expect(requests, duringText ? 2 : 1);
      });
    }

    test('guest or empty ID does not query current receipt source', () async {
      var requests = 0;
      final service = ListeningService(client: buildMockClient((request) async {
        requests++;
        return result(request, [summary]);
      }));
      final scope = owner();
      final dynamic api = service;
      await expectLater(
        api.fetchCurrentDictationTextSnapshot(' ', scope.capture()),
        throwsA(isA<FormatException>()),
      );
      scope.selectForTesting(null);
      await expectLater(
        api.fetchCurrentDictationTextSnapshot(exerciseId, scope.capture()),
        throwsA(isA<UserScopeException>()),
      );
      expect(requests, 0);
    });
  });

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
