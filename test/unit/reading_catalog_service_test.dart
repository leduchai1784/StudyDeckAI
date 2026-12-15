import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';

const fixtureItem = ReadingCatalogItem(
    id: 'fixture',
    title: 'Synthetic test',
    book: 10,
    number: 1,
    questionCount: 3);

void main() {
  test('catalog filters demo and pages with deterministic order', () async {
    final client = SupabaseClient('https://reading.invalid', 'public-fixture',
        httpClient: MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.queryParameters['category'],
          'eq.owner_reading_preview_v1');
      expect(request.url.queryParameters['offset'], '20');
      expect(request.url.queryParameters['limit'], '20');
      expect(request.url.queryParameters['order'], contains('book_series.asc'));
      return http.Response(
          jsonEncode([
            {
              'id': 'fixture',
              'title': 'Synthetic test',
              'book_series': 10,
              'test_number': 1,
              'total_questions': 3
            }
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json'});
    }));
    final rows =
        await ReadingCatalogService(client: client).listTests(offset: 20);
    expect(rows.single.id, 'fixture');
    await client.dispose();
  });

  for (final fault in [
    'none',
    'private',
    'incomplete',
    'duplicate',
    'order',
    'network',
    'ineligible'
  ]) {
    test('public reading transport $fault', () async {
      var questionCalls = 0;
      final client = SupabaseClient('https://reading.invalid', 'public-fixture',
          httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        final select = request.url.queryParameters['select']!;
        expect(select, isNot(contains('correct_answer')));
        expect(select, isNot(contains('explanation')));
        Object response;
        if (request.url.path.endsWith('/reading_tests')) {
          response = fault == 'ineligible'
              ? []
              : [
                  {'id': 'fixture'}
                ];
        } else if (request.url.path.endsWith('/reading_passages')) {
          response = [
            for (var i = 1; i <= 3; i++)
              {
                'id': 'p$i',
                'title': 'Passage $i',
                'part_number': i,
                'content_html': '<p>Fixture</p>'
              }
          ];
        } else {
          questionCalls++;
          if (fault == 'network') {
            return http.Response('{"message":"offline"}', 503,
                request: request);
          }
          response = [
            for (var i = 1; i <= (fault == 'incomplete' ? 2 : 3); i++)
              {
                'id': fault == 'duplicate' ? 'q1' : 'q$i',
                'passage_id': 'p$i',
                'question_number': fault == 'order' ? 4 - i : i,
                'question_text': 'Fixture prompt',
                'block_config': fault == 'private'
                    ? {
                        'nested': {'correct_answer': 'private'}
                      }
                    : {}
              }
          ];
        }
        return http.Response(jsonEncode(response), 200,
            request: request, headers: {'content-type': 'application/json'});
      }));
      final future =
          ReadingCatalogService(client: client).loadTest(fixtureItem);
      if (fault == 'none') {
        final passages = await future;
        expect(passages.length, 3);
        expect(passages.expand((p) => p.questions).length, 3);
      } else {
        await expectLater(
            future,
            throwsA(fault == 'network'
                ? isA<PostgrestException>()
                : isA<FormatException>()));
      }
      if (fault == 'ineligible') expect(questionCalls, 0);
      await client.dispose();
    });
  }
}
