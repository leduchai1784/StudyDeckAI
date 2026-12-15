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
    expect(detail.sections.first.questions[0].checkAnswer('miller'), isTrue);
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
          {
            'id': 10,
            'exercise_id': 'dict_01',
            'sentence_number': 1,
            'target_text': 'Good morning everyone.',
            'hint': '',
            'translation_vi': 'Chào buổi sáng mọi người.',
            'audio_url': null,
            'time_start': 0.5,
            'time_end': 2.5,
          },
          {
            'id': 11,
            'exercise_id': 'dict_01',
            'sentence_number': 2,
            'target_text': 'Robots assist humans.',
            'hint': 'R_____ a_____ h_____.',
            'translation_vi': 'Robot hỗ trợ con người.',
            'audio_url': null,
            'time_start': null,
            'time_end': null,
          },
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

    final dictDetail = await service.fetchDictationDetail(dictList.first);
    expect(dictDetail.sentences.length, 2);
    expect(dictDetail.sentences.first.effectiveHint, 'G___ m______ e________');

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
