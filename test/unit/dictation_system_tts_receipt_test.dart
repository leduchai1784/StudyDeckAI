import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_practice_evidence.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/listening_service.dart';

const _exerciseId = 'dictation-source-fixture';
const _companionKey = 'dictation-system-tts-evidence:v1';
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

void _cancel(DictationPracticeEvidence evidence, int generation) {
  evidence.cancelPlayback(generation);
}

Set<int>? _qualified(DictationPracticeEvidence evidence) =>
    evidence.verifiedSystemTtsFirstCheckIndices;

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

Future<bool> _record(DictationScoreRepository repo, DictationPracticeScore score,
    DictationExercise exercise, DictationPracticeEvidence evidence,
    DictationTextSnapshot snapshot) =>
    repo.recordSystemTtsEvidence(score, exercise, evidence, snapshot);

Future<List<DictationSystemTtsReceipt>> _read(DictationScoreRepository repo) =>
    repo.readSystemTtsHistory();

class _FailCompanionOnce extends InMemorySharedPreferencesStore {
  _FailCompanionOnce() : super.empty();
  bool fail = true;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    // UserScopedStorage writes the full per-owner JSON envelope; the
    // SharedPreferences key does not contain logical record names.
    if (fail && value is String && value.contains('"$_companionKey"')) {
      fail = false;
      return false;
    }
    return super.setValue(type, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-source-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('dispatch without verified completion never qualifies an original check', () {
    final evidence = DictationPracticeEvidence();
    _begin(evidence, 0, 1);
    _complete(evidence, 0, 1, acknowledged: false);
    expect(_check(evidence, 0, 'wrong'), isTrue);
    expect(evidence.checkedCount, 1);
    expect(_qualified(evidence), isNull);
    _complete(evidence, 0, 1); // Late ACK cannot retrofit first evidence.
    expect(_check(evidence, 0, 'First study sentence.'), isFalse);
    expect(evidence.answerAt(0), 'wrong');
    expect(_qualified(evidence), isNull);
  });

  test('confirmed current system TTS qualifies only unchanged first checks', () {
    final evidence = _qualifiedEvidence();
    expect(_qualified(evidence), {0, 1});
    expect(evidence.exactCount(_detail().sentences), 1);
    expect(evidence.checkedCount, 2);
    _begin(evidence, 0, 3, systemTts: false);
    evidence.revealed(0);
    expect(_check(evidence, 0, 'First study sentence.'), isFalse);
    expect(evidence.answerAt(0), 'wrong response');
    expect(_qualified(evidence), {0, 1});
  });

  test('mixed/recorded or source selection without replay stays ordinary', () {
    for (final initialRecording in [true, false]) {
      final evidence = DictationPracticeEvidence();
      if (initialRecording) _begin(evidence, 0, 1, systemTts: false);
      _begin(evidence, 0, 2);
      _complete(evidence, 0, 2);
      expect(_check(evidence, 0, 'First study sentence.',
          selectedSystemTts: initialRecording), isTrue);
      _begin(evidence, 1, 3);
      _complete(evidence, 1, 3);
      expect(_check(evidence, 1, 'Second study sentence.'), isTrue);
      expect(evidence.checkedCount, 2);
      expect(_qualified(evidence), isNull);
    }
  });

  test('superseded, stopped and replay-pending generations cannot qualify', () {
    for (final scenario in ['superseded', 'cancelled', 'replay']) {
      final evidence = DictationPracticeEvidence();
      _begin(evidence, 0, 1);
      if (scenario == 'superseded') {
        _begin(evidence, 1, 2);
      } else if (scenario == 'cancelled') {
        _cancel(evidence, 1);
      } else {
        _complete(evidence, 0, 1);
        _begin(evidence, 0, 2);
      }
      _complete(evidence, 0, 1);
      expect(_check(evidence, 0, 'First study sentence.'), isTrue);
      expect(_qualified(evidence), isNull, reason: scenario);
    }
  });

  test('revealed reference, clear and legacy checks cannot retrofit proof', () {
    final evidence = DictationPracticeEvidence();
    _begin(evidence, 0, 1);
    _complete(evidence, 0, 1);
    evidence.revealed(0);
    expect(_check(evidence, 0, 'First study sentence.'), isFalse);
    expect(evidence.checkedCount, 0);
    evidence.clear();
    _complete(evidence, 0, 1);
    expect(evidence.checked(0, 'First study sentence.'), isTrue);
    expect(_qualified(evidence), isNull);
  });

  test('companion persists only exact source-confirmed first checks; V1 untouched',
      () async {
    final exercise = _detail();
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final score = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    // External URL does not identify original media, but the independent
    // current text snapshot identifies system-TTS content exactly.
    expect(score.contentFingerprint, isNull);
    final repo = DictationScoreRepository();
    await repo.record(score);
    final before = (await repo.readHistory()).single.toJson();
    expect(await _record(repo, score, exercise, evidence, snapshot), isTrue);
    expect(await _record(repo, score, exercise, evidence, snapshot), isTrue);
    final history = await _read(repo);
    expect(history, hasLength(1));
    final row = history.single;
    expect(row.attemptId, score.attemptId);
    expect(row.exerciseId, score.exerciseId);
    expect(row.sourceFingerprint, snapshot.fingerprint);
    expect(row.checkedRowIds, [101, 102]);
    expect(row.totalCount, 2);
    expect(row.completedAt, score.completedAt);
    expect(row.matchesSource(snapshot), isTrue);
    final changed = await _snapshot(rows: [{..._rows.first, 'id': 201}, _rows.last]);
    expect(row.matchesSource(changed), isFalse);
    expect((await repo.readHistory()).single.toJson(), before);
    final storage = UserScopedStorage();
    final raw = await storage.run(() async =>
        (await storage.open()).getString(_companionKey));
    expect(raw, isNotNull);
    expect(raw, contains('local_system_tts_first_check_v1'));
    expect(raw, isNot(contains('First study sentence.')));
    expect(raw, isNot(contains('wrong response')));
    expect(raw, isNot(contains('recording.invalid')));
  });

  test('source mismatch, legacy/mixed, and missing saved V1 cannot add companion',
      () async {
    final repo = DictationScoreRepository();
    final exercise = _detail();
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final score = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    await expectLater(_record(repo, score, exercise, evidence, snapshot),
        throwsFormatException);
    await repo.record(score);
    final changed = _detail(rows: [{..._rows.first, 'id': 201}, _rows.last]);
    expect(await _record(repo, score, changed, evidence, snapshot), isFalse);

    final legacy = DictationPracticeEvidence()..checked(0, 'wrong');
    final legacyScore = DictationPracticeScore.fromEvidence(exercise, legacy)!;
    await repo.record(legacyScore);
    expect(await _record(repo, legacyScore, exercise, legacy, snapshot), isFalse);
    expect(await _read(repo), isEmpty);
    expect(await repo.readHistory(), hasLength(2));
  });

  test('companion write failure preserves V1 and retry same attempt is idempotent',
      () async {
    final platform = SharedPreferencesStorePlatform.instance;
    final injected = _FailCompanionOnce();
    SharedPreferencesStorePlatform.instance = injected;
    addTearDown(() => SharedPreferencesStorePlatform.instance = platform);
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final exercise = _detail();
    final score = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    final repo = DictationScoreRepository();
    await repo.record(score);
    await expectLater(_record(repo, score, exercise, evidence, snapshot), throwsStateError);
    expect(injected.fail, isFalse, reason: 'The companion write actually failed');
    expect((await repo.readHistory()).single.toJson(), score.toJson());
    expect(await _read(repo), isEmpty);
    expect(await _record(repo, score, exercise, evidence, snapshot), isTrue);
    expect(await _record(repo, score, exercise, evidence, snapshot), isTrue);
    expect(await _read(repo), hasLength(1));
    expect(await repo.readHistory(), hasLength(1));
  });

  test('corrupt companion does not poison existing V1 or overwrite it', () async {
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final exercise = _detail();
    final score = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    final repo = DictationScoreRepository();
    await repo.record(score);
    final storage = UserScopedStorage();
    const corrupt = '[{"origin":"invented"}]';
    await storage.run(() async =>
        (await storage.open()).setString(_companionKey, corrupt));
    await expectLater(_read(repo), throwsFormatException);
    await expectLater(_record(repo, score, exercise, evidence, snapshot),
        throwsFormatException);
    expect((await repo.readHistory()).single.toJson(), score.toJson());
    expect(await storage.run(() async =>
        (await storage.open()).getString(_companionKey)), corrupt);
  });

  test('owner switch/relogin cannot persist or expose stale companion proof',
      () async {
    final exercise = _detail();
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final score = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    final old = DictationScoreRepository();
    await old.record(score);
    UserScope.instance.selectForTesting('other');
    expect(await _read(DictationScoreRepository()), isEmpty);
    await expectLater(_record(old, score, exercise, evidence, snapshot),
        throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('dictation-source-owner');
    await expectLater(_record(DictationScoreRepository(), score, exercise, evidence, snapshot),
        throwsA(isA<UserScopeException>()));
    expect(await _read(DictationScoreRepository()), isEmpty);
    expect((await DictationScoreRepository().readHistory()).single.toJson(), score.toJson());
  });

  test('same attempt cannot be reassigned to different checked source row', () async {
    final exercise = _detail();
    final snapshot = await _snapshot();
    final firstEvidence = DictationPracticeEvidence();
    _begin(firstEvidence, 0, 1);
    _complete(firstEvidence, 0, 1);
    expect(_check(firstEvidence, 0, 'wrong'), isTrue);
    final score = DictationPracticeScore.fromEvidence(exercise, firstEvidence)!;
    final repo = DictationScoreRepository();
    await repo.record(score);
    expect(await _record(repo, score, exercise, firstEvidence, snapshot), isTrue);

    final changedEvidence = DictationPracticeEvidence();
    _begin(changedEvidence, 1, 1);
    _complete(changedEvidence, 1, 1);
    expect(_check(changedEvidence, 1, 'wrong'), isTrue);
    await expectLater(_record(repo, score, exercise, changedEvidence, snapshot),
        throwsFormatException);
    expect((await _read(repo)).single.checkedRowIds, [101]);
    expect((await repo.readHistory()).single.toJson(), score.toJson());
  });

  test('companion for an evicted V1 score is never returned', () async {
    final exercise = _detail();
    final snapshot = await _snapshot();
    final evidence = _qualifiedEvidence();
    final first = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    final repo = DictationScoreRepository();
    await repo.record(first);
    expect(await _record(repo, first, exercise, evidence, snapshot), isTrue);
    for (var i = 1; i <= DictationScoreRepository.historyLimit; i++) {
      await repo.record(DictationPracticeScore(
        attemptId: 'new-$i', exerciseId: _exerciseId, exactCount: 0,
        checkedCount: 1, totalCount: 2, wordMatchRatio: 0,
        completedAt: first.completedAt.add(Duration(days: i)),
      ));
    }
    expect(await repo.readHistory(), hasLength(DictationScoreRepository.historyLimit));
    expect(await _read(repo), isEmpty);
  });
}
