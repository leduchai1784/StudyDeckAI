import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

// Synthetic transport fixture: approvals are separate server-owned rows.
class ApprovedCatalogFixture {
  String status = 'approved';
  bool missing = false, badBinding = false, failReviews = false;
  int reviewReads = 0;
  final requests = <Uri>[];
  late final client = SupabaseClient(
      'https://approved-catalog.invalid', 'public',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
    requests.add(request.url);
    final q = request.url.queryParameters;
    Object response;
    if (request.url.path.endsWith('/courses')) {
      final ns = q['topic']!.split('.').last;
      response = [
        {
          'id': 'course-$ns',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': ns.startsWith('expanded') ? 'pending_review' : 'ready',
            'lesson_count': 1,
          }),
        }
      ];
    } else if (request.url.path.endsWith('/vocabulary')) {
      reviewReads++;
      if (failReviews) {
        return http.Response('{"message":"offline"}', 503, request: request);
      }
      final ns = q['lesson_id']!.replaceFirst('eq.lesson-', '');
      expect(q['select'], 'id,review_status');
      expect(q['id'], contains('v-$ns'));
      response = missing
          ? []
          : [
              {'id': 'v-$ns', 'review_status': status}
            ];
    } else {
      final ns = q['course_id']!.replaceFirst('eq.course-', '');
      final title = ns.contains('cefr') ? 'CEFR A1' : 'Environment';
      final id = ns == 'cefr'
          ? 'A1'
          : ns == 'expanded_cefr'
              ? 'CEFR_A1'
              : 'environment';
      response = [
        {
          'id': 'lesson-$ns',
          'title': title,
          'course_id': 'course-$ns',
          'order_index': 0,
          if (q['select']!.contains('content'))
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'vocabulary_topic',
              'external_id': id,
              'vocabulary_bindings': [
                {
                  'original_id': badBinding
                      ? 99
                      : ns == 'cefr'
                          ? 1
                          : 2,
                  'vocabulary_id': 'v-$ns'
                }
              ],
              'payload': {
                'id': id,
                'title': title,
                'words': [
                  {
                    'id': ns == 'cefr' ? 1 : 2,
                    'title': 'word-$ns',
                    'viword': 'nghĩa fixture',
                    'description': 'Fixture definition',
                    'part_of_speech': 'noun',
                    'transcription': '/wɜːd/',
                    'example': 'A fixture example.',
                    'review_status': 'pending',
                  }
                ],
              },
            }),
        }
      ];
    }
    return http.Response(jsonEncode(response), 200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }));
  late final catalog = CloudLearningCatalog(client: client);
}

void main() {
  late ApprovedCatalogFixture f;
  setUp(() => f = ApprovedCatalogFixture());
  tearDown(() => f.client.dispose());

  test(
      'approved IELTS topic unlocks existing study without editing source flags',
      () async {
    final summary =
        (await f.catalog.vocabularyPage(VocabularyCollection.expandedTopic))
            .items
            .single;
    final topic = await f.catalog.vocabularyTopic(summary);
    expect(topic['catalog_preview'], false);
    expect(topic['catalog_owner_approved'], true);
    expect((topic['words'] as List).single['id'], 2);
    expect((topic['words'] as List).single['review_status'], 'approved');
    expect((topic['words'] as List).single['source_review_status'], 'pending');
    expect(f.reviewReads, 1);
  });

  test('combined CEFR keeps both sources and opens only when both are approved',
      () async {
    final summary = (await f.catalog.combinedCefrPage()).items.single;
    final topic = await f.catalog.vocabularyTopic(summary);
    expect(topic['id'], 'A1');
    expect(topic['catalog_preview'], false);
    expect((topic['words'] as List).map((w) => w['id']), [1, 2]);
    expect(f.reviewReads, 2);
  });

  for (final state in ['pending', 'rejected', 'missing']) {
    test('$state server approval keeps study closed', () async {
      f.status = state == 'missing' ? 'approved' : state;
      f.missing = state == 'missing';
      final summary =
          (await f.catalog.vocabularyPage(VocabularyCollection.expandedTopic))
              .items
              .single;
      final topic = await f.catalog.vocabularyTopic(summary);
      expect(topic['catalog_preview'], true);
      expect(topic['catalog_owner_approved'], false);
    });
  }

  test(
      'approval revocation is checked again despite unchanged release and cache',
      () async {
    final summary =
        (await f.catalog.vocabularyPage(VocabularyCollection.expandedTopic))
            .items
            .single;
    expect(
        (await f.catalog.vocabularyTopic(summary))['catalog_preview'], false);
    f.status = 'rejected';
    expect((await f.catalog.vocabularyTopic(summary))['catalog_preview'], true);
    expect(f.reviewReads, 2);
  });

  test('a mismatched original-ID binding never opens study', () async {
    f.badBinding = true;
    final summary =
        (await f.catalog.vocabularyPage(VocabularyCollection.expandedTopic))
            .items
            .single;
    await expectLater(
        f.catalog.vocabularyTopic(summary), throwsFormatException);
  });

  test('review request failure is surfaced and is never treated as approval',
      () async {
    f.failReviews = true;
    final summary =
        (await f.catalog.vocabularyPage(VocabularyCollection.expandedTopic))
            .items
            .single;
    await expectLater(
        f.catalog.vocabularyTopic(summary), throwsA(isA<PostgrestException>()));
  });
}
