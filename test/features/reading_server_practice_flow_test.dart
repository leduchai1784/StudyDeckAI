// Mounted production assessment screen and production AssessmentService,
// driven by a synthetic HTTP sender with no live account or database.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/assessment/screens/server_assessment_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _title = 'StudyDeck Practice: A community notice';
const _id = 'reading-pilot-synthetic-entry';
const _attempt = 'synthetic-attempt';
const _notice = 'The garden gate is open every Sunday.';
const _prompt = 'The garden is open on Sunday.';
const _explanation = 'The notice explicitly names Sunday.';
const _route = '/reading-practice-qa';
const _options = ['TRUE', 'FALSE', 'NOT GIVEN'];
const _content = {
  'kind': 'reading',
  'resource_id': _id,
  'sections': [
    {'id': 'passage', 'title': 'Noticeboard', 'body': '<p>$_notice</p>'},
  ],
  'questions': [
    {
      'id': 'question-one',
      'number': 1,
      'type': 'tfng',
      'prompt': _prompt,
      'options': _options,
    },
    {
      'id': 'question-two',
      'number': 2,
      'type': 'tfng',
      'prompt': 'Visitors must pay at the gate.',
      'options': _options,
    },
  ],
};

class _Harness {
  _Harness() {
    scope = UserScope.forTesting()..selectForTesting('learner-a');
    client = SupabaseClient(
      'https://synthetic.invalid',
      'public-test',
      httpClient: MockClient(_request),
    );
    final service = AssessmentService(client, scope: scope);
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => context.push(_route),
                child: const Text('Bài luyện StudyDeck'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: _route,
          builder: (_, state) =>
              ServerAssessmentScreen(kind: 'reading', service: service),
        ),
      ],
    );
  }

  bool allowContent = true;
  final calls = <(String, Map<String, dynamic>)>[];
  late final UserScope scope;
  late final SupabaseClient client;
  late final GoRouter router;

  Future<http.Response> _request(http.Request request) async {
    final rpc = request.url.pathSegments.last;
    final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
    calls.add((rpc, body));
    Object result;
    var status = 200;
    switch (rpc) {
      case 'list_server_assessments':
        result = [
          {'id': _id, 'title': _title, 'total_questions': 2},
        ];
      case 'get_server_assessment':
        result = _content;
        if (!allowContent) {
          status = 409;
          result = {'code': '55000', 'message': 'Scoring unavailable'};
        }
      case 'begin_assessment_attempt':
        result = _attempt;
      case 'submit_assessment_answers':
        // The server response is authoritative. Deliberately mark the sole
        // answer wrong and leave the other blank; no client total is sent.
        result = {
          'result_id': 'synthetic-result',
          'score': 0,
          'total_questions': 2,
          'band_score': null,
          'score_origin': 'server_exact_v1',
        };
      case 'get_assessment_review':
        result = {
          'attempt_id': _attempt,
          'questions': {
            'question-one': {'answer': 'TRUE', 'explanation': _explanation},
            'question-two': {'answer': 'NOT GIVEN'},
          },
          'transcripts': <String, dynamic>{},
          'submitted_answers': {'question-one': 'FALSE'},
        };
      default:
        throw StateError('Unexpected RPC $rpc');
    }
    return http.Response(
      jsonEncode(result),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }

  Future<void> dispose() async {
    router.dispose();
    scope.dispose();
    await client.dispose();
  }
}

void main() {
  late _Harness h;
  // Supabase initializes a real JSON isolate. Keep its lifecycle outside the
  // widget FakeAsync zone; only our small mock responses run inside the test.
  setUp(() => h = _Harness());
  tearDown(() => h.dispose());

  for (final width in [320.0, 390.0]) {
    testWidgets('one-passage Reading: answer, submit blank, server result ($width dp)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp.router(routerConfig: h.router));
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Bài luyện StudyDeck'));
      await tap(find.text(_title));
      expect(find.textContaining(_notice), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);
      expect(find.textContaining('Kết quả:'), findsNothing);
      expect(h.calls.map((call) => call.$1), [
        'list_server_assessments',
        'get_server_assessment',
        'begin_assessment_attempt',
      ]);
      expect(h.calls[0].$2, {'p_kind': 'reading', 'p_offset': 0, 'p_limit': 20});
      expect(h.calls[1].$2, {'p_kind': 'reading', 'p_resource_id': _id});
      expect(h.calls[2].$2['p_kind'], 'reading');
      expect(h.calls[2].$2['p_resource_id'], _id);
      final firstQuestion = find.ancestor(
        of: find.text('1. $_prompt'),
        matching: find.byType(Card),
      );
      final wrong = find.descendant(
        of: firstQuestion,
        matching: find.widgetWithText(ChoiceChip, 'FALSE'),
      );
      await tap(wrong);
      expect(tester.widget<ChoiceChip>(wrong).selected, isTrue);

      final list = find.byWidgetPredicate((widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down).first;
      final submit = find.text('Nộp bài');
      await tester.scrollUntilVisible(submit, 100, scrollable: list);
      await tap(submit);
      expect(h.calls.map((call) => call.$1), [
        'list_server_assessments',
        'get_server_assessment',
        'begin_assessment_attempt',
        'submit_assessment_answers',
        'get_assessment_review',
      ]);
      expect(h.calls[3].$2, {
        'p_attempt_id': _attempt,
        'p_answers': {'question-one': 'FALSE'},
      });
      expect(h.calls[4].$2, {'p_attempt_id': _attempt});

      final score = find.text('Kết quả: 0/2 câu đúng');
      await tester.scrollUntilVisible(score, -100, scrollable: list);
      expect(score, findsOneWidget);
      await tester.scrollUntilVisible(find.text(_explanation), 100, scrollable: list);
      expect(find.text('Đáp án: TRUE'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(wrong).onSelected, isNull);
      expect(find.text('Nộp bài'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('catalog listing alone cannot start a server-disabled exercise',
      (tester) async {
    h.allowContent = false;
    await tester.pumpWidget(MaterialApp.router(routerConfig: h.router));
    await tester.tap(find.text('Bài luyện StudyDeck'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_title));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Bài này chưa sẵn sàng'),
      findsOneWidget,
    );
    expect(find.text('Nộp bài'), findsNothing);
    expect(h.calls.map((call) => call.$1), [
      'list_server_assessments',
      'get_server_assessment',
    ]);
    expect(tester.takeException(), isNull);
  });
}
