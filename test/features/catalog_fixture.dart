import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Bundled content served through the production Cloud contract in UI tests.
/// No network, real identity, or changes to the production data source.
void useCatalogFixture({
  List<Map<String, dynamic>>? grammarLessons,
  Object? Function(http.Request)? assessmentRpc,
}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final decoded =
        jsonDecode(File('assets/data/eduwords.json').readAsStringSync());
    final words = (decoded is Map ? decoded['data'] : decoded) as List;
    final levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    final catalogs = <String, List<dynamic>>{
      'cefr': [
        for (final level in levels)
          {
            'id': level,
            'title': 'Từ vựng $level',
            'words': words.where((word) => word['level'] == level).toList()
          }
      ],
      'grammar': publicCatalogContent(grammarLessons ??
              jsonDecode(
                  File('assets/data/grammar_lessons.json').readAsStringSync()))
          as List,
      'ielts_legacy':
          jsonDecode(File('assets/data/ielts_topics.json').readAsStringSync())
              as List,
      'ielts_open': jsonDecode(
              File('assets/data/ielts_open_topics.json').readAsStringSync())
          as List,
    };
    // Test fixture only: reuses the 19 bundled topics to exercise preview UI.
    catalogs['expanded_topic'] = catalogs['ielts_open']!;
    catalogs['expanded_cefr'] = [
      for (final topic in catalogs['cefr']!.take(4))
        {...topic as Map<String, dynamic>, 'title': 'CEFR-J ${topic['id']}'},
    ];
    await Supabase.initialize(
        url: 'https://catalog-fixture.invalid',
        publishableKey: 'fixture-public-key',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false),
        httpClient: MockClient((request) async {
          Object body = [];
          final assessment = assessmentRpc?.call(request);
          if (assessment != null) {
            body = assessment;
          } else if (request.url.path.endsWith('/courses')) {
            final ns = request.url.queryParameters['topic']!.split('.').last;
            body = [
              {
                'id': ns,
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state':
                      ns.startsWith('expanded_') ? 'pending_review' : 'ready',
                  'lesson_count': catalogs[ns]!.length
                })
              }
            ];
          } else if (request.url.path.endsWith('/rpc/get_catalog_lessons') ||
              request.url.path.endsWith('/lessons')) {
            final isGet = request.method == 'GET';
            final params = isGet
                ? request.url.queryParameters
                : jsonDecode(request.body) as Map<String, dynamic>;
            final ns = isGet
                ? (params['course_id'] as String).replaceFirst('eq.', '')
                : params['p_course_id'] as String;
            final data = catalogs[ns]!;
            var offset = isGet
                ? int.parse(params['offset'] as String? ?? '0')
                : params['p_offset'] as int;
            var limit = isGet
                ? int.parse(params['limit'] as String)
                : params['p_limit'] as int;
            if (isGet && params['id'] != null) {
              offset = int.parse((params['id'] as String).split('-').last);
              limit = 1;
            }
            body = [
              for (var i = offset; i < data.length && i < offset + limit; i++)
                {
                  'id': '$ns-$i',
                  'course_id': ns,
                  'title': data[i]['title'],
                  'order_index': i,
                  'content': jsonEncode({
                    'format': 'studydeck.catalog.lesson.v1',
                    'kind':
                        ns == 'grammar' ? 'grammar_lesson' : 'vocabulary_topic',
                    'external_id': data[i]['id'],
                    'payload': data[i]
                  })
                }
            ];
          }
          return http.Response(jsonEncode(body), 200,
              request: request,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));
  });
  tearDownAll(() => Supabase.instance.dispose());
}

/// Mirrors the public DTO: scoring keys stay server-side.
Object? publicCatalogContent(Object? value) {
  if (value is List) return value.map(publicCatalogContent).toList();
  if (value is Map) {
    return {
      for (final entry in value.entries)
        if (!const {
          'correctindex',
          'correctanswer',
          'answerkey',
          'explanation',
          'fulltranscript',
          'transcriptevidence',
        }.contains(entry.key
            .toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
            .toLowerCase()))
          entry.key: publicCatalogContent(entry.value),
    };
  }
  return value;
}
