import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_full_exam_screen.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_full_exam.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _item = ReadingCatalogItem(
    id: 'cam-15-4', title: 'Synthetic full Reading fixture',
    book: 15, number: 4, questionCount: 40);
const _attempt = 'd113c095-9b9b-45dc-8830-f4a90007db17';

String _id(int n) => '${_item.id}_q$n';
String _type(int n) => switch (n) {
  2 => 'fill-blank',
  14 => 'ynng',
  15 => 'matching-info',
  27 => 'multiple-choice',
  _ => 'tfng',
};

Object? _options(int n) => switch (n) {
  15 => [
      {'value': 'A', 'label': 'A. First location'},
      {'value': 'B', 'label': 'B. Second location'},
    ],
  27 => {'items': ['A', 'B', 'C', 'D'], 'choose': 2},
  _ => null,
};

String _expected(int n) => switch (n) {
  2 => 'bridge',
  14 => 'YES',
  15 => 'B',
  27 => 'A, D',
  _ => 'TRUE',
};

class _FixtureCatalog extends ReadingCatalogService {
  _FixtureCatalog({this.paired = false});
  final bool paired;

  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async =>
      [_item];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async =>
      !paired ? _parts : [
        for (final part in _parts)
          ReadingCatalogPassage(
            id: part.id, title: part.title, part: part.part, html: part.html,
            questions: [
              for (final question in part.questions)
                if (question['question_number'] == 27)
                  {
                    ...question,
                    'block_config': {
                      'studydeck_question': {'displayType': 'multiple-choice-2'},
                    },
                  }
                else
                  question,
            ],
          ),
      ];

  static final _parts = [
    for (var part = 1; part <= 3; part++)
      ReadingCatalogPassage(
        id: 'section-$part',
        title: 'Fixture passage $part',
        part: part,
        html: '<p>Public practice passage $part.</p>',
        questions: [
          for (var n = (part - 1) * 13 + 1; n <= (part == 3 ? 40 : part * 13); n++)
            {
              'id': _id(n),
              'question_number': n,
              'question_type': _type(n),
              'question_text': n == 2 ? 'Public prompt 2 ____ end.' : 'Public prompt $n',
              'group_html': '<p>Public instructions for part $part.</p>',
            },
        ],
      ),
  ];
}

class _Server {
  _Server() {
    client = SupabaseClient('https://reading.invalid', 'fixture-public-key',
        httpClient: MockClient(_handle));
    service = AssessmentService(client);
  }

  String mode = 'ready';
  late final SupabaseClient client;
  late final AssessmentService service;
  final calls = <String>[];
  Map<String, dynamic>? answers;
  bool failReviewOnce = true;
  Completer<void>? submitGate;

  static http.Response _reply(http.Request request, Object data,
          [int status = 200]) =>
      http.Response(jsonEncode(data), status, request: request,
          headers: {'content-type': 'application/json'});

  Future<http.Response> _handle(http.Request request) async {
    final method = request.url.pathSegments.last;
    calls.add(method);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    switch (method) {
      case 'get_reading_full_exam':
        expect(body, {'p_test_id': _item.id});
        if (mode == 'denied') {
          return _reply(request, {'code': '55000', 'message': 'Scoring unavailable'}, 400);
        }
        return _reply(request, {
          'resource_id': _item.id,
          'kind': 'reading',
          'sections': [
            for (final part in _FixtureCatalog._parts)
              {'id': part.id, 'title': part.title, 'body': part.html},
          ],
          'questions': [
            for (var n = 1; n <= (mode == 'partial' ? 39 : 40); n++)
              {
                'id': _id(n),
                'number': n,
                'prompt': n == 2 ? 'Public prompt 2 ____ end.' : 'Public prompt $n',
                'type': _type(n),
                'options': _options(n),
                if (mode == 'leak' && n == 1) 'answer': 'SYNTHETIC',
              },
          ],
        });
      case 'begin_reading_full_exam':
        expect(body['p_test_id'], _item.id);
        expect(body['p_submission_key'], isA<String>());
        return _reply(request, _attempt);
      case 'submit_reading_full_exam':
        expect(body.keys.toSet(), {'p_attempt_id', 'p_answers'});
        expect(body['p_attempt_id'], _attempt);
        answers = Map<String, dynamic>.from(body['p_answers'] as Map);
        await submitGate?.future;
        return _reply(request, {
          'result_id': _attempt,
          'score': mode == 'blank'
              ? 0
              : mode == 'multi'
                  ? (answers![_id(27)] == _expected(27) ? 1 : 0)
                  : 3,
          'total_questions': 40,
          'band_score': null,
          'score_origin': 'server_exact_v1',
        });
      case 'get_reading_full_exam_review':
        expect(body['p_attempt_id'], _attempt);
        if (failReviewOnce) {
          failReviewOnce = false;
          return _reply(request, {'code': '55000', 'message': 'Review offline'}, 400);
        }
        expect(answers, isNotNull);
        return _reply(request, {
          'attempt_id': _attempt,
          'questions': {
            for (var n = 1; n <= 40; n++)
              _id(n): {'answer': _expected(n), 'explanation': 'Fixture evidence $n'},
          },
          'transcripts': {},
          'submitted_answers': answers,
        });
      default:
        fail('Unexpected Reading RPC');
    }
  }
}

class _FailReceiptOnce extends InMemorySharedPreferencesStore {
  _FailReceiptOnce({this.throwOnFailure = false}) : super.empty();
  final bool throwOnFailure;
  final writes = <Object>[];
  bool failNext = true;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key == 'flutter.user:fixture-reader:private:v1') {
      writes.add(value);
      if (failNext) {
        failNext = false;
        if (throwOnFailure) throw StateError('Fixture write failed');
        return false;
      }
    }
    return super.setValue(type, key, value);
  }
}

class _PopObserver extends NavigatorObserver {
  final popped = <Route<dynamic>>[];

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popped.add(route);
  }
}

void main() {
  late _Server server;
  // The client owns a real decode isolate. Do not create/dispose it in the
  // widget FakeAsync zone; transport still uses a deterministic MockClient.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('fixture-reader');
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

  Future<void> open(WidgetTester tester,
      {bool dark = false, double scale = 1, NavigatorObserver? observer}) async {
    await tester.pumpWidget(MaterialApp(
        navigatorObservers: [if (observer != null) observer],
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: CloudReadingScreen(
            service: _FixtureCatalog(paired: server.mode == 'paired'),
            assessmentService: server.service, initialTestId: _item.id)));
    await tester.pumpAndSettle();
  }

  test('server public payload maps three parts and forty questions', () async {
    final public = await server.service.getFullReadingContent(_item.id);
    final exam = ReadingFullExam.parse(_item, _FixtureCatalog._parts, public);
    expect(exam.parts, hasLength(3));
    expect(exam.questions, hasLength(40));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Reading primary CTA advances passage by one, with explicit early submit $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        await open(tester, dark: dark, scale: 1.5);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target.hitTestable());
          await tester.pumpAndSettle();
        }
        final entry = find.text('Làm đề 40 câu');
        await waitFor(tester, entry);
        await tap(entry);
        await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
        expect(find.text('Public practice passage 1.'), findsOneWidget);
        await tap(find.text('Sang câu hỏi'));
        await tap(find.byKey(const ValueKey('reading-full-answer-1-TRUE')));
        expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Phần tiếp theo'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Nộp đề'), findsOneWidget);
        final advance = tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Phần tiếp theo')).onPressed!;
        advance();
        advance(); // a stale, queued callback cannot skip Part 2
        await tester.pumpAndSettle();
        expect(find.text('Public practice passage 2.'), findsOneWidget);
        expect(find.text('Public practice passage 3.'), findsNothing);
        expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
        await tap(find.text('Sang câu hỏi'));
        // Submission confirmation deliberately keeps the busy indicator
        // animating behind its modal. Advance only the dialog transition.
        await tester.tap(find.widgetWithText(TextButton, 'Nộp đề').hitTestable());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Nộp đề Reading?'), findsOneWidget);
        expect(find.text('Còn 39 câu bỏ trống hoặc chưa chọn đủ.'), findsOneWidget);
        await tap(find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(TextButton, 'Làm tiếp')));
        await tap(find.widgetWithText(FilledButton, 'Phần tiếp theo'));
        expect(find.text('Public practice passage 3.'), findsOneWidget);
        await tap(find.text('Sang câu hỏi'));
        expect(find.widgetWithText(FilledButton, 'Nộp đề'), findsOneWidget);
        expect(find.text('Phần tiếp theo'), findsNothing);
        expect(server.calls.where((name) => name == 'begin_reading_full_exam'), hasLength(1));
        expect(server.calls.where((name) => name == 'submit_reading_full_exam'), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Reading unsaved answer: Back confirms discard, cancel keeps work $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        await open(tester, dark: dark, scale: 1.5);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        final entry = find.text('Làm đề 40 câu');
        await waitFor(tester, entry);
        await tap(entry);
        await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
        await tap(find.text('Câu hỏi'));
        await tap(find.byKey(const ValueKey('reading-full-answer-1-TRUE')));
        expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
        final back = tester.widget<IconButton>(find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == 'Quay lại')).onPressed!;
        back();
        back();
        await tester.pumpAndSettle();
        final dialog = find.byType(AlertDialog);
        expect(dialog, findsOneWidget);
        expect(find.text('Rời đề Reading?'), findsOneWidget);
        final keep = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Làm tiếp')).onPressed!;
        keep();
        keep();
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
        // The platform Back gesture must request the same decision.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Rời đề Reading?'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(find.widgetWithText(TextButton, 'Rời đề'));
        expect(find.byType(ReadingFullExamScreen), findsNothing);
        expect(entry, findsOneWidget);
        expect(server.calls.where((name) => name == 'submit_reading_full_exam'), isEmpty);
        expect(await tester.runAsync(() => ReadingFullScoreRepository().readReceipts()), isEmpty);
        await tap(entry);
        await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Reading typed answer survives cancelled discard while keyboard closes',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await open(tester, dark: true, scale: 1.5);
    await waitFor(tester, find.text('Làm đề 40 câu'));
    await tester.tap(find.text('Làm đề 40 câu'));
    await tester.pumpAndSettle();
    await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
    await tester.tap(find.text('Câu hỏi'));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('reading-full-answer-2'));
    await tester.scrollUntilVisible(input, 100,
        scrollable: find.descendant(of: find.byType(ListView),
            matching: find.byType(Scrollable)).first);
    await tester.enterText(input, 'river');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rời đề Reading?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Làm tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('river'), findsOneWidget);
    expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reading partial multi-choice is unsaved and account changes never submit it',
      (tester) async {
    server.mode = 'multi';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await open(tester, dark: true, scale: 1.5);
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await waitFor(tester, find.text('Làm đề 40 câu'));
    await tap(find.text('Làm đề 40 câu'));
    await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
    await tap(find.text('Câu hỏi'));
    await tap(find.byKey(const ValueKey('reading-full-part-3')));
    final partial = find.byKey(const ValueKey('reading-full-answer-27-D'));
    await tap(partial);
    expect(tester.widget<FilterChip>(partial).selected, isTrue);
    expect(find.text('Đã trả lời 0/40 câu'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rời đề Reading?'), findsOneWidget);
    UserScope.instance.selectForTesting('other-reader');
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(TextButton, 'Làm tiếp'));
    expect(find.text('Phiên học đã thay đổi. Hãy quay lại.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReadingFullExamScreen), findsNothing);
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'), isEmpty);
    expect(await tester.runAsync(() => ReadingFullScoreRepository().readReceipts()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final mode in ['denied', 'partial', 'leak', 'paired']) {
    testWidgets('full Reading stays view-only for $mode', (tester) async {
      server.mode = mode;
      await open(tester);
      await waitFor(tester, find.textContaining('Đề chỉ xem'));
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(server.calls, ['get_reading_full_exam']);
    });
  }

  void expectProgressContrast(LinearProgressIndicator bar) {
    expect(bar.color, isNotNull);
    expect(bar.backgroundColor, isNotNull);
    final fill = bar.color!.computeLuminance();
    final track = bar.backgroundColor!.computeLuminance();
    final ratio = fill > track ? (fill + .05) / (track + .05) : (track + .05) / (fill + .05);
    expect(ratio, greaterThanOrEqualTo(3));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
    testWidgets('40-question Reading follows server grade, scope and review at $width (${dark ? 'dark' : 'light'})',
        (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 740);
    addTearDown(tester.view.reset);
    await open(tester, dark: dark);
    await waitFor(tester, find.text('Làm đề 40 câu'));
    expect(server.calls, ['get_reading_full_exam']);

    Future<void> tap(Finder target) async {
      await tester.tap(target.hitTestable());
      await tester.pump();
      // Advance transitions without making the fake clock race real RPC decode.
      await tester.pump(const Duration(milliseconds: 350));
    }

    final list = find.descendant(
      of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    Finder option(int n, String value) =>
        find.byKey(ValueKey('reading-full-answer-$n-$value'));

    await tap(find.text('Làm đề 40 câu'));
    await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
    LinearProgressIndicator progress(String scope) =>
        tester.widget(find.byKey(ValueKey('reading-full-progress-$scope')));
    void expectProgress(int global, int part, int partTotal, int partNumber) {
      expect(progress('total').value, global / 40);
      expect(progress('part').value, part / partTotal);
      expectProgressContrast(progress('total'));
      expectProgressContrast(progress('part'));
      expect(progress('total').semanticsValue, isNull);
      expect(progress('part').semanticsValue, isNull);
      expect(progress('total').semanticsLabel,
          'Tiến độ toàn đề Reading: $global/40 câu');
      expect(progress('part').semanticsLabel,
          'Tiến độ phần $partNumber: $part/$partTotal câu');
      expect(find.text('Phần $partNumber: $part/$partTotal câu'), findsOneWidget);
    }
    expectProgress(0, 0, 13, 1);
    await tap(find.text('Câu hỏi'));
    expect(find.textContaining('Đáp án:'), findsNothing);
    await tap(option(1, 'TRUE'));
    expectProgress(1, 1, 13, 1);
    final input = find.byKey(const ValueKey('reading-full-answer-2'));
    await tester.scrollUntilVisible(input, 140, scrollable: list);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'river');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expectProgress(2, 2, 13, 1);
    await tap(find.byKey(const ValueKey('reading-full-part-2')));
    expectProgress(2, 0, 13, 2);
    await tap(option(14, 'YES'));
    final matching = find.byKey(const ValueKey('reading-full-answer-15-dropdown'));
    await tester.scrollUntilVisible(matching, 140, scrollable: list);
    await tester.pumpAndSettle();
    await tap(matching);
    await tap(option(15, 'A').last);
    expect(tester.widget<DropdownButton<String>>(matching).value, 'A');
    await tap(find.text('Bài đọc'));
    expect(find.text('Public practice passage 2.'), findsOneWidget);
    await tap(find.text('Câu hỏi'));
    expectProgress(4, 2, 13, 2);
    await tap(find.byKey(const ValueKey('reading-full-part-3')));
    expectProgress(4, 0, 14, 3);
    await tap(option(27, 'D'));
    // A partially selected two-answer item does not count as answered.
    expectProgress(4, 0, 14, 3);
    await tap(option(27, 'A'));
    expectProgress(5, 1, 14, 3);
    expect(find.text('Đã trả lời 5/40 câu'), findsOneWidget);
    await tap(find.text('Nộp đề'));
    expect(find.text('Còn 35 câu bỏ trống hoặc chưa chọn đủ.'), findsOneWidget);
    await tap(find.text('Làm tiếp'));
    expect(server.answers, isNull);
    await tap(find.text('Nộp đề'));
    await tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
    await waitFor(tester, find.text('Tổng kết Reading'));
    expect(server.answers, {
      _id(1): 'TRUE', _id(2): 'river', _id(14): 'YES',
      _id(15): 'A', _id(27): 'A, D',
    });
    expect(find.text('Tổng kết Reading'), findsOneWidget);
    expect(find.text('Đúng 3/40 câu'), findsOneWidget);
    expect(find.text('Sai 2 • Bỏ trống 35'), findsOneWidget);
    expectProgressContrast(tester.widget<LinearProgressIndicator>(
        find.byKey(const ValueKey('reading-full-score-progress'))));
    await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
    await waitFor(tester, find.text('Tải lại đáp án'));
    expect(find.text('Ôn đáp án'), findsNothing);
    expect(find.text('Cần ôn (37)'), findsNothing);
    await tap(find.text('Tải lại đáp án'));
    await waitFor(tester, find.text('Ôn đáp án'));
    final rpcCalls = List<String>.of(server.calls);
    expect(find.text('7.5%'), findsOneWidget);
    expect(find.text('Tất cả (40)'), findsOneWidget);
    expect(find.text('Câu sai (2)'), findsOneWidget);
    expect(find.text('Bỏ trống (35)'), findsOneWidget);
    expect(find.text('Cần ôn (37)'), findsOneWidget);
    Future<void> reviewQuestion(int n) async {
      final target = find.byKey(ValueKey('reading-review-question-$n'));
      await tester.scrollUntilVisible(target, 100, scrollable: list);
      await tester.pumpAndSettle();
      await tap(target);
    }
    await reviewQuestion(1);
    expect(find.text('Câu 1 · Đúng'), findsOneWidget);
    expectProgressContrast(tester.widget<LinearProgressIndicator>(
        find.byKey(const ValueKey('reading-full-focused-progress'))));
    expect(find.text('Đáp án: TRUE'), findsOneWidget);
    await tap(find.text('Xem đoạn bài đọc'));
    expect(find.text('Public practice passage 1.'), findsOneWidget);
    await tap(find.byTooltip('Quay lại'));
    expect(find.text('Câu 1 · Đúng'), findsOneWidget);
    await tap(find.byTooltip('Quay lại'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('reading-review-incorrect')),
        -160, scrollable: list);
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('reading-review-incorrect')));
    expect(find.text('Đang xem 2/40 câu'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-review-question-1')), findsNothing);
    await reviewQuestion(2);
    expect(find.text('Câu 2 · Sai'), findsOneWidget);
    expect(find.text('Bạn chọn: river'), findsOneWidget);
    expect(find.text('Đáp án: bridge'), findsOneWidget);
    final nextWrong = find.text('Câu tiếp theo');
    expect(nextWrong.hitTestable(), findsOneWidget);
    // Only one next-page navigation per rendered review question.
    await tester.tap(nextWrong);
    await tester.tap(nextWrong);
    await tester.pumpAndSettle();
    expect(find.text('Câu 15 · Sai'), findsOneWidget);
    expect(find.text('Bạn chọn: A'), findsOneWidget);
    expect(find.text('Đáp án: B'), findsOneWidget);
    expect(find.text('Về tổng kết'), findsOneWidget);
    await tap(find.byTooltip('Quay lại'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('reading-review-unanswered')),
        -160, scrollable: list);
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('reading-review-unanswered')));
    expect(find.text('Đang xem 35/40 câu'), findsOneWidget);
    await reviewQuestion(3);
    expect(find.text('Câu 3 · Bỏ trống'), findsOneWidget);
    expect(find.text('Câu 2 · Sai'), findsNothing);
    expect(find.text('Bạn chưa trả lời câu này.'), findsOneWidget);
    await tap(find.byTooltip('Quay lại'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('reading-review-needsReview')),
        -160, scrollable: list);
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('reading-review-needsReview')));
    expect(find.text('Đang xem 37/40 câu'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-review-question-1')), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('reading-review-all')),
        -160, scrollable: list);
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('reading-review-all')));
    await tester.scrollUntilVisible(find.text('Đúng 3/40 câu'), -160, scrollable: list);
    await tester.pumpAndSettle();
    expect(find.text('Đang xem 40/40 câu'), findsOneWidget);
    expect(find.text('Đúng 3/40 câu'), findsOneWidget);
    expect(find.text('Sai 2 • Bỏ trống 35'), findsOneWidget);
    expect(server.calls, rpcCalls);
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
        hasLength(1));
    final receipt = await tester.runAsync(
        () => ReadingFullScoreRepository().readEvidence());
    expect(receipt?.correct, 3);
    expect(receipt?.count, 1);
    final retained = await tester.runAsync(
        () => ReadingFullScoreRepository().readReceipts());
    expect(retained?.single.answeredCount, 5);
    UserScope.instance.selectForTesting('another-fixture-reader');
    final other = await tester.runAsync(
        () => ReadingFullScoreRepository().readEvidence());
    expect(other?.count, 0);
    await tester.pumpAndSettle();
    expect(find.text('Đúng 3/40 câu'), findsNothing);
    expect(find.textContaining('Đáp án:'), findsNothing);
    expect(find.text('Phiên học đã thay đổi. Hãy quay lại.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Reading rapid two-choice selection retains both at $width',
        (tester) async {
      server.mode = 'multi';
      server.failReviewOnce = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.reset);
      await open(tester);
      await waitFor(tester, find.text('Làm đề 40 câu'));

      Future<void> tap(Finder target) async {
        await tester.tap(target.hitTestable());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      Finder option(String value) =>
          find.byKey(ValueKey('reading-full-answer-27-$value'));
      await tap(find.text('Làm đề 40 câu'));
      await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
      await tap(find.text('Câu hỏi'));
      await tap(find.byKey(const ValueKey('reading-full-part-3')));
      for (final value in ['D', 'A', 'B']) {
        expect(option(value).hitTestable(), findsOneWidget);
      }
      // Tap two distinct options, then a third, before Flutter rebuilds.
      await tester.tap(option('D'));
      await tester.tap(option('A'));
      await tester.tap(option('B'));
      await tester.pump();
      expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
      expect(tester.widget<FilterChip>(option('D')).selected, isTrue);
      expect(tester.widget<FilterChip>(option('A')).selected, isTrue);
      expect(tester.widget<FilterChip>(option('B')).selected, isFalse);
      // Replacing a selection within the same frame also keeps the other chip.
      await tester.tap(option('A'));
      await tester.tap(option('B'));
      await tester.pump();
      expect(tester.widget<FilterChip>(option('D')).selected, isTrue);
      expect(tester.widget<FilterChip>(option('B')).selected, isTrue);
      expect(tester.widget<FilterChip>(option('A')).selected, isFalse);
      await tester.tap(option('B'));
      await tester.tap(option('A'));
      await tester.pump();
      expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
      await tap(find.text('Bài đọc'));
      await tap(find.text('Câu hỏi'));
      expect(tester.widget<FilterChip>(option('D')).selected, isTrue);
      expect(tester.widget<FilterChip>(option('A')).selected, isTrue);
      await tap(find.text('Nộp đề'));
      expect(find.text('Còn 39 câu bỏ trống hoặc chưa chọn đủ.'), findsOneWidget);
      await tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
      await waitFor(tester, find.text('Tổng kết Reading'));
      expect(server.answers, {_id(27): 'A, D'});
      expect(find.text('Đúng 1/40 câu'), findsOneWidget);
      expect(find.text('Sai 0 • Bỏ trống 39'), findsOneWidget);
      await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
      await waitFor(tester, find.text('Ôn đáp án'));
      expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
          hasLength(1));
      final receipt = await tester.runAsync(
          () => ReadingFullScoreRepository().readReceipts());
      expect(receipt?.single.answeredCount, 1);
      expect(receipt?.single.correct, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Reading large text, keyboard and stored tab/part scroll $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        final payload = await tester.runAsync(() => server.service.getFullReadingContent(_item.id));
        final exam = ReadingFullExam.parse(_item, _FixtureCatalog._parts, payload!);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: ReadingFullExamScreen(exam: exam, service: server.service,
              lease: UserScope.instance.capture()),
        ));
        await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder.hitTestable());
          await tester.pumpAndSettle();
        }
        await tap(find.text('Sang câu hỏi'));
        final list = find.descendant(of: find.byType(ListView),
            matching: find.byType(Scrollable)).first;
        final field = find.byKey(const ValueKey('reading-full-answer-2'));
        await tester.scrollUntilVisible(field, 120, scrollable: list);
        await tester.pumpAndSettle();
        expect(find.textContaining('Public prompt 2 '), findsOneWidget);
        await tester.ensureVisible(field);
        await tester.tap(field);
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.enterText(field, 'bridge');
        await tester.pumpAndSettle();
        expect(find.text('Nộp đề'), findsNothing);
        expect(field.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final later = find.byKey(const ValueKey('reading-full-answer-8-TRUE'));
        await tester.scrollUntilVisible(later, 160, scrollable: list);
        await tester.pumpAndSettle();
        final countBefore = tester.state<ScrollableState>(list).position.pixels;
        expect(countBefore, greaterThan(0));
        await tap(find.text('Bài đọc'));
        await tap(find.text('Câu hỏi'));
        expect(tester.state<ScrollableState>(list).position.pixels, closeTo(countBefore, 5));
        await tap(find.byKey(const ValueKey('reading-full-part-2')));
        await tap(find.byKey(const ValueKey('reading-full-part-1')));
        expect(tester.state<ScrollableState>(list).position.pixels, closeTo(countBefore, 5));
        await tester.scrollUntilVisible(field, -130, scrollable: list);
        expect(tester.widget<TextFormField>(field).initialValue, 'bridge');
        expect(tester.takeException(), isNull);
        expect(server.answers, isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final (first, second) in [
        ('Làm tiếp', 'Làm tiếp'),
        ('Làm tiếp', 'Nộp đề'),
        ('Nộp đề', 'Nộp đề'),
        ('Nộp đề', 'Làm tiếp'),
      ]) {
        testWidgets(
            'Reading submit dialog ignores queued $first then $second '
            'at $width dark=$dark text 150%', (tester) async {
          server.mode = 'blank';
          server.failReviewOnce = false;
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 740);
          addTearDown(tester.view.reset);

          final observer = _PopObserver();
          await open(tester, dark: dark, scale: 1.5, observer: observer);
          await waitFor(tester, find.text('Làm đề 40 câu'));
          await tester.tap(find.text('Làm đề 40 câu'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
          await tester.tap(find.text('Sang câu hỏi'));
          await tester.pumpAndSettle();

          final answer = find.byKey(const ValueKey('reading-full-answer-1-FALSE'));
          await tester.ensureVisible(answer);
          await tester.pumpAndSettle();
          await tester.tap(answer.hitTestable());
          await tester.pumpAndSettle();
          expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);

          final editor = find.byType(ReadingFullExamScreen);
          final dialog = find.byType(AlertDialog);
          Finder action(String label) => find.descendant(
                of: dialog,
                matching: find.widgetWithText(TextButton, label),
              );

          Future<void> openConfirmation() async {
            await tester.tap(find.text('Nộp đề').hitTestable());
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(find.text('Còn 39 câu bỏ trống hoặc chưa chọn đủ.'),
                findsOneWidget);
          }

          await openConfirmation();
          final dialogRoute = ModalRoute.of(tester.element(dialog))!;
          final editorRoute = ModalRoute.of(tester.element(editor))!;
          final firstAction = tester.widget<TextButton>(action(first)).onPressed!;
          final secondAction = tester.widget<TextButton>(action(second)).onPressed!;
          final confirmation = Completer<void>();
          server.submitGate = confirmation;
          try {
            // Model callbacks already queued before the dialog can rebuild.
            firstAction();
            secondAction();
            expect(observer.popped, [dialogRoute],
                reason: 'The queued action must not pop the scored editor.');
            expect(editorRoute.isCurrent, isTrue);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(editor, findsOneWidget,
                reason: 'Only the confirmation dialog should be popped.');
            expect(dialog, findsNothing);

            if (first == 'Làm tiếp') {
              expect(server.calls, ['get_reading_full_exam', 'begin_reading_full_exam']);
              expect(find.text('Đã trả lời 1/40 câu'), findsOneWidget);
              await openConfirmation();
              await tester.tap(action('Nộp đề').hitTestable());
              await tester.pump();
            }
          } finally {
            confirmation.complete();
          }

          await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
          await tester.pumpAndSettle();
          expect(server.calls, [
            'get_reading_full_exam',
            'begin_reading_full_exam',
            'submit_reading_full_exam',
            'get_reading_full_exam_review',
          ]);
          expect(server.answers, {_id(1): 'FALSE'});
          final receipts = await tester.runAsync(
              () => ReadingFullScoreRepository().readReceipts());
          expect(receipts, hasLength(1));
          expect(receipts!.single.answeredCount, 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  Future<void> submitBlank(WidgetTester tester, double width,
      {bool dark = false, double scale = 1}) async {
    server.mode = 'blank';
    server.failReviewOnce = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 740);
    addTearDown(tester.view.reset);
    await open(tester, dark: dark, scale: scale);
    await waitFor(tester, find.text('Làm đề 40 câu'));
    await tester.tap(find.text('Làm đề 40 câu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
    await tester.tap(find.text('Sang câu hỏi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nộp đề'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Còn 40 câu bỏ trống hoặc chưa chọn đủ.'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Review rapid next keeps last unanswered question at $width dark=$dark',
          (tester) async {
        await submitBlank(tester, width, dark: dark, scale: 1.5);
        await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
        await tester.pumpAndSettle();
        final summaryScroll = find.descendant(
            of: find.byKey(const PageStorageKey('reading-full-summary')),
            matching: find.byType(Scrollable));
        // At 320dp/150% the review header is initially below the viewport.
        // Let mock RPC decoding finish and scroll the actual summary.
        for (var i = 0; i < 30 && find.text('Ôn đáp án').evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.drag(summaryScroll, const Offset(0, -160));
          await tester.pumpAndSettle();
        }
        expect(find.text('Ôn đáp án'), findsOneWidget);
        final before = await tester.runAsync(
            () => ReadingFullScoreRepository().readReceipts());
        expect(before, hasLength(1));
        final calls = List<String>.of(server.calls);
        final list = summaryScroll;
        final lastButOne = find.byKey(const ValueKey('reading-review-question-39'));
        await tester.scrollUntilVisible(lastButOne, 220, scrollable: list,
            maxScrolls: 100);
        await tester.pumpAndSettle();
        await tester.tap(lastButOne.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('reading-full-review-39')), findsOneWidget);
        final next = find.text('Câu tiếp theo');
        expect(next.hitTestable(), findsOneWidget);
        await tester.tap(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('reading-full-review-40')), findsOneWidget);
        expect(find.text('40/40'), findsOneWidget);
        expect(find.text('Câu 40 · Bỏ trống'), findsOneWidget);
        final finish = find.text('Về tổng kết');
        await tester.tap(finish);
        await tester.tap(finish);
        await tester.pumpAndSettle();
        expect(find.text('Tổng kết Reading'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Đúng 0/40 câu'), -240,
            scrollable: summaryScroll, maxScrolls: 100);
        await tester.pumpAndSettle();
        expect(find.text('Đúng 0/40 câu'), findsOneWidget);
        expect(server.calls, calls);
        final after = await tester.runAsync(
            () => ReadingFullScoreRepository().readReceipts());
        expect(after, hasLength(1));
        expect(after!.single.toJson(), before!.single.toJson());
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final switchOwner in [false, true]) {
    testWidgets('Back during server grading, switch owner: $switchOwner',
        (tester) async {
      final gate = server.submitGate = Completer<void>();
      await submitBlank(tester, switchOwner ? 390 : 320);
      for (var i = 0; i < 100 && server.answers == null; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(server.answers, isEmpty);
      await tester.tap(find.byTooltip('Quay lại').last);
      await tester.pumpAndSettle();
      expect(find.text('Làm đề 40 câu'), findsOneWidget);
      if (switchOwner) UserScope.instance.selectForTesting('second-reader');
      gate.complete();
      // Allow the mock client's real decode isolate to return the response.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
          hasLength(1));
      expect(server.calls, isNot(contains('get_reading_full_exam_review')));
      final rows = await tester.runAsync(
          () => ReadingFullScoreRepository().readReceipts());
      if (switchOwner) {
        expect(rows, isEmpty);
        UserScope.instance.selectForTesting('fixture-reader');
        expect(await tester.runAsync(
            () => ReadingFullScoreRepository().readReceipts()), isEmpty);
      } else {
        expect(rows!.single.attemptId, _attempt);
        expect(rows.single.correct, 0);
        expect(rows.single.answeredCount, 0);
      }
    });
  }

  for (final switchOwner in [false, true]) {
    testWidgets(
        'Late Reading receipt after UI timeout and Back, switch owner: $switchOwner',
        (tester) async {
      final gate = server.submitGate = Completer<void>();
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      await submitBlank(tester, switchOwner ? 390 : 320);
      for (var i = 0; i < 100 && server.answers == null; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(server.answers, isEmpty);
      await tester.pump(const Duration(seconds: 21));
      expect(find.textContaining('Chưa xác nhận được điểm'), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại').last);
      await tester.pumpAndSettle();
      expect(find.text('Làm đề 40 câu'), findsOneWidget);
      if (switchOwner) UserScope.instance.selectForTesting('second-reader');
      gate.complete();
      // Allow the real transport decoder to deliver the delayed fixture.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      expect(find.byType(CloudReadingScreen), findsOneWidget);
      // Changing owner invalidates the old scoring CTA independently.
      if (!switchOwner) {
        expect(find.text('Làm đề 40 câu'), findsOneWidget);
      }
      expect(find.text('Đúng 0/40 câu'), findsNothing);
      expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
          hasLength(1));
      expect(server.calls, isNot(contains('get_reading_full_exam_review')));
      final rows = await tester.runAsync(
          () => ReadingFullScoreRepository().readReceipts());
      if (switchOwner) {
        expect(rows, isEmpty);
        UserScope.instance.selectForTesting('fixture-reader');
        expect(await tester.runAsync(
            () => ReadingFullScoreRepository().readReceipts()), isEmpty);
      } else {
        expect(rows, hasLength(1));
        expect(rows!.single.attemptId, _attempt);
        expect(rows.single.correct, 0);
        expect(rows.single.answeredCount, 0);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Retry after a late valid acknowledgement reuses the receipt',
      (tester) async {
    final gate = server.submitGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await submitBlank(tester, 390);
    for (var i = 0; i < 100 && server.answers == null; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(server.answers, isEmpty);
    await tester.pump(const Duration(seconds: 21));
    expect(find.textContaining('Chưa xác nhận được điểm'), findsOneWidget);
    gate.complete();
    // Receipt is retained, but a late response cannot navigate by itself.
    List<ReadingFullPracticeScore>? rows;
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      rows = await tester.runAsync(
          () => ReadingFullScoreRepository().readReceipts());
      if (rows?.isNotEmpty == true) break;
    }
    expect(rows, hasLength(1));
    final original = rows!.single;
    expect(original.correct, 0);
    expect(find.text('Đúng 0/40 câu'), findsNothing);
    expect(find.text('Thử gửi lại'), findsOneWidget);
    expect(server.calls, isNot(contains('get_reading_full_exam_review')));
    await tester.tap(find.text('Thử gửi lại'));
    await waitFor(tester, find.text('Đúng 0/40 câu'));
    await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
        hasLength(1));
    final retained = await tester.runAsync(
        () => ReadingFullScoreRepository().readReceipts());
    expect(retained, hasLength(1));
    expect(retained!.single.toJson(), original.toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Explicit pending retry preserves the same frozen attempt',
      (tester) async {
    final gate = server.submitGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await submitBlank(tester, 390);
    for (var i = 0; i < 100 && server.answers == null; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(server.answers, isEmpty);
    await tester.pump(const Duration(seconds: 21));
    expect(find.textContaining('Chưa xác nhận được điểm'), findsOneWidget);
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
        hasLength(1));
    await tester.tap(find.text('Thử gửi lại'));
    await tester.pump();
    for (var i = 0; i < 100 &&
        server.calls.where((name) => name == 'submit_reading_full_exam').length <
            2; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    // Both mock requests assert the same attempt ID and the frozen blank map.
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
        hasLength(2));
    expect(server.answers, isEmpty);
    expect(server.calls.where((name) => name == 'begin_reading_full_exam'),
        hasLength(1));
    gate.complete();
    await waitFor(tester, find.text('Đúng 0/40 câu'));
    await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
    final rows = await tester.runAsync(
        () => ReadingFullScoreRepository().readReceipts());
    expect(rows, hasLength(1));
    expect(rows!.single.correct, 0);
    expect(rows.single.answeredCount, 0);
    expect(server.calls.where((name) => name == 'get_reading_full_exam_review'),
        hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Late result with score beyond frozen answers is not retained',
      (tester) async {
    final gate = server.submitGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await submitBlank(tester, 320);
    for (var i = 0; i < 100 && server.answers == null; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(server.answers, isEmpty);
    await tester.pump(const Duration(seconds: 21));
    expect(find.textContaining('Chưa xác nhận được điểm'), findsOneWidget);
    // The fixture now returns score 3 for zero frozen answers.
    server.mode = 'ready';
    await tester.tap(find.byTooltip('Quay lại').last);
    await tester.pumpAndSettle();
    gate.complete();
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('Làm đề 40 câu'), findsOneWidget);
    expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
        hasLength(1));
    expect(server.calls, isNot(contains('get_reading_full_exam_review')));
    expect(await tester.runAsync(
        () => ReadingFullScoreRepository().readReceipts()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final throwOnFailure in [false, true]) {
    testWidgets('retry local save without resubmit, throw: $throwOnFailure',
        (tester) async {
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _FailReceiptOnce(throwOnFailure: throwOnFailure);
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
      await submitBlank(tester, throwOnFailure ? 390 : 320);
      await waitFor(tester, find.text('Lưu lại kết quả'));
      expect(find.text('Đúng 0/40 câu'), findsOneWidget);
      final unsaved = await tester.runAsync(
          () => ReadingFullScoreRepository().readEvidence());
      expect(unsaved?.count, 0);
      final callsBeforeSave = server.calls.where(
          (name) => name == 'submit_reading_full_exam').length;
      await tester.tap(find.text('Lưu lại kết quả'));
      await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
      expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
          hasLength(callsBeforeSave));
      final saved = await tester.runAsync(
          () => ReadingFullScoreRepository().readEvidence());
      expect(saved?.correct, 0);
      expect(saved?.total, 40);
      expect(saved?.count, 1);
      final retained = await tester.runAsync(
          () => ReadingFullScoreRepository().readReceipts());
      expect(retained?.single.answeredCount, 0);
      expect(store.writes, hasLength(2));
      expect(store.writes.last, store.writes.first);
      await waitFor(tester, find.text('Câu sai (0)'));
      await tester.tap(find.byKey(const ValueKey('reading-review-incorrect')));
      await tester.pumpAndSettle();
      expect(find.text('Đúng 0/40 câu'), findsOneWidget);
      expect(find.text('Sai 0 • Bỏ trống 40'), findsOneWidget);
      expect(find.text('Đang xem 0/40 câu'), findsOneWidget);
      expect(find.text('Không có câu nào trong mục này.'), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);
      expect(server.calls.where((name) => name == 'submit_reading_full_exam'),
          hasLength(1));
      expect(tester.takeException(), isNull);
    });

  }
}
