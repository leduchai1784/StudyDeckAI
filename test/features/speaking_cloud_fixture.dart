// Explicit test transport only. Production never falls back to these assets.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/services/speaking_service.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';

http.Client speakingFixture(
    {String Function()? fault, List<http.Request>? requests}) {
  final rows = <Map<String, dynamic>>[];
  for (final name in SpeakingService.inventories.keys) {
    final data =
        jsonDecode(File('assets/data/$name').readAsStringSync()) as List;
    final prefix = name.contains('compulsory')
        ? 'speaking_p1_compulsory_'
        : name.contains('part2_3')
            ? 'speaking_p23_t'
            : 'speaking_p1_t';
    for (final topic in data) {
      rows.add({
        'order_index': rows.length,
        'content': jsonEncode({
          'format': 'studydeck.catalog.lesson.v1',
          'kind': 'speaking_forecast_topic',
          'external_id': '$prefix${topic['topicNumber']}',
          'source_file': name,
          'payload': topic,
        })
      });
    }
  }
  return MockClient((request) async {
    requests?.add(request);
    final mode = fault?.call();
    Object body;
    if (mode == 'network') {
      return http.Response('{"message":"unavailable"}', 503,
          request: request, headers: {'content-type': 'application/json'});
    }
    if (request.url.path.endsWith('/courses')) {
      body = [
        {
          'id': 'fixture',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': mode == 'unready' ? 'loading' : 'ready',
            'lesson_count': 112,
            'question_count': 576,
          })
        }
      ];
    } else {
      final offset = int.parse(request.url.queryParameters['offset']!);
      var page = rows
          .skip(offset)
          .take(20)
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      if (mode == 'missing') page = page.take(1).toList();
      if (offset == 0 && mode == 'order') page[0]['order_index'] = 99;
      if (offset == 0 && mode == 'duplicate') {
        page[1]['content'] = page[0]['content'];
      }
      if (offset == 100 && mode == 'cue') {
        final envelope = jsonDecode(page[0]['content']) as Map;
        envelope['payload']['cueCardPrompts'] = [];
        page[0]['content'] = jsonEncode(envelope);
      }
      body = page;
    }
    return http.Response(jsonEncode(body), 200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
}

void useSpeakingFixture({String Function()? fault}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'https://speaking-fixture.invalid',
        publishableKey: 'public-test-fixture',
        httpClient: speakingFixture(fault: fault),
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false));
    SpeakingForecastRepository.clearCache();
  });
  tearDownAll(() => Supabase.instance.dispose());
}
