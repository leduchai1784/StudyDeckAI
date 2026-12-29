import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_metadata_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';

const lesson = GrammarNounsAssessmentService.lessonId;
const prefs = 'foundation|grammar';

/// Use the real versioned curriculum snapshot to verify all six existing
/// section identities and order. Remove answer keys exactly as the public
/// projection does; this is a test fixture, never a runtime asset fallback.
Map<String, dynamic> sourceFixture() {
  final source = jsonDecode(File('assets/data/grammar_lessons.json')
      .readAsStringSync());
  Map<String, dynamic>? find(Object? node) {
    if (node is Map<String, dynamic>) {
      if (node['id'] == lesson && node['subtopics'] is List) return node;
      for (final value in node.values) {
        final found = find(value);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final value in node) {
        final found = find(value);
        if (found != null) return found;
      }
    }
    return null;
  }
  final row = find(source)!;
  for (final section in row['subtopics'] as List) {
    section['questions'] = [
      for (final question in section['questions'] as List)
        {'id': question['id'], 'questionText': question['questionText'],
         'options': question['options']},
    ];
  }
  return row;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late DateTime clock;
  late Map<String, dynamic> source;
  late List<String> checked;
  late GrammarScoreRepository scores;
  late Map<String, ({String section, int score, DateTime submitted})> server;
  late Map<String,String> releaseOverrides;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('path-owner-A');
    clock = DateTime.utc(2026, 12, 30, 1);
    source = sourceFixture();
    checked = [];
    server = {};
    releaseOverrides = {};
    scores = GrammarScoreRepository(storage: UserScopedStorage(scope: scope));
  });
  tearDown(() => scope.dispose());

  Future<GrammarNounsPathMetadata> metadata(String section, String? id) async {
    const counts = GrammarNounsAssessmentService.sectionCounts;
    final index = counts.keys.toList().indexOf(section);
    final release = releaseOverrides[section] ?? '${index + 1}' * 64;
    final row = server[id];
    if (id != null && (row == null || row.section != section)) {
      throw StateError('Unavailable synthetic exact receipt');
    }
    return GrammarNounsPathMetadata.parse({
      'section_id': section, 'release_sha': release,
      'question_count': counts[section],
      'checked_at': clock.toIso8601String(),
      if (id != null && row != null) ...{
        'attempt_id': id, 'submitted_at': row.submitted.toIso8601String(),
        'score': row.score,
      },
    },sectionId:section,expectedAttemptId:id);
  }

  GrammarNounsPathService service({
    Future<void> Function(GrammarSubTopic)? check,
    Future<List<GrammarLessonModel>> Function()? models,
    Future<GrammarNounsPathMetadata> Function(String,String?)? readMetadata,
  }) => GrammarNounsPathService(
      storage: UserScopedStorage(scope: scope),
      loadCatalog: () async => [source],
      readModels: models ?? () async => [GrammarLessonModel.fromJson(source)],
      readMetadata: readMetadata ?? metadata,
      checkSection: check ?? (section) async {
        checked.add(section.id);
        expect(GrammarNounsAssessmentService.supports(lesson, section.id), isTrue);
      });

  Future<GrammarNounsPath> start({int index = 0, bool replan = false,
      String preference = prefs}) => service().nominate(
      initialSectionId: GrammarNounsAssessmentService.sectionCounts.keys.elementAt(index),
      preferenceKey: preference, explicitReplan: replan);

  Future<void> record(int index, int correct, int id, {
    DateTime? receivedAt, DateTime? serverSubmittedAt,
    String? fingerprint, bool legacy = false, int? serverScore,
  }) {
    final section = GrammarLessonModel.fromJson(source).subtopics[index];
    final attempt = '00000000-0000-4000-8000-${id.toString().padLeft(12, '0')}';
    server[attempt] = (section:section.id, score:serverScore ?? correct,
        submitted:serverSubmittedAt ?? receivedAt ?? clock);
    return scores.record(GrammarPracticeScore.fromOutcome(
      attemptId: attempt, expectedTotal: section.questions.length,
      lessonId: legacy ? null : lesson,
      subtopicId: legacy ? null : section.id,
      contentFingerprint: legacy ? null : fingerprint ?? grammarSectionFingerprint(section),
      receivedAt: receivedAt ?? clock,
      outcome: {
        'result_id': attempt,
        'score': correct,
        'total_questions': section.questions.length,
        'band_score': null,
        'score_origin': 'server_exact_v1',
      },
    ));
  }

  test('real curriculum, one held section, future locked only within path',
      () async {
    expect(await service().hasStoredPath(),isFalse);
    final first = await start(index: 2);
    expect(await service().hasStoredPath(),isTrue);
    expect(first.sections.map((s) => s.id),
        GrammarNounsAssessmentService.sectionCounts.keys);
    expect(first.sections.map((s) => s.questions.length), [49,54,45,49,43,100]);
    expect(first.sections.first.title, contains('Countable'));
    expect(first.sections[2].title, contains('Collective'));
    expect(first.currentIndex, 2);
    expect(first.completed(0), isFalse);
    expect(first.completed(1), isFalse);
    expect(first.upcoming(3), isTrue);
    expect(first.upcoming(5), isTrue);
    expect(checked, ['grm-nouns_sub_3']);
    clock = clock.add(const Duration(days: 2, minutes: 30));
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 2);
    expect((await start(index: 0)).currentIndex, 2);
    expect((await start(index: 0,replan:true)).currentIndex, 2);
    await expectLater(service().clearFinishedPath(preferenceKey:prefs),throwsStateError);
    expect(await service().hasStoredPath(),isTrue);
    expect((await scores.readHistory()), isEmpty);
  });

  test('prior 43/45 and newer weak score hold until new exact correction',
      () async {
    await record(2, 43, 1, receivedAt: clock.subtract(const Duration(days: 1)));
    final p = await start(index: 2);
    expect(p.needsReview, isTrue);
    expect(p.latestReceipt?.correct, 43);
    clock = clock.add(const Duration(minutes: 1));
    await record(2, 43, 2);
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 2);
    clock = clock.add(const Duration(minutes: 1));
    await record(2, 44, 3);
    final advanced = await service().resolve(preferenceKey: prefs);
    expect(advanced.currentIndex, 3);
    expect(advanced.completed(2), isTrue);
    expect(advanced.completed(1), isFalse);
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 3);
    expect((await scores.readHistory()).length, 3);
  });

  test('old, other section, wrong source or legacy receipts cannot advance',
      () async {
    await record(0, 49, 1, receivedAt: clock.subtract(const Duration(days: 1)));
    await start();
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 0);
    clock = clock.add(const Duration(minutes: 1));
    await record(1, 54, 2);
    await record(0, 49, 3, legacy: true);
    await record(0, 49, 4, fingerprint: 'a' * 64);
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 0);
  });

  test('new exact receipt advances only one, preexisting next cannot skip',
      () async {
    await start();
    clock = clock.add(const Duration(minutes: 1));
    await record(1, 54, 2);
    await record(0, 49, 1);
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 1);
    clock = clock.add(const Duration(days: 1));
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 1);
  });

  test('next backend revoked: no cursor change; retry can advance later',
      () async {
    await start();
    clock = clock.add(const Duration(minutes: 1));
    await record(0, 49, 1);
    await expectLater(service(check: (section) async {
      if (section.id == 'grm-nouns_sub_2') throw StateError('Unavailable');
    }).resolve(preferenceKey: prefs), throwsStateError);
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 1);
  });

  test('source drift and stale destination fail closed',
      () async {
    final original = GrammarLessonModel.fromJson(source);
    await start();
    source['subtopics'][0]['questions'][0]['questionText'] = 'Changed';
    await expectLater(service().resolve(preferenceKey: prefs),
        throwsFormatException);
    await expectLater(service(models: () async => [original])
        .resolve(preferenceKey: prefs), throwsFormatException);
  });

  test('goal edit only resets cursor, retains actual receipt and draft',
      () async {
    await start();
    clock = clock.add(const Duration(minutes: 1));
    await record(0, 49, 1);
    await service().resolve(preferenceKey: prefs);
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async =>
        (await storage.open()).setString('independent-draft', 'unchanged'));
    await expectLater(service().resolve(preferenceKey: 'ielts'), throwsStateError);
    final changed = await start(index: 3, replan: true, preference: 'ielts');
    expect(changed.currentIndex, 3);
    expect(changed.completed(0), isFalse);
    expect((await scores.readHistory()).length, 1);
    await service().clearForPreferenceChange(previousPreferenceKey: 'ielts',
        newPreferenceKey: 'speaking');
    await expectLater(service().resolve(preferenceKey: 'ielts'), throwsStateError);
    expect(await storage.run(() async =>
        (await storage.open()).getString('independent-draft')), 'unchanged');
    expect((await scores.readHistory()).length, 1);
  });

  test('owner swap during capability check cannot mutate either cursor',
      () async {
    final first = service();
    await first.nominate(initialSectionId: 'grm-nouns_sub_1', preferenceKey: prefs);
    final delayed = service(check: (_) async => scope.selectForTesting('path-owner-B'));
    await expectLater(delayed.resolve(preferenceKey: prefs),
        throwsA(isA<UserScopeException>()));
    await expectLater(service().resolve(preferenceKey: prefs), throwsStateError);
    scope.selectForTesting('path-owner-A');
    expect((await service().resolve(preferenceKey: prefs)).currentIndex, 0);
  });

  test('sixth section exact completion reaches real endpoint',
      () async {
    await start(index: 5);
    clock = clock.add(const Duration(minutes: 1));
    await record(5, 100, 1);
    final done = await service().resolve(preferenceKey: prefs);
    expect(done.finished, isTrue);
    expect(done.current, isNull);
    expect(done.completed(5), isTrue);
    expect(done.completed(4), isFalse);
    expect((await service().resolve(preferenceKey: prefs)).finished, isTrue);
    await service().clearFinishedPath(preferenceKey:prefs);
    expect(await service().hasStoredPath(),isFalse);
    expect((await scores.readHistory()).length,1);
  });

  test('old replay with fresh local acknowledgement cannot advance server anchor',
      () async {
    final original = await start();
    clock = clock.add(const Duration(minutes: 1));
    await record(0,49,1,serverSubmittedAt:
        original.nominatedAt.subtract(const Duration(days:1)));
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,0);
    clock = clock.add(const Duration(minutes: 1));
    await record(0,49,2,serverSubmittedAt:original.nominatedAt);
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,0);
    clock = clock.add(const Duration(minutes: 1));
    await record(0,49,3);
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,1);
  });

  test('metadata denied, score mismatch or changed release holds stored path',
      () async {
    await start();
    await expectLater(service(readMetadata:(_,__) async {
      throw StateError('Unavailable metadata');
    }).resolve(preferenceKey:prefs),throwsStateError);
    expect(await service().hasStoredPath(),isTrue);
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,0);
    releaseOverrides['grm-nouns_sub_1']='f'*64;
    await expectLater(service().resolve(preferenceKey:prefs),throwsFormatException);
    releaseOverrides.clear();
    clock=clock.add(const Duration(minutes:1));
    await record(0,49,1,serverScore:48);
    await expectLater(service().resolve(preferenceKey:prefs),throwsFormatException);
    expect(await service().hasStoredPath(),isTrue);
    // The actual matching later immutable server receipt permits progression.
    clock=clock.add(const Duration(minutes:1));
    await record(0,49,2);
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,1);
  });

  test('server clock regression cannot invent a completion or drop cursor',
      () async {
    await start();
    clock=clock.subtract(const Duration(minutes:1));
    await expectLater(service().resolve(preferenceKey:prefs),throwsFormatException);
    expect(await service().hasStoredPath(),isTrue);
    clock=clock.add(const Duration(minutes:2));
    expect((await service().resolve(preferenceKey:prefs)).currentIndex,0);
  });

}
