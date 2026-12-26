import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final task2 = WritingMockData.prompts
      .firstWhere((prompt) => prompt.taskType == WritingTaskType.task2);
  final previews = WritingMockData.prompts
      .where((prompt) => prompt.taskType == WritingTaskType.task1)
      .map((prompt) => prompt.toJson())
      .toList();
  late List<Map<String, dynamic>> rows;
  var courseReads = 0, lessonReads = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://writing-first-lesson-fixture.invalid',
      publishableKey: 'fixture-public-key',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        Object body;
        if (request.url.path.endsWith('/courses')) {
          courseReads++;
          expect(request.url.queryParameters['topic'],
              'eq.studydeck.catalog.v1.writing_prompts');
          body = [
            {
              'id': 'writing-course',
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': 'ready',
                'usage': 'reference_study',
                'lesson_count': rows.length,
              }),
            },
          ];
        } else if (request.url.path.endsWith('/lessons')) {
          lessonReads++;
          final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
          final limit = int.parse(request.url.queryParameters['limit'] ?? '10');
          body = [
            for (var i = offset; i < rows.length && i < offset + limit; i++)
              {
                'id': 'lesson-$i',
                'order_index': i,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': 'writing_prompts',
                  'external_id': rows[i]['id'],
                  'payload': rows[i],
                }),
              },
          ];
        } else {
          fail('Unexpected fixture request: ${request.url.path}');
        }
        return http.Response(jsonEncode(body), 200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    WritingCatalogRepository.instance.clearCache();
    courseReads = 0;
    lessonReads = 0;
  });

  test('reordered current writing catalog suggests playable text Task 2',
      () async {
    expect(previews, isNotEmpty);
    rows = [
      ...previews,
      {
        ...task2.toJson(),
        'id': 'image-required-fixture',
        'imageUrl': 'https://fixture.invalid/not-a-verified-chart.png',
      },
      {
        ...task2.toJson(),
        'id': 'empty-prompt-fixture',
        'promptText': ' ',
      },
      {
        ...task2.toJson(),
        'id': 'builder-fixture',
        'taskType': 'builder',
      },
      task2.toJson(),
    ];
    final result =
        await FirstLessonService().suggest(PracticePriority.writing);
    expect(result?.id, task2.id);
    expect(result?.route, '/writing/practice');
    final extra = result!.extra as Map;
    expect(extra['prompt'], isA<WritingPrompt>());
    expect((extra['prompt'] as WritingPrompt).id, task2.id);
    expect(courseReads, 1);
    expect(lessonReads, greaterThan(0));
  });

  test('Task 1-only catalog abstains, including unverified visual URLs',
      () async {
    expect(previews, isNotEmpty);
    rows = [
      ...previews,
      {
        ...previews.first,
        'id': 'unverified-visual-fixture',
        'imageUrl': 'https://fixture.invalid/chart.png',
      },
    ];
    expect(await FirstLessonService().suggest(PracticePriority.writing), isNull);
    expect(courseReads, 1);
    expect(lessonReads, greaterThan(0));
  });
}
