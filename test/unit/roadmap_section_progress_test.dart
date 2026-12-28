import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';


/// Synthetic public catalog transport; no real learner rows or provider calls.
class _CurrentVocabularyWire {
  final requests = <Uri>[];
  String expandedTopicStatus = 'approved';
  bool missingReview = false, wrongLesson = false;
  bool changedRelease = false, tooManyLessons = false;
  final releaseReads = <String, int>{};
  void Function()? onReview;
  final _ids = const {
    'cefr': 1,
    'expanded_cefr': 2,
    'ielts_legacy': 3,
    'ielts_open': 4,
    'expanded_topic': 5,
  };
  late final client = SupabaseClient(
    'https://current-vocab.invalid',
    'test-public',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      requests.add(request.url);
      final q = request.url.queryParameters;
      Object response;
      if (request.url.path.endsWith('/courses')) {
        final ns = q['topic']!.split('.').last;
        releaseReads.update(ns, (n) => n + 1, ifAbsent: () => 1);
        response = [{
          'id': 'course-$ns',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': ns.startsWith('expanded') ? 'pending_review' : 'ready',
            'lesson_count': tooManyLessons && ns == 'expanded_topic' ? 101 : 1,
            if (changedRelease && ns == 'expanded_topic' && releaseReads[ns]! > 1)
              'revision': 'different',
          }),
        }];
      } else if (request.url.path.endsWith('/vocabulary')) {
        expect(q['select'], 'id,lesson_id,review_status');
        onReview?.call();
        response = [
          for (final ns in _ids.keys)
            if (q['id']!.contains('v-$ns') &&
                !(missingReview && ns == 'expanded_topic'))
              {
                'id': 'v-$ns',
                'lesson_id': wrongLesson && ns == 'expanded_topic'
                    ? 'different-source' : 'lesson-$ns',
                'review_status': switch (ns) {
                  'ielts_legacy' => 'pending',
                  'ielts_open' => 'rejected',
                  'expanded_topic' => expandedTopicStatus,
                  _ => 'approved',
                },
              },
        ];
      } else {
        final ns = q['course_id']!.replaceFirst('eq.course-', '');
        final title = ns.contains('cefr') ? 'CEFR A1' : ns;
        final id = ns == 'cefr'
            ? 'A1'
            : ns == 'expanded_cefr'
                ? 'CEFR_A1'
                : ns.toUpperCase();
        response = [{
          'id': 'lesson-$ns',
          'title': title,
          'course_id': 'course-$ns',
          'order_index': 0,
          'content': jsonEncode({
            'format': 'studydeck.catalog.lesson.v1',
            'kind': 'vocabulary_topic',
            'external_id': id,
            'vocabulary_bindings': [{
              'original_id': _ids[ns],
              'vocabulary_id': 'v-$ns',
            }],
            'payload': {
              'id': id,
              'title': title,
              'words': [{
                'id': _ids[ns],
                'title': 'fixture-$ns',
                'viword': 'nghĩa fixture',
                'description': 'Fixture definition',
                'part_of_speech': 'noun',
                'transcription': '/wɜːd/',
                'example': 'A fixture example.',
              }],
            },
          }),
        }];
      }
      return http.Response(jsonEncode(response), 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }),
  );
  late final catalog = CloudLearningCatalog(client: client);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('roadmap-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('Current vocabulary denominators use reviewed catalog and exact receipts',
      () async {
    final f = _CurrentVocabularyWire();
    addTearDown(f.client.dispose);
    final cards = FlashcardProgressService();
    final repo = MaterialProgressRepository(
      flashcards: cards, catalog: f.catalog,
      currentCatalogOnly: true, loadIpa: false,
    );
    var data = await repo.loadRoadmapProgress();
    expect(data[RoadmapSection.cefr].state, RoadmapProgressState.measured);
    expect(data[RoadmapSection.cefr].completed, 0);
    expect(data[RoadmapSection.cefr].total, 2);
    expect(data[RoadmapSection.ielts].completed, 0);
    expect(data[RoadmapSection.ielts].total, 1);
    await cards.saveDeckCheckpoint('A1', wordIds: [1, 2, 99], index: 0);
    await cards.saveCardStats('A1', {
      for (final id in [1, 99])
        id: CardLearningStat(wordId: id, deckId: 'A1',
            lastReviewedAt: DateTime.utc(2026, 12, 25)),
    });
    await cards.saveDeckCheckpoint('IELTS_LEGACY',
        wordIds: [3], index: 0, catalogCollection: 'ieltsLegacy',
        catalogLessonId: 'lesson-ielts_legacy');
    await cards.saveCardStats('IELTS_LEGACY', {
      3: CardLearningStat(wordId: 3, deckId: 'IELTS_LEGACY',
          lastReviewedAt: DateTime.utc(2026, 12, 25)),
    });
    await cards.saveDeckCheckpoint('EXPANDED_TOPIC',
        wordIds: [5], index: 0, catalogCollection: 'expandedTopic',
        catalogLessonId: 'lesson-expanded_topic');
    await cards.saveCardStats('EXPANDED_TOPIC', {
      5: CardLearningStat(wordId: 5, deckId: 'EXPANDED_TOPIC',
          lastReviewedAt: DateTime.utc(2026, 12, 25)),
    });
    data = await repo.loadRoadmapProgress();
    expect(data[RoadmapSection.cefr].completed, 1);
    expect(data[RoadmapSection.cefr].total, 2);
    expect(data[RoadmapSection.ielts].completed, 1);
    expect(data[RoadmapSection.ielts].total, 1);
    // Revoked source disappears from current coverage, not stored history.
    f.expandedTopicStatus = 'rejected';
    data = await repo.loadRoadmapProgress();
    expect(data[RoadmapSection.ielts].state, RoadmapProgressState.notTracked);
    expect((await cards.getCardStats('EXPANDED_TOPIC')).keys, contains(5));
    final reviewReads = f.requests.where((uri) => uri.path.endsWith('/vocabulary'));
    // One batch for all two CEFR / three IELTS source topics, per load.
    expect(reviewReads, hasLength(6));
    expect(reviewReads.every((uri) =>
        uri.queryParameters['select'] == 'id,lesson_id,review_status'), isTrue);
  });

  test('Missing reviewed binding cannot publish a zero or partial total',
      () async {
    final f = _CurrentVocabularyWire()..missingReview = true;
    addTearDown(f.client.dispose);
    final data = await MaterialProgressRepository(
      catalog: f.catalog, currentCatalogOnly: true, loadIpa: false,
    ).loadRoadmapProgress();
    expect(data[RoadmapSection.cefr].total, 2);
    expect(data[RoadmapSection.ielts].state, RoadmapProgressState.readFailed);
    expect(data[RoadmapSection.ielts].completed, isNull);
    expect(data[RoadmapSection.ielts].total, isNull);
  });

  test('Review ID from a different lesson cannot bind current progress',
      () async {
    final f = _CurrentVocabularyWire()..wrongLesson = true;
    addTearDown(f.client.dispose);
    final data = await MaterialProgressRepository(
      catalog: f.catalog, currentCatalogOnly: true, loadIpa: false,
    ).loadRoadmapProgress();
    expect(data[RoadmapSection.ielts].state, RoadmapProgressState.readFailed);
    expect(data[RoadmapSection.ielts].fraction, isNull);
  });

  test('Owner switch during current coverage invalidates the original lease',
      () async {
    final f = _CurrentVocabularyWire();
    addTearDown(f.client.dispose);
    final repo = MaterialProgressRepository(
        catalog: f.catalog, currentCatalogOnly: true, loadIpa: false);
    f.onReview = () {
      f.onReview = null;
      UserScope.instance.selectForTesting('roadmap-b');
      UserScope.instance.selectForTesting('roadmap-a');
    };
    await expectLater(repo.loadRoadmapProgress(),
        throwsA(isA<UserScopeException>()));
  });

  test('Changing release invalidates coverage; oversized release is not scanned',
      () async {
    for (final oversized in [false, true]) {
      final f = _CurrentVocabularyWire()
        ..changedRelease = !oversized
        ..tooManyLessons = oversized;
      addTearDown(f.client.dispose);
      final data = await MaterialProgressRepository(
        catalog: f.catalog, currentCatalogOnly: true, loadIpa: false,
      ).loadRoadmapProgress();
      expect(data[RoadmapSection.cefr].total, 2);
      expect(data[RoadmapSection.ielts].state, RoadmapProgressState.readFailed);
      expect(data[RoadmapSection.ielts].total, isNull);
      if (oversized) {
        expect(f.requests.where((uri) => uri.path.endsWith('/lessons') &&
            uri.queryParameters['course_id'] == 'eq.course-expanded_topic'), isEmpty);
      }
    }
  });

  test('Verified zero differs from an unknown total or unavailable data', () {
    final snapshot = RoadmapProgressSnapshot({
      RoadmapSection.cefr: RoadmapSectionProgress.count(
        RoadmapProgressUnit.deckCards,
        0,
      ),
      RoadmapSection.grammar: RoadmapSectionProgress.count(
        RoadmapProgressUnit.lessons,
        0,
        total: 5,
      ),
    });
    expect(snapshot.sections.length, 9);
    expect(snapshot[RoadmapSection.grammar].fraction, 0);
    expect(snapshot[RoadmapSection.cefr].fraction, isNull);
    expect(
      snapshot[RoadmapSection.listening].state,
      RoadmapProgressState.notTracked,
    );
    expect(snapshot[RoadmapSection.listening].completed, isNull);
  });

  test('Browsing does not count, answering a card twice counts once', () async {
    final cards = FlashcardProgressService();
    final repository = MaterialProgressRepository(
      flashcards: cards,
      loadIpa: false,
    );
    await cards.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 1);
    expect(
      (await repository.loadRoadmapProgress())[RoadmapSection.cefr].completed,
      0,
    );
    final word = EduWord(
      id: 2,
      title: 'Tube',
      viword: 'Ống',
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'A1',
    );
    for (var i = 0; i < 2; ++i) {
      await cards.recordStudyResponse(
        word: word,
        deckId: 'A1',
        totalCards: 2,
        cardIndex: 1,
        isMastered: false,
        studyMode: true,
        completesSession: false,
      );
    }
    final snapshot = await repository.loadRoadmapProgress();
    expect(snapshot[RoadmapSection.cefr].completed, 1);
    // Seen decks are not the entire CEFR catalog.
    expect(snapshot[RoadmapSection.cefr].fraction, isNull);
    expect(snapshot[RoadmapSection.ielts].completed, 0);
  });

  test(
    'Counts sentences per exercise; does not carry over to another owner',
    () async {
      final writer = WritingTranslationRepository.instance;
      await writer.markSentenceCompleted('buoc1-a', 0);
      await writer.markSentenceCompleted('buoc1-a', 0);
      await writer.markSentenceCompleted('buoc1-b', 0);
      final repository = MaterialProgressRepository(loadIpa: false);
      expect(
        (await repository.loadRoadmapProgress())[RoadmapSection.writing]
            .completed,
        2,
      );
      UserScope.instance.selectForTesting('roadmap-b');
      await expectLater(
        repository.loadRoadmapProgress(),
        throwsA(isA<UserScopeException>()),
      );
      final other = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(other[RoadmapSection.writing].completed, 0);
    },
  );

  for (final (name, first, second, expected) in [
    ('empty', <String>[], <String>[], 0),
    ('duplicates per exercise', ['0', '0'], ['0'], 2),
    ('malformed only', ['not-an-index'], <String>[], null),
    ('mixed malformed', ['0', '0', 'bad'], ['1'], null),
    ('mixed negative', ['0', '0'], ['1', '-1'], null),
  ]) {
    test('Writing aggregate preserves evidence: $name', () async {
      final key = UserScopedStorage().namespace!;
      final raw = jsonEncode({
        'schemaVersion': 1,
        'ownerId': 'roadmap-a',
        'values': {
          'writing_trans_progress_buoc1-a': first,
          'writing_trans_progress_buoc1-b': second,
        },
      });
      SharedPreferences.setMockInitialValues({key: raw});
      final snapshot = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      final writing = snapshot[RoadmapSection.writing];
      expect(snapshot[RoadmapSection.cefr].completed, 0);
      expect((await SharedPreferences.getInstance()).getString(key), raw);

      UserScope.instance.selectForTesting('roadmap-b');
      final other = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(other[RoadmapSection.writing].completed, 0);
      expect(
        writing.state,
        expected == null
            ? RoadmapProgressState.readFailed
            : RoadmapProgressState.countOnly,
      );
      expect(writing.completed, expected);
      expect(writing.fraction, isNull);
    });
  }

  test(
    'Malformed private storage is a read failure, not zero progress',
    () async {
      final key = UserScopedStorage().namespace!;
      SharedPreferences.setMockInitialValues({key: 'invalid'});
      final snapshot = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(
        snapshot[RoadmapSection.cefr].state,
        RoadmapProgressState.readFailed,
      );
      expect(
        snapshot[RoadmapSection.writing].state,
        RoadmapProgressState.readFailed,
      );
      expect(snapshot[RoadmapSection.writing].fraction, isNull);
    },
  );
}
