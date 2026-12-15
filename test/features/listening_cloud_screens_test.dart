import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  tearDown(() {
    ListeningService.overrideForTesting = null;
  });

  ListeningService buildFixtureService({bool fail = false}) {
    final client = SupabaseClient(
      'https://listening-ui-fixture.invalid',
      'public-fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((req) async {
        if (fail) {
          return http.Response('{"message":"unavailable"}', 503, request: req);
        }
        Object body = const [];
        if (req.url.path.endsWith('/listening_tests')) {
          body = [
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
          ];
        } else if (req.url.path.endsWith('/listening_sections')) {
          body = [
            {
              'id': 'cam10_test1_part1',
              'test_id': 'cam10_test1',
              'part_number': 1,
              'section_title': 'Part 1: Booking',
              'section_instruction': 'Write ONE WORD',
              'audio_url': null,
              'full_transcript': 'Customer name is Miller.',
            },
          ];
        } else if (req.url.path.endsWith('/listening_questions')) {
          body = [
            {
              'id': 'cam10_test1_part1_q1',
              'section_id': 'cam10_test1_part1',
              'question_number': 1,
              'question_type': 'gapFill',
              'question_text': 'Customer Name: [1]',
              'options': null,
              'correct_answer': 'Miller',
              'alternative_answers': ['miller'],
              'explanation': 'Evidence in transcript.',
              'audio_timestamp_seconds': 5,
              'transcript_evidence': 'Customer name is Miller.',
            },
            {
              'id': 'cam10_test1_part1_q2',
              'section_id': 'cam10_test1_part1',
              'question_number': 2,
              'question_type': 'matching',
              'question_text': 'Match feature: Asia',
              'options': ['A. ancient forts', 'B. local animals'],
              'correct_answer': 'B',
              'alternative_answers': [],
              'explanation': 'Local animals.',
              'audio_timestamp_seconds': 15,
              'transcript_evidence': 'models of local animals.',
            },
          ];
        } else if (req.url.path.endsWith('/dictation_exercises')) {
          body = [
            {
              'id': 'dict_ielts_01',
              'title': 'IELTS: Robots & AI',
              'band_level': 'Band 6.5 - 7.5',
              'source_topic': 'Technology',
              'category': 'ielts_speaking',
              'description': 'Robots dictation',
              'duration_minutes': 3,
              'total_sentences': 1,
              'difficulty_tier': 'Dễ',
            },
          ];
        } else if (req.url.path.endsWith('/dictation_sentences')) {
          body = [
            {
              'id': 1,
              'exercise_id': 'dict_ielts_01',
              'sentence_number': 1,
              'target_text': 'Robots assist humans.',
              'hint': 'R_____ a_____ h_____.',
              'translation_vi': 'Robot hỗ trợ con người.',
              'audio_url': null,
              'time_start': null,
              'time_end': null,
            },
          ];
        } else if (req.url.path.endsWith('/ipa_categories')) {
          body = [
            {
              'id': 'ipa_01',
              'sound_pair_title': '/iː/ – /ɪ/',
              'word_pair_label': 'sheep / ship',
              'sound_type': 'vowel',
              'description': 'Vowel contrast',
              'total_questions': 1,
            },
          ];
        } else if (req.url.path.endsWith('/ipa_questions')) {
          body = [
            {
              'id': 'ipa_01_q1',
              'category_id': 'ipa_01',
              'word_a': 'sheep',
              'ipa_a': '/ʃiːp/',
              'meaning_a': 'con cừu',
              'word_b': 'ship',
              'ipa_b': '/ʃɪp/',
              'meaning_b': 'con tàu',
              'target_word': 'sheep',
              'example_sentence': 'White sheep.',
            },
          ];
        }
        return http.Response(
          jsonEncode(body),
          200,
          request: req,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    return ListeningService(client: client);
  }

  testWidgets(
      'ListeningHubScreen loads Cambridge volume and test detail from DB',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService();
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningHubScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
    await tester.tap(find.text('Cambridge IELTS 10'));
    await tester.pumpAndSettle();

    expect(find.text('Cambridge 10 Test 1'), findsOneWidget);
    await tester.tap(find.text('Luyện tập'));
    await tester.pumpAndSettle();

    expect(find.text('Part 1: Booking'), findsOneWidget);
    expect(find.text('Customer Name: [1]'), findsOneWidget);
    expect(find.text('B. local animals'), findsOneWidget);
    expect(find.text('Chưa mở chấm bài'), findsWidgets);
    expect(find.text('Nộp bài & Xem điểm'), findsNothing);
  });

  testWidgets('ListeningHubScreen surfaces DB error and retries cleanly',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService(fail: true);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningHubScreen()),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể tải danh sách bài nghe từ máy chủ.'),
      findsOneWidget,
    );

    ListeningService.overrideForTesting = buildFixtureService(fail: false);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
  });

  testWidgets('DictationLibraryScreen and ListeningIpaScreen load from DB',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService();
    await tester.pumpWidget(
      MaterialApp(
          theme: AppTheme.lightTheme, home: const DictationLibraryScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Robots & AI'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningIpaScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('sheep / ship'), findsOneWidget);
    expect(find.text('Nguyên âm (1 cặp)'), findsOneWidget);
  });
}
