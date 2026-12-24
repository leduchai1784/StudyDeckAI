import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';

Map<String, dynamic> prompt(String id) => {
      'id': id,
      'taskType': 'task2',
      'category': 'opinion',
      'categoryLabel': 'Opinion',
      'title': id,
      'promptText': 'Discuss education.',
      'minWords': 250,
      'timeMinutes': 40,
      'sampleEssayBand8': 'Reference essay.',
      'usefulVocab': [],
    };

void main() {
  late SupabaseClient client;
  late WritingCatalogRepository repository;
  late List<Map<String, dynamic>> payloads;
  String state = 'ready';
  int expected = 2;
  int courseRequests = 0;
  bool fail = false;
  bool duplicate = false;
  bool wrongKind = false;
  String catalogKind = 'writing_prompts';
  setUp(() {
    state = 'ready';
    expected = 2;
    courseRequests = 0;
    fail = false;
    duplicate = false;
    wrongKind = false;
    catalogKind = 'writing_prompts';
    payloads = [prompt('p1'), prompt('p2')];
    client = SupabaseClient('https://example.supabase.co', 'public-key',
        httpClient: MockClient((request) async {
      if (fail) {
        return http.Response('{"message":"offline"}', 400,
            request: request, headers: {'content-type': 'application/json'});
      }
      if (request.url.path.endsWith('/courses')) {
        courseRequests++;
        return http.Response(
            jsonEncode([
              {
                'id': 'course',
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state': state,
                  'usage': 'reference_study',
                  'lesson_count': expected,
                })
              }
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
      expect(request.url.queryParameters['order'], contains('order_index.asc'));
      expect(request.url.queryParameters['order'], contains('id.asc'));
      final limit = int.parse(request.url.queryParameters['limit'] ?? '10');
      return http.Response(
          jsonEncode([
            for (var i = offset; i < payloads.length && i < offset + limit; i++)
              {
                'order_index': i,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': wrongKind ? 'grammar' : catalogKind,
                  'external_id': duplicate ? 'p1' : payloads[i]['id'],
                  'payload':
                      duplicate ? {...payloads[i], 'id': 'p1'} : payloads[i]
                }),
              }
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    repository = WritingCatalogRepository(client: client, pageSize: 1);
  });
  tearDown(() async => client.dispose());
  test('public transport paginates and models never invent popularity',
      () async {
    final models = await repository.getPrompts();
    expect(models.map((p) => p.id), ['p1', 'p2']);
    expect(models.every((p) => p.viewsCount == 0), isTrue);
    expect(models.first.toJson()['viewsCount'], isNull);
    await repository.getPrompts();
    expect(courseRequests, 1);
  });
  test('concurrent callers share one download', () async {
    await Future.wait([repository.getPrompts(), repository.getPrompts()]);
    expect(courseRequests, 1);
  });
  test('unpublished release is rejected', () async {
    state = 'pending_upload';
    await expectLater(repository.getPrompts(), throwsFormatException);
  });
  test('incomplete page is rejected and not cached', () async {
    expected = 3;
    await expectLater(repository.getPrompts(), throwsFormatException);
    expected = 2;
    expect((await repository.getPrompts()).length, 2);
    expect(courseRequests, 2);
  });
  test('duplicate identities rejected', () async {
    duplicate = true;
    await expectLater(repository.getPrompts(), throwsFormatException);
  });
  test('wrong content kind rejected', () async {
    wrongKind = true;
    await expectLater(repository.getPrompts(), throwsFormatException);
  });
  test('network failure never silently falls back to bundled content',
      () async {
    fail = true;
    await expectLater(
        repository.getPrompts(), throwsA(isA<PostgrestException>()));
    fail = false;
    expect((await repository.getPrompts()).length, 2);
  });
  test('translation Cloud failure and retry never invoke the fixture loader',
      () async {
    var fixtureReads = 0;
    WritingTranslationRepository.fixtureLoaderForTesting = (_) async {
      fixtureReads++;
      throw StateError('Cloud must never call this loader');
    };
    addTearDown(
        () => WritingTranslationRepository.fixtureLoaderForTesting = null);
    catalogKind = 'writing_translation';
    expected = 1;
    payloads = [
      {
        'id': 'buoc1-cloud-fixture',
        'exercise_id': 'buoc1-cloud-fixture',
        'title': 'Cloud fixture',
        'sentences': [
          {'vi': 'Tôi học.', 'hint': 'study', 'answer': 'I study.'},
        ],
      },
    ];
    fail = true;
    final translations =
        WritingTranslationRepository(catalog: repository, useCloud: true);
    await expectLater(
        translations.getExercisesByStep(1), throwsA(isA<PostgrestException>()));
    expect(fixtureReads, 0);

    fail = false;
    final rows = await translations.getExercisesByStep(1);
    expect(rows.single.exerciseId, 'buoc1-cloud-fixture');
    expect(fixtureReads, 0);
  });
  test('unsupported namespace/page/step fail before transport', () async {
    await expectLater(repository.load('grammar'), throwsArgumentError);
    await expectLater(
        WritingCatalogRepository(client: client, pageSize: 0).getPrompts(),
        throwsArgumentError);
    await expectLater(
        WritingTranslationRepository(useCloud: false).getExercisesByStep(0),
        throwsArgumentError);
    expect(courseRequests, 0);
  });
}
