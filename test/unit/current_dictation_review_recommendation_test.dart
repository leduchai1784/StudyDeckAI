import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_practice_evidence.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/current_dictation_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';

const _exerciseId = 'dictation-source-fixture';
final _rows = <Map<String, Object?>>[
  {
    'id': 101, 'exercise_id': _exerciseId, 'sentence_number': 1,
    'target_text': 'First study sentence.', 'time_start': null, 'time_end': null,
  },
  {
    'id': 102, 'exercise_id': _exerciseId, 'sentence_number': 2,
    'target_text': 'Second study sentence.', 'time_start': 0, 'time_end': 3,
  },
];

DictationExercise _detail({List<Map<String, Object?>>? rows}) =>
    DictationExercise.fromJson({
      'id': _exerciseId,
      'title': 'Synthetic source fixture',
      'total_sentences': 2,
      'sentences': [
        for (final row in rows ?? _rows)
          {
            ...row,
            if (row['sentence_number'] == 1)
              'audio_url': 'https://recording.invalid/opaque-recording',
          },
      ],
    });

Future<DictationTextSnapshot> _snapshot({List<Map<String, Object?>>? rows,
    UserLease? lease}) async {
  final client = SupabaseClient(
    'https://snapshot.invalid', 'public-fixture',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final values = request.url.path.endsWith('/dictation_exercises')
          ? [{'id': _exerciseId, 'total_sentences': 2}]
          : rows ?? _rows;
      return http.Response(jsonEncode(values), 200, request: request, headers: {
        'content-type': 'application/json',
        'content-range': '0-${values.length - 1}/${values.length}',
      });
    }),
  );
  addTearDown(client.dispose);
  return ListeningService(client: client).fetchCurrentDictationTextSnapshot(
      _exerciseId, lease ?? UserScope.instance.capture());
}

void _begin(DictationPracticeEvidence evidence, int index, int generation,
    {bool systemTts = true}) {
  evidence.beginPlayback(index, generation, systemTts: systemTts);
}

void _complete(DictationPracticeEvidence evidence, int index, int generation,
    {bool acknowledged = true}) {
  evidence.confirmSystemTtsCompletion(index, generation,
      confirmedByPlugin: acknowledged);
}

bool _check(DictationPracticeEvidence evidence, int index, String answer,
    {bool selectedSystemTts = true}) {
  return evidence.checked(index, answer, selectedSystemTts: selectedSystemTts);
}

DictationPracticeEvidence _qualifiedEvidence() {
  final evidence = DictationPracticeEvidence();
  _begin(evidence, 0, 1);
  _complete(evidence, 0, 1);
  expect(_check(evidence, 0, 'wrong response'), isTrue);
  _begin(evidence, 1, 2);
  _complete(evidence, 1, 2);
  expect(_check(evidence, 1, 'Second study sentence.'), isTrue);
  return evidence;
}


final _now = DateTime.utc(2026, 12, 29);
Future<DictationPracticeScore> _saved(DictationScoreRepository repo,
    {String id = 'attempt-current', DateTime? at, bool companion = true,
      bool clean = false}) async {
  final evidence = clean ? DictationPracticeEvidence() : _qualifiedEvidence();
  if (clean) {
    for (var i = 0; i < 2; i++) {
      _begin(evidence, i, i + 1);
      _complete(evidence, i, i + 1);
      _check(evidence, i, _detail().sentences[i].targetText);
    }
  }
  final computed = DictationPracticeScore.fromEvidence(_detail(), evidence)!;
  final score = DictationPracticeScore(
    attemptId: id, exerciseId: computed.exerciseId,
    exactCount: computed.exactCount, checkedCount: computed.checkedCount,
    totalCount: computed.totalCount, wordMatchRatio: computed.wordMatchRatio,
    contentFingerprint: computed.contentFingerprint,
    completedAt: at ?? _now.subtract(const Duration(hours: 1)),
  );
  await repo.record(score);
  if (companion) {
    expect(await repo.recordSystemTtsEvidence(
      score, _detail(), evidence, await _snapshot()), isTrue);
  }
  return score;
}

ListeningService _source({List<Map<String, Object?>>? rows}) {
  final client = SupabaseClient(
    'https://snapshot.invalid', 'public-fixture',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final header = request.url.path.endsWith('/dictation_exercises');
      final selected = request.url.queryParameters['select'];
      final values = header
          ? [if (selected == 'id,total_sentences')
              {'id': _exerciseId, 'total_sentences': 2}
            else
              {'id': _exerciseId, 'title': 'Synthetic source fixture', 'total_sentences': 2,
              'band_level': null, 'source_topic': null, 'category': null,
              'description': null, 'duration_minutes': null, 'difficulty_tier': null}]
          : rows ?? _rows;
      return http.Response(jsonEncode(values), 200, request: request, headers: {
        'content-type': 'application/json',
        'content-range': '0-${values.length - 1}/${values.length}',
      });
    }),
  );
  addTearDown(client.dispose);
  return ListeningService(client: client);
}

PracticeReviewDeadline _deadline() =>
    PracticeReviewDeadline(const Duration(seconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-review-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('current paired wrong attempt is candidate and opens exact source route', () async {
    final repo = DictationScoreRepository();
    final score = await _saved(repo);
    final review = CurrentDictationReviewRecommendation(
      repository: repo, source: _source(), now: () => _now);
    final candidate = await review.readCandidate(_deadline(), _now);
    expect(candidate?.attemptId, score.attemptId);
    final suggestion = await review.resolve(candidate!, _deadline());
    expect(suggestion?.lesson.id, _exerciseId);
    expect(suggestion?.lesson.route, '/dictation/practice');
    expect(suggestion?.lesson.extra, isNotNull);
    expect(suggestion?.reason, contains('1/2'));
  });

  for (final scenario in ['later clean', 'later unpaired', 'same time conflict']) {
    test('$scenario supersedes earlier qualified wrong attempt', () async {
      final repo = DictationScoreRepository();
      final first = await _saved(repo);
      await _saved(repo, id: 'subsequent',
        clean: scenario == 'later clean',
        companion: scenario == 'later clean',
        at: scenario == 'same time conflict' ? first.completedAt : _now);
      final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(), now: () => _now);
      expect(await review.readCandidate(_deadline(), _now), isNull);
    });
  }

  test('older than 14 days and future attempts cannot supply candidate', () async {
    final repo = DictationScoreRepository();
    await _saved(repo, at: _now.subtract(const Duration(days: 15)));
    final review = CurrentDictationReviewRecommendation(
      repository: repo, source: _source(), now: () => _now);
    expect(await review.readCandidate(_deadline(), _now), isNull);
    await _saved(repo, id: 'future', at: _now.add(const Duration(hours: 1)));
    expect(await review.readCandidate(_deadline(), _now), isNull);
  });

  test('source changed after first read must reject candidate resolution', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final changed = [
      {..._rows.first, 'target_text': 'Revised first source sentence.'},
      _rows.last,
    ];
    final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(rows: changed), now: () => _now);
    final candidate = await review.readCandidate(_deadline(), _now);
    expect(candidate, isNotNull);
    expect(await review.resolve(candidate!, _deadline()), isNull);
  });

  test('stale A to B to A owner cannot resolve retained evidence', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final review = CurrentDictationReviewRecommendation(
      repository: repo, source: _source(), now: () => _now);
    final candidate = await review.readCandidate(_deadline(), _now);
    expect(candidate, isNotNull);
    UserScope.instance.selectForTesting('another-owner');
    UserScope.instance.selectForTesting('dictation-review-owner');
    expect(await review.resolve(candidate!, _deadline()), isNull);
  });
}
