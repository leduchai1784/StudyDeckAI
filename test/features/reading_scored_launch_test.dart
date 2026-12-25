import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Minimal synthetic public DTO: only enough data to enable the real scored
// CTA. No exam keys, explanations, or existing private-source material.
const _item = ReadingCatalogItem(
    id: 'cam-15-4',
    title: 'Synthetic launch fixture',
    book: 15,
    number: 4,
    questionCount: 40);
const _attempt = 'd113c095-9b9b-45dc-8830-f4a90007db17';

final _parts = [
  for (var part = 1; part <= 3; part++)
    ReadingCatalogPassage(
      id: 'fixture-part-$part',
      title: 'Synthetic passage $part',
      part: part,
      html: '<p>Public fixture passage $part.</p>',
      questions: [
        for (var n = (part - 1) * 13 + 1; n <= (part == 3 ? 40 : part * 13); n++)
          {
            'id': '${_item.id}_q$n',
            'question_number': n,
            'question_type': 'fill-blank',
            'question_text': 'Fixture prompt $n',
          },
      ],
    ),
];

class _Catalog extends ReadingCatalogService {
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [_item];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async =>
      _parts;
}

class _Server {
  _Server() {
    client = SupabaseClient('https://reading-launch.invalid', 'fixture-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(_handle));
    service = AssessmentService(client);
  }

  late final SupabaseClient client;
  late final AssessmentService service;
  final calls = <String>[];
  final submissionKeys = <String>[];
  bool failBeginOnce = false;

  Future<http.Response> _handle(http.Request request) async {
    final name = request.url.pathSegments.last;
    calls.add(name);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    http.Response reply(Object value, [int status = 200]) =>
        http.Response(jsonEncode(value), status, request: request,
            headers: {'content-type': 'application/json'});

    switch (name) {
      case 'get_reading_full_exam':
        expect(body, {'p_test_id': _item.id});
        return reply({
          'resource_id': _item.id,
          'kind': 'reading',
          'sections': [
            for (final passage in _parts)
              {'id': passage.id, 'title': passage.title, 'body': passage.html},
          ],
          'questions': [
            for (final passage in _parts)
              for (final row in passage.questions)
                {
                  'id': row['id'],
                  'number': row['question_number'],
                  'type': row['question_type'],
                  'prompt': row['question_text'],
                },
          ],
        });
      case 'begin_reading_full_exam':
        expect(body['p_test_id'], _item.id);
        submissionKeys.add(body['p_submission_key'] as String);
        if (failBeginOnce) {
          failBeginOnce = false;
          return reply({'code': '55000', 'message': 'Begin offline'}, 400);
        }
        return reply(_attempt);
      default:
        fail('Unexpected RPC while only opening and leaving a Reading exam');
    }
  }
}

void main() {
  late _Server server;
  // Construct the client outside widget fake async; JSON decoding uses an
  // isolate. Every request stays inside MockClient.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('launch-fixture-reader');
    server = _Server();
  });
  tearDown(() async {
    await server.client.dispose();
    UserScope.instance.selectForTesting(null);
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    final stopwatch = Stopwatch()..start();
    while (finder.evaluate().isEmpty &&
        stopwatch.elapsed < const Duration(seconds: 6)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Reading launch does not create duplicate attempts at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: CloudReadingScreen(
            service: _Catalog(), assessmentService: server.service),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambridge 15 · Test 4'));
      await tester.pumpAndSettle();
      final launch = find.widgetWithText(PrimaryButton, 'Làm đề 40 câu');
      await waitFor(tester, launch);

      Future<void> doubleLaunch() async {
        // Two callbacks dispatched from the visible CTA before the new
        // route can paint, not two separate learner visits.
        final callback = tester.widget<PrimaryButton>(launch).onPressed!;
        callback();
        callback();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      Future<void> goBack() async {
        await tester.tap(find.byTooltip('Quay lại').last);
        await tester.pumpAndSettle();
        await waitFor(tester, launch);
      }

      void expectBegins(int count) {
        expect(server.calls.where((call) => call == 'begin_reading_full_exam'),
            hasLength(count));
        expect(server.submissionKeys, hasLength(count));
        expect(server.submissionKeys.toSet(), hasLength(count));
        expect(server.calls, isNot(contains('submit_reading_full_exam')));
      }

      await doubleLaunch();
      await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
      expectBegins(1);
      await goBack();

      // Back releases the route lock after a genuine visit, including a
      // begin failure. Opening again issues a fresh attempt, not a submit.
      server.failBeginOnce = true;
      await doubleLaunch();
      await waitFor(tester, find.textContaining('Chưa mở được lượt làm đề'));
      expectBegins(2);
      await goBack();

      await doubleLaunch();
      await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
      expectBegins(3);
      expect(tester.takeException(), isNull);
      await goBack();
    });
  }
}
