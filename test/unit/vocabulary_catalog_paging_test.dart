import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

// Synthetic local catalog wire fixture; never a production content source.
class CatalogWireFixture {
  String title(String course, int index) => course.contains('cefr')
      ? 'CEFR ${['A1', 'A2', 'B1', 'B2', 'C1', 'C2'][index]}'
      : 'Topic $index';
  int count = 3, detailCalls = 0;
  bool failDetail = false,
      truncate = false,
      duplicate = false,
      pendingWord = false;
  bool omitTitle = false;
  Object? wordIdOverride;
  String? badBinding;
  String version = 'fixture-v1';
  bool changedRelease = false;
  Completer<void>? hold;
  final entered = Completer<void>();
  final requests = <Uri>[];
  late final client = SupabaseClient(
      'https://catalog-paging.invalid', 'test-public',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
    requests.add(request.url);
    final query = request.url.queryParameters;
    Object response;
    if (request.url.path.endsWith('/courses')) {
      final ns = query['topic']!.split('.').last;
      response = [
        {
          'id': 'course-$ns',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': changedRelease
                ? 'revoked'
                : ns.startsWith('expanded_')
                    ? 'pending_review'
                    : 'ready',
            'lesson_count': count,
            'source_sha256': version,
          })
        }
      ];
    } else if (query['select']!.contains('content')) {
      detailCalls++;
      if (!entered.isCompleted) entered.complete();
      await hold?.future;
      if (failDetail) {
        return http.Response('{"message":"fixture unavailable"}', 400,
            request: request);
      }
      final course = query['course_id']!.replaceFirst('eq.', '');
      final id = query['id']!.replaceFirst('eq.', '');
      final index = int.parse(id.split('-').last);
      final payloadId = course.contains('cefr')
          ? '${course.contains('expanded_') ? 'CEFR_' : ''}${[
              'A1',
              'A2',
              'B1',
              'B2',
              'C1',
              'C2'
            ][index]}'
          : 'topic-$index';
      response = [
        {
          'id': badBinding == 'lesson' ? 'other-lesson' : id,
          'course_id': badBinding == 'course' ? 'other-course' : course,
          'order_index': badBinding == 'order' ? 99 : index,
          'content': jsonEncode({
            'format': 'studydeck.catalog.lesson.v1',
            'kind': 'vocabulary_topic',
            'external_id': badBinding == 'external' ? 'wrong' : payloadId,
            'payload': {
              'id': payloadId,
              'title': badBinding == 'title' ? 'Other' : title(course, index),
              'words': [
                for (var word = 0; word < 2; word++)
                  {
                    'id': wordIdOverride ?? index * 10 + word,
                    if (!omitTitle) 'title': 'fixture-$index-$word',
                    'viword': 'nghĩa fixture',
                    'description': 'A complete local fixture.',
                    'part_of_speech': 'n.',
                    'transcription': '/fixture/',
                    'example': 'This is a fixture.',
                    if (pendingWord) 'review_status': 'pending',
                  }
              ]
            }
          }),
        }
      ];
    } else {
      expect(query['select'], 'id,title,order_index');
      final offset = int.parse(query['offset'] ?? '0');
      final limit = int.parse(query['limit'] ?? '2');
      response = [
        for (var i = offset; i < count && i < offset + limit; i++)
          {
            'id': 'lesson-${duplicate ? 0 : i}',
            'title': title(query['course_id']!, i),
            'order_index': i,
          }
      ];
      if (truncate) response = [];
    }
    return http.Response(jsonEncode(response), 200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }));
  CloudLearningCatalog catalog({int cacheTopics = 2, int cacheWords = 1000}) =>
      CloudLearningCatalog(
          client: client,
          pageSize: 2,
          maxCachedTopics: cacheTopics,
          maxCachedWords: cacheWords);
}

void main() {
  late CatalogWireFixture f;
  setUp(() => f = CatalogWireFixture());
  tearDown(() => f.client.dispose());
  test('combined CEFR lists metadata only and lazily merges selected sources',
      () async {
    final catalog = f.catalog();
    final page = await catalog.combinedCefrPage();
    expect(page.totalTopics, 3);
    expect(page.items.map((s) => s.title), ['CEFR A1', 'CEFR A2']);
    expect(page.nextOffset, 2);
    expect(page.items.first.sources, hasLength(2));
    expect(f.detailCalls, 0);
    final last = await catalog.combinedCefrPage(offset: 2);
    expect(last.items.single.title, 'CEFR B1');
    final detail = await catalog.vocabularyTopic(page.items.first);
    expect(f.detailCalls, 2);
    expect(detail['id'], 'A1');
    expect(detail['catalog_preview'], true);
    expect(detail['catalog_show_review_status'], false);
    expect(detail['words'], hasLength(2));
    expect(detail['catalog_source_topics'], hasLength(2));
    await catalog.vocabularyTopic(page.items.first);
    expect(f.detailCalls, 2);
    f.changedRelease = true;
    await expectLater(
        catalog.vocabularyTopic(page.items.first), throwsFormatException);
  });
  test('CEFR filters missing titles while other catalogs retain validation',
      () async {
    f.omitTitle = true;
    final catalog = f.catalog();
    for (final collection in [
      VocabularyCollection.cefr,
      VocabularyCollection.expandedCefr
    ]) {
      final summary = (await catalog.vocabularyPage(collection)).items.first;
      expect((await catalog.vocabularyTopic(summary))['words'], isEmpty);
    }
    final other =
        (await catalog.vocabularyPage(VocabularyCollection.expandedTopic))
            .items
            .first;
    await expectLater(catalog.vocabularyTopic(other), throwsFormatException);
  });
  test('CEFR never hides malformed identity by completeness filtering',
      () async {
    f.omitTitle = true;
    f.wordIdOverride = 'invalid-id';
    final catalog = f.catalog();
    final summary =
        (await catalog.vocabularyPage(VocabularyCollection.cefr)).items.first;
    await expectLater(catalog.vocabularyTopic(summary), throwsFormatException);
  });
  test(
      'summary transport never selects content/words and pages exact inventory',
      () async {
    final c = f.catalog();
    final page = await c.vocabularyPage(VocabularyCollection.cefr);
    expect(page.items.map((x) => x.lessonId), ['lesson-0', 'lesson-1']);
    expect(page.nextOffset, 2);
    final last = await c.vocabularyPage(VocabularyCollection.cefr, offset: 2);
    expect(last.items.single.lessonId, 'lesson-2');
    expect(last.nextOffset, isNull);
    expect(
        f.requests.where((r) => r.path.endsWith('/lessons')).every((r) =>
            r.queryParameters['order'] ==
            'order_index.asc.nullslast,id.asc.nullslast'),
        isTrue);
    expect(f.detailCalls, 0);
    expect(c.cachedWordCount, 0);
    expect(
        f.requests.where((x) => x.path.endsWith('/lessons')).every(
            (x) => x.queryParameters['select'] == 'id,title,order_index'),
        isTrue);
  });
  test('selected detail binds identity, retains source IDs and freezes cache',
      () async {
    final c = f.catalog();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    final topic = await c.vocabularyTopic(s);
    expect(topic['id'], 'A1');
    expect(topic['catalog_lesson_id'], 'lesson-0');
    expect((topic['words'] as List).first['id'], 0);
    expect(topic['catalog_preview'], isFalse);
    expect(() => topic['catalog_preview'] = true, throwsUnsupportedError);
    expect(() => ((topic['words'] as List).first as Map)['id'] = 42,
        throwsUnsupportedError);
    expect(await c.vocabularyTopic(s), same(topic));
    expect(f.detailCalls, 1);
  });
  for (final field in ['course', 'lesson', 'external', 'order', 'title']) {
    test('rejects wrong $field binding', () async {
      final c = f.catalog();
      final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
      f.badBinding = field;
      await expectLater(c.vocabularyTopic(s), throwsFormatException);
      expect(c.cachedTopicCount, 0);
    });
  }
  test('coalesces concurrent detail reads and allows retry after failure',
      () async {
    final c = f.catalog();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    f.hold = Completer<void>();
    f.failDetail = true;
    final a = c.vocabularyTopic(s);
    await f.entered.future;
    final b = c.vocabularyTopic(s);
    final checks = Future.wait([
      expectLater(a, throwsA(isA<PostgrestException>())),
      expectLater(b, throwsA(isA<PostgrestException>()))
    ]);
    f.hold!.complete();
    await checks;
    expect(f.detailCalls, 1);
    f.hold = null;
    f.failDetail = false;
    expect(await c.vocabularyTopic(s), isNotEmpty);
    expect(f.detailCalls, 2);
  });
  test(
      'clearCache invalidates in-flight reads and cannot repopulate stale cache',
      () async {
    final c = f.catalog();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    f.hold = Completer<void>();
    final task = c.vocabularyTopic(s);
    await f.entered.future;
    final rejected = expectLater(task, throwsStateError);
    c.clearCache();
    f.hold!.complete();
    await rejected;
    expect(c.cachedTopicCount, 0);
    f.hold = null;
    await c.vocabularyTopic(s);
    expect(f.detailCalls, 2);
  });
  test(
      'LRU enforces both topic and word budgets; oversize details are not cached',
      () async {
    final c = f.catalog(cacheWords: 3);
    final page = await c.vocabularyPage(VocabularyCollection.cefr);
    await c.vocabularyTopic(page.items.first);
    await c.vocabularyTopic(page.items.last);
    expect(c.cachedTopicCount, 1);
    expect(c.cachedWordCount, 2);
    await c.vocabularyTopic(page.items.first);
    expect(f.detailCalls, 3);
    final tiny = f.catalog(cacheWords: 1);
    await tiny.vocabularyTopic(page.items.first);
    expect(tiny.cachedTopicCount, 0);
    expect(tiny.cachedWordCount, 0);
  });
  test('cached detail still rechecks current release eligibility', () async {
    final c = f.catalog();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    await c.vocabularyTopic(s);
    f.changedRelease = true;
    await expectLater(c.vocabularyTopic(s), throwsFormatException);
    expect(f.detailCalls, 1);
  });
  test('changed release while detail loads cannot cache or display it',
      () async {
    final c = f.catalog();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    f.hold = Completer<void>();
    final task = c.vocabularyTopic(s);
    await f.entered.future;
    final rejected = expectLater(task, throwsFormatException);
    f.version = 'changed';
    f.hold!.complete();
    await rejected;
    expect(c.cachedTopicCount, 0);
  });
  test('truncated/duplicate pages rejected; explicit empty release is empty',
      () async {
    final c = f.catalog();
    f.truncate = true;
    await expectLater(
        c.vocabularyPage(VocabularyCollection.cefr), throwsFormatException);
    f.truncate = false;
    f.duplicate = true;
    await expectLater(
        c.vocabularyPage(VocabularyCollection.cefr), throwsFormatException);
    f.duplicate = false;
    f.count = 0;
    final page = await c.vocabularyPage(VocabularyCollection.cefr);
    expect(page.items, isEmpty);
    expect(page.totalTopics, 0);
    expect(page.nextOffset, isNull);
  });
  test(
      'Open, expanded and individual pending words never become study eligible',
      () async {
    final c = f.catalog();
    for (final collection in [
      VocabularyCollection.ieltsOpen,
      VocabularyCollection.expandedCefr,
      VocabularyCollection.expandedTopic
    ]) {
      final s = (await c.vocabularyPage(collection)).items.first;
      expect((await c.vocabularyTopic(s))['catalog_preview'], isTrue);
    }
    f.pendingWord = true;
    c.clearCache();
    final s = (await c.vocabularyPage(VocabularyCollection.cefr)).items.first;
    expect((await c.vocabularyTopic(s))['catalog_preview'], isTrue);
  });
}
