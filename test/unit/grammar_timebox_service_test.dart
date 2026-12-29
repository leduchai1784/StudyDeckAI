import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/grammar_timebox_service.dart';

Map<String, dynamic> question({String id = 'q1'}) => {
      'id': id,
      'questionText': 'Real exercise question',
      'options': ['one', 'two'],
    };
Map<String, dynamic> section({String id = 's1', List? questions}) => {
      'id': id,
      'title': 'Practice section',
      'theoryContent': ['Actual theory'],
      'questions': questions ?? [question()],
    };
Map<String, dynamic> lesson({String id = 'l1', List? sections}) => {
      'id': id,
      'title': 'Long Grammar lesson',
      'category': 'reference',
      'durationMinutes': 120,
      'subtopics': sections ?? [section()],
    };

Map<String, Object?> emptyDraft() => {
      'content': jsonEncode([
        ['q1', 'Real exercise question', ['one', 'two'], -1],
      ]),
      'position': 0,
      'read': true,
      'answers': <String, int>{},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('timebox-learner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> saveRaw(String lessonId, String raw) async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      await (await storage.open()).setString(
          GrammarStudyCheckpointRepository.draftKey(lessonId), raw);
    });
  }

  Future<String?> savedRaw(String lessonId) async {
    final storage = UserScopedStorage();
    return storage.run(() async => (await storage.open()).getString(
          GrammarStudyCheckpointRepository.draftKey(lessonId)));
  }

  final twoSections = lesson(sections: [section(), section(id: 's2')]);
  GrammarTimeboxService service({List<Map<String, dynamic>>? rows}) =>
      GrammarTimeboxService(loadCatalog: () async => rows ?? [twoSections]);

  Future<GrammarTimeboxTarget?> choose({
    GrammarTimeboxService? planner,
    Set<String> eligible = const {'l1', 'l2'},
    Set<String> completed = const {},
  }) => (planner ?? service()).choose(
      eligibleLongLessonIds: eligible, completedLessonIds: completed);

  test('published practice identifies a section, not a duration estimate', () {
    final targets = GrammarTimeboxTarget.candidates([lesson()]);
    expect(targets.single.lessonId, 'l1');
    expect(targets.single.subtopicId, 's1');
    expect(targets.single.title, 'Long Grammar lesson · Practice section');
  });

  test('theory only, preview, pending or malformed exercise are not offered', () {
    final bad = [
      lesson(sections: [section(questions: [])]),
      {...lesson(), 'catalog_preview': true},
      {...lesson(), 'review_status': 'pending'},
      {...lesson(), 'category': 'advanced'},
      lesson(sections: [
        {...section(), 'review_status': 'rejected'}
      ]),
      lesson(sections: [
        section(questions: [
          {...question(), 'options': ['one']}
        ])
      ]),
      lesson(sections: [
        section(questions: [
          {...question(), 'questionText': ''}
        ])
      ]),
      lesson(sections: [
        section(questions: [question(), question()])
      ]),
    ];
    for (final row in bad) {
      expect(GrammarTimeboxTarget.candidates([row]), isEmpty);
    }
  });

  test('ambiguous lesson or section identity is excluded', () {
    expect(GrammarTimeboxTarget.candidates([lesson(), lesson()]), isEmpty);
    expect(
        GrammarTimeboxTarget.candidates([
          lesson(sections: [section(), section()])
        ]),
        isEmpty);
    final valid = GrammarTimeboxTarget.candidates([
      lesson(sections: [section(questions: []), section(id: 's2')])
    ]);
    expect(valid.single.subtopicId, 's2');
  });

  test('absent section and current empty theory-read draft stay eligible', () async {
    final fallback = await choose();
    expect(fallback?.subtopicId, 's1');
    expect(fallback?.isTheory, isTrue); // no supported scoring backend
    final raw = jsonEncode({'s1': emptyDraft()});
    await saveRaw('l1', raw);
    expect((await choose())?.subtopicId, 's1');
    expect(await savedRaw('l1'), raw);
    final explicitFalse = jsonEncode({'s1': {
      ...emptyDraft(), 'submitted': false, 'finished': false,
    }});
    await saveRaw('l1', explicitFalse);
    expect((await choose())?.subtopicId, 's1');
    expect(await savedRaw('l1'), explicitFalse);
  }, skip: !CloudLearningCatalog.enabled);

  test('unknown scoring with no real theory is not a playable timebox', () async {
    final planner = service(rows: [lesson(sections: [
      {...section(), 'theoryContent': ['  ']},
      section(id: 's2'),
    ])]);
    final target = await choose(planner: planner);
    expect(target?.subtopicId, 's2');
    expect(target?.isTheory, isTrue);
    expect(await choose(planner: service(rows: [lesson(sections: [
      {...section(), 'theoryContent': []},
    ])])), isNull);
  }, skip: !CloudLearningCatalog.enabled);

  test('corrupt present section cannot masquerade as a new one', () async {
    final badEntries = <Object?>[
      null, 'not a section', [], {},
      {...emptyDraft(), 'answers': []},
      {...emptyDraft(), 'answers': null},
      {...emptyDraft(), 'position': '0'},
      {...emptyDraft(), 'position': 1},
      {...emptyDraft(), 'read': 'true'},
      {...emptyDraft(), 'content': 'old questions'},
      {...emptyDraft(), 'submitted': 'false'},
      {...emptyDraft(), 'finished': null},
      {...emptyDraft(), 'unknownDraftField': 0},
    ];
    for (final bad in badEntries) {
      final raw = jsonEncode({'s1': bad});
      await saveRaw('l1', raw);
      expect((await choose())?.subtopicId, 's2');
      // No repair, migration or destructive overwrite by the planner.
      expect(await savedRaw('l1'), raw);
    }
  }, skip: !CloudLearningCatalog.enabled);

  test('answers, completion or attempt markers do not start a new timebox', () async {
    final existing = [
      {...emptyDraft(), 'answers': {'0': 0}},
      {...emptyDraft(), 'submitted': true},
      {...emptyDraft(), 'finished': true},
      {...emptyDraft(), 'submissionKey': ''},
      {...emptyDraft(), 'attemptId': 'opaque'},
      {...emptyDraft(), 'assessmentBackend': 'opaque'},
    ];
    for (final entry in existing) {
      final raw = jsonEncode({'s1': entry, 's2': entry});
      await saveRaw('l1', raw);
      expect(await choose(), isNull);
      expect(await savedRaw('l1'), raw);
    }
  }, skip: !CloudLearningCatalog.enabled);

  test('malformed lesson JSON skips that lesson only, never changes it', () async {
    final planner = service(rows: [twoSections, lesson(id: 'l2')]);
    for (final raw in ['broken JSON', 'null', '[]', '42']) {
      await saveRaw('l1', raw);
      expect((await choose(planner: planner))?.lessonId, 'l2');
      expect(await choose(planner: planner, eligible: {'l1'}), isNull);
      expect(await savedRaw('l1'), raw);
    }
  }, skip: !CloudLearningCatalog.enabled);

  test('invalid storage value type is not an absent lesson draft', () async {
    final storage = UserScopedStorage();
    final key = GrammarStudyCheckpointRepository.draftKey('l1');
    await storage.run(() async { await (await storage.open()).setInt(key, 9); });
    final planner = service(rows: [twoSections, lesson(id: 'l2')]);
    expect((await choose(planner: planner))?.lessonId, 'l2');
    final raw = await storage.run(() async => (await storage.open()).getInt(key));
    expect(raw, 9);
  }, skip: !CloudLearningCatalog.enabled);

  test('completed or unapproved lessons still cannot be offered', () async {
    final planner = service(rows: [twoSections, {
      ...lesson(id: 'l2'), 'review_status': 'pending',
    }]);
    expect(await choose(planner: planner, completed: {'l1'}), isNull);
    expect(await choose(planner: planner, eligible: {'l2'}), isNull);
  }, skip: !CloudLearningCatalog.enabled);

  test('account change during catalog read cannot select another learner', () async {
    final planner = GrammarTimeboxService(loadCatalog: () async {
      UserScope.instance.selectForTesting('other-learner');
      return [twoSections];
    });
    await expectLater(choose(planner: planner), throwsA(isA<UserScopeException>()));
    expect(await savedRaw('l1'), isNull);
  }, skip: !CloudLearningCatalog.enabled);
}
