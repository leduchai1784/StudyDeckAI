import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';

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
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';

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
      bool clean = false, DictationTextSnapshot? snapshot}) async {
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
      score, _detail(), evidence, snapshot ?? await _snapshot()), isTrue);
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
  test('existing shared review ranking accepts exact current Dictation only', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(), now: () => _now);
    final aggregator = VocabularyReviewRecommendation(
        decks: {}, now: () => _now, readHistory: (_) async => []);
    expect(await aggregator.suggest({}), isNull);
    final result = await aggregator.suggest({}, currentDictation: review);
    expect(result?.lesson.id, _exerciseId);
    expect(isHomeCloudLesson(result?.lesson), isTrue);
    final launch = result!.lesson.extra as CurrentDictationReviewLaunch;
    expect(launch.preparedExercise, isNull);
    expect(await launch.revalidate(), isTrue);
    expect(launch.preparedExercise?.id, _exerciseId);
    expect(launch.preparedExercise?.sentences.map((s) => s.sourceRowId),
        [101, 102]);
    expect(launch.preparedExercise?.sentences.first.targetText,
        _rows.first['target_text']);
  });

  test('new ordinary attempt after display rejects tap and clears material', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(), now: () => _now);
    final candidate = (await review.readCandidate(_deadline(), _now))!;
    final suggestion = (await review.resolve(candidate, _deadline()))!;
    final launch = suggestion.lesson.extra as CurrentDictationReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    expect(launch.preparedExercise, isNotNull);
    await _saved(repo, id: 'newer', at: _now, companion: false);
    expect(await launch.revalidate(), isFalse);
    expect(launch.preparedExercise, isNull);
  });

  test('changed source after display and owner epoch reject tap', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final rows = _rows.map((row) => {...row}).toList();
    final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(rows: rows), now: () => _now);
    final candidate = (await review.readCandidate(_deadline(), _now))!;
    final suggestion = (await review.resolve(candidate, _deadline()))!;
    final launch = suggestion.lesson.extra as CurrentDictationReviewLaunch;
    rows[0]['target_text'] = 'New server text.';
    expect(await launch.revalidate(), isFalse);
    expect(launch.preparedExercise, isNull);
    rows[0]['target_text'] = _rows.first['target_text'];
    expect(await launch.revalidate(), isTrue);
    UserScope.instance.selectForTesting('another-owner');
    UserScope.instance.selectForTesting('dictation-review-owner');
    expect(launch.isCurrent, isFalse);
    expect(launch.preparedExercise, isNull);
    expect(await launch.revalidate(), isFalse);
  });

  test('expired budget cannot resolve or read candidate', () async {
    final repo = DictationScoreRepository();
    await _saved(repo);
    final review = CurrentDictationReviewRecommendation(
        repository: repo, source: _source(), now: () => _now);
    final candidate = (await review.readCandidate(_deadline(), _now))!;
    final expired = PracticeReviewDeadline(Duration.zero);
    expect(await review.readCandidate(expired, _now), isNull);
    expect(await review.resolve(candidate, expired), isNull);
  });

  group('production Dictation recommendation route', () {
    late ListeningService source;
    setUp(() {
      source = _source();
      ListeningService.overrideForTesting = source;
    });
    tearDown(() => ListeningService.overrideForTesting = null);
    for (final width in [320.0, 390.0]) {
      testWidgets('typed exact source opens, raw and stale routes fallback at $width',
          (tester) async {
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (_) async => 1);
        messenger.setMockMethodCallHandler(
            const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
        messenger.setMockMethodCallHandler(
            const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
        messenger.setMockMethodCallHandler(
            const MethodChannel('xyz.luan/audioplayers'), (call) async {
          if (call.method == 'create') {
            final id = (call.arguments as Map)['playerId'];
            messenger.setMockMethodCallHandler(
                MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
          }
          return null;
        });
        final lease = UserScope.instance.capture();
        final launch = await tester.runAsync(() async {
          final repo = DictationScoreRepository();
          await _saved(repo, snapshot: await source
              .fetchCurrentDictationTextSnapshot(_exerciseId, lease));
          final review = CurrentDictationReviewRecommendation(
              repository: repo, source: source, now: () => _now);
          final candidate = (await review.readCandidate(_deadline(), _now))!;
          return (await review.resolve(candidate, _deadline()))!.lesson.extra;
        });
        final actual = userRoutes.whereType<GoRoute>()
            .singleWhere((r) => r.path == '/dictation/practice');
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => const Text('Start')),
          actual,
          GoRoute(path: '/dictation',
              builder: (_, __) => const Text('Dictation library')),
        ]);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        try {
          await tester.pumpWidget(MaterialApp.router(
              routerConfig: router, theme: AppTheme.lightTheme));
          await tester.pumpAndSettle();
          router.push('/dictation/practice', extra: {'exercise': _detail()});
          await tester.pumpAndSettle();
          expect(find.text('Dictation library'), findsOneWidget);
          router.pop();
          await tester.pumpAndSettle();
          router.push('/dictation/practice', extra: launch);
          final stopwatch = Stopwatch()..start();
          while (find.byType(ListeningDictationScreen).evaluate().isEmpty &&
              stopwatch.elapsed < const Duration(seconds: 8)) {
            await tester.runAsync(() => Future<void>.delayed(
                const Duration(milliseconds: 20)));
            await tester.pump(const Duration(milliseconds: 30));
          }
          expect(find.byType(ListeningDictationScreen), findsOneWidget);
          final screen = tester.widget<ListeningDictationScreen>(
              find.byType(ListeningDictationScreen));
          expect(screen.exercise, isNotNull);
          expect(screen.exercise!.sentences.first.sourceRowId, 101);
          expect(screen.launchLease?.isCurrent, isTrue);
          router.pop();
          await tester.pumpAndSettle();
          UserScope.instance.selectForTesting('another-owner');
          UserScope.instance.selectForTesting('dictation-review-owner');
          router.push('/dictation/practice', extra: launch);
          await tester.pumpAndSettle();
          expect(find.text('Dictation library'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          router.dispose();
          messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global'), null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global/events'), null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers'), null);
        }
      }, timeout: const Timeout(Duration(seconds: 45)));
    }
  });

}
