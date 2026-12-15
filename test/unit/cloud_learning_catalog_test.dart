import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

Object? publicProjection(Object? value) {
  if (value is Map) {
    return {
      for (final e in value.entries)
        if (!{'correctIndex', 'explanation'}.contains(e.key))
          e.key: publicProjection(e.value)
    };
  }
  if (value is List) {
    return value.map(publicProjection).toList();
  }
  return value;
}

void main() {
  http.Response jsonResponse(http.Request request, String body, int status) =>
      http.Response(body, status,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
  List<Map<String, dynamic>> rowsFor(List<dynamic> payloads, String kind) => [
        for (var i = 0; i < payloads.length; i++)
          {
            'order_index': i,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': kind,
              'external_id': payloads[i]['id'],
              'payload': payloads[i]
            }),
          },
      ];

  test(
      'paginated public RPC preserves grammar IDs, theory and order without keys',
      () async {
    final payloads = publicProjection(jsonDecode(
        File('assets/data/grammar_lessons.json').readAsStringSync())) as List;
    final rows = rowsFor(payloads, 'grammar_lesson');
    final offsets = <int>[];
    final client = SupabaseClient('https://catalog.invalid', 'public-test',
        httpClient: MockClient((request) async {
      expect(request.method,
          request.url.path.endsWith('/courses') ? 'GET' : 'POST');
      if (request.url.path.endsWith('/courses')) {
        expect(request.url.queryParameters['topic'],
            'eq.studydeck.catalog.v1.grammar');
        return jsonResponse(
            request,
            jsonEncode([
              {
                'id': 'course-grammar',
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state': 'ready',
                  'lesson_count': 31
                })
              }
            ]),
            200);
      }
      expect(request.url.path, '/rest/v1/rpc/get_catalog_lessons');
      final page = jsonDecode(request.body) as Map<String, dynamic>;
      expect(page['p_course_id'], 'course-grammar');
      final offset = page['p_offset'] as int;
      final limit = page['p_limit'] as int;
      offsets.add(offset);
      return jsonResponse(
          request, jsonEncode(rows.skip(offset).take(limit).toList()), 200);
    }));
    final catalog = CloudLearningCatalog(client: client);
    expect(await catalog.load('grammar'), payloads);
    expect(offsets, [0, 10, 20, 30]);
    expect(await catalog.load('grammar'), payloads);
    expect(offsets.length, 4);
    await client.dispose();
  });

  test('Word Atlas transport retains 380 original IDs beyond int32', () async {
    final topics = jsonDecode(
        File('assets/data/ielts_open_topics.json').readAsStringSync()) as List;
    final rows = rowsFor(topics, 'vocabulary_topic');
    final client = SupabaseClient('https://catalog.invalid', 'public-test',
        httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/courses')) {
        return jsonResponse(
            request,
            jsonEncode([
              {
                'id': 'course',
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state': 'ready',
                  'lesson_count': 19
                })
              }
            ]),
            200);
      }
      expect(request.method, 'GET');
      expect(request.url.path, '/rest/v1/lessons');
      expect(request.url.queryParameters['course_id'], 'eq.course');
      expect(request.url.queryParameters['order'],
          'order_index.asc.nullslast,id.asc.nullslast');
      expect(request.url.queryParameters['select'], 'id,order_index,content');
      final offset = int.parse(request.url.queryParameters['offset']!);
      expect(request.url.queryParameters['limit'], '10');
      return jsonResponse(
          request, jsonEncode(rows.skip(offset).take(10).toList()), 200);
    }));
    final result =
        await CloudLearningCatalog(client: client).load('ielts_open');
    expect(result, topics);
    final words = result.expand((t) => t['words'] as List).toList();
    expect(words.length, 380);
    expect(words.every((w) => (w['id'] as int) > 2147483647), isTrue);
    await client.dispose();
  });

  test('unapproved namespaces never issue a database request', () async {
    final client = SupabaseClient('https://catalog.invalid', 'public-test',
        httpClient: MockClient((request) async {
      fail('Unapproved namespace requested');
    }));
    for (final namespace in ['expanded_cefr', 'expanded_topic', 'unknown']) {
      await expectLater(CloudLearningCatalog(client: client).load(namespace),
          throwsArgumentError);
    }
    await client.dispose();
  });

  for (final namespace in ['expanded_topic', 'expanded_cefr']) {
    test('$namespace preview is labelled and cached, without promoting release',
        () async {
      var calls = 0;
      final client = SupabaseClient('https://catalog.invalid', 'public-test',
          httpClient: MockClient((request) async {
        calls++;
        if (request.url.path.endsWith('/courses')) {
          expect(request.url.queryParameters['topic'],
              'eq.studydeck.catalog.v1.$namespace');
          return jsonResponse(
              request,
              jsonEncode([
                {
                  'id': 'preview',
                  'description': jsonEncode({
                    'format': 'studydeck.catalog.release.v1',
                    'state': 'pending_review',
                    'lesson_count': 1,
                    'app_ready': false,
                    'expert_approved': false,
                  }),
                }
              ]),
              200);
        }
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/lessons');
        return jsonResponse(
            request,
            jsonEncode(rowsFor([
              {'id': 'topic-one', 'words': []}
            ], 'vocabulary_topic')),
            200);
      }));
      final catalog = CloudLearningCatalog(client: client);
      final load = namespace == 'expanded_topic'
          ? catalog.expandedTopicPreview
          : catalog.expandedCefrPreview;
      final topics = await load();
      expect(topics.single['catalog_preview'], true);
      expect(await load(), topics);
      expect(calls, 2);
      await client.dispose();
    });
  }

  for (final state in ['loading', 'withdrawn', 'pending_review']) {
    test('release state $state is rejected without requesting lessons',
        () async {
      var calls = 0;
      final client = SupabaseClient('https://catalog.invalid', 'public-test',
          httpClient: MockClient((request) async {
        calls++;
        return jsonResponse(
            request,
            jsonEncode([
              {
                'id': 'course',
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state': state,
                  'lesson_count': 1
                })
              }
            ]),
            200);
      }));
      await expectLater(CloudLearningCatalog(client: client).load('grammar'),
          throwsFormatException);
      expect(calls, 1);
      await client.dispose();
    });
  }

  for (final namespace in ['grammar', 'cefr']) {
    for (final fault in ['incomplete', 'duplicate', 'order', 'network']) {
      test(
          '$namespace $fault response fails instead of returning partial or fixture content',
          () async {
        final rows = rowsFor([
          {'id': 'one'},
          {'id': fault == 'duplicate' ? 'one' : 'two'}
        ], namespace == 'grammar' ? 'grammar_lesson' : 'vocabulary_topic');
        if (fault == 'order') rows[1]['order_index'] = 9;
        final client = SupabaseClient('https://catalog.invalid', 'public-test',
            httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/courses')) {
            return jsonResponse(
                request,
                jsonEncode([
                  {
                    'id': 'course',
                    'description': jsonEncode({
                      'format': 'studydeck.catalog.release.v1',
                      'state': 'ready',
                      'lesson_count': 2
                    })
                  }
                ]),
                200);
          }
          if (fault == 'network') {
            return jsonResponse(request, '{"message":"offline"}', 503);
          }
          return jsonResponse(
              request,
              jsonEncode(fault == 'incomplete' ? rows.take(1).toList() : rows),
              200);
        }));
        await expectLater(
            CloudLearningCatalog(client: client).load(namespace),
            throwsA(fault == 'network'
                ? isA<PostgrestException>()
                : isA<FormatException>()));
        await client.dispose();
      });
    }
  }
}
