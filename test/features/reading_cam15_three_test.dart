import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_cam15_three_pin.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_full_exam.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/reading_cam15_three_receipts.dart';
import 'package:studydeck_ai/services/reading_cam15_three_service.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _examId = 'cam-15-3';
const _attempt = 'd113c095-9b9b-45dc-8830-f4a90007db17';
const _item = ReadingCatalogItem(
    id: _examId,
    title: 'Reading fixture',
    book: 15,
    number: 3,
    questionCount: 40);

String _id(int n) => '${_examId}_q$n';

// Host test only: derive public fixture from the exact existing repository
// source. Never copy private source keys/explanations into a DTO or report.
class _PublicFixture {
  _PublicFixture() {
    final raw =
        jsonDecode(File('assets/data/reading_tests.json').readAsStringSync())
            as List;
    final source = raw.singleWhere((x) => x['testId'] == _examId) as Map;
    final passages = source['passages'] as List;
    final rows =
        passages.expand((p) => p['questions'] as List).cast<Map>().toList();
    final headings = _bank(rows[13], roman: true, equals: true);
    final endings = _bank(rows[26], equals: true);
    final summary = _bank(rows[31], equals: true);

    parts = [
      for (final p in passages)
        ReadingCatalogPassage(
          id: p['youpassId'] as String,
          title: p['title'] as String,
          part: p['partNumber'] as int,
          html: p['contentHtml'] as String,
          questions: [
            for (final q in p['questions'] as List)
              {
                'id': _id((q['number'] ?? q['id']) as int),
                'passage_id': p['youpassId'],
                'question_number': q['number'] ?? q['id'],
                'question_type': q['type'],
                'question_text': q['question_text'],
                'group_id': q['groupId']?.toString(),
                'group_html': q['groupHtml'],
                'question_html': q['questionHtml'],
                'block_config': {
                  ...Map<String, dynamic>.from(
                      _public(q['_blockConfig'] ?? {}) as Map),
                  'studydeck_question': _public({
                    for (final key in [
                      'blockId',
                      'blockTitle',
                      'displayType',
                      'sectionOptions'
                    ])
                      if ((q as Map).containsKey(key)) key: q[key],
                  }),
                  'studydeck_source': {
                    'original_id': q['id'],
                    'test_id': _examId,
                    'source_file': 'assets/data/reading_tests.json',
                    'owner_authorized': true,
                    'review_status': 'pending',
                  },
                },
              },
          ],
        ),
    ];
    questions = [
      for (final (i, row) in rows.indexed)
        {
          'id': _id(i + 1),
          'number': i + 1,
          'type': row['type'],
          'prompt': row['question_text'],
          'options': i >= 13 && i < 20
              ? headings
              : i >= 26 && i < 31
                  ? endings
                  : i >= 31 && i < 36
                      ? summary
                      : i >= 36
                          ? _bank(row)
                          : null,
        }
    ];
  }

  late final List<ReadingCatalogPassage> parts;
  late final List<Map<String, dynamic>> questions;

  static Object? _public(Object? value) {
    if (value is Map) {
      return {
        for (final entry in value.entries)
          if (!const {
            'answer',
            'answers',
            'correctanswer',
            'correctanswers',
            'correctindex',
            'answerkey',
            'explanation',
            'explanations',
            'solution',
            'solutions'
          }.contains(entry.key
              .toString()
              .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
              .toLowerCase()))
            entry.key: _public(entry.value)
      };
    }
    if (value is List) return value.map(_public).toList();
    return value;
  }

  static List<Map<String, String>> _bank(Map head,
      {bool roman = false, bool equals = false}) {
    final pattern = roman
        ? RegExp(r'^([ivx]+)=\s*(.+)$', caseSensitive: false)
        : equals
            ? RegExp(r'^([A-Z])=\s*(.+)$')
            : RegExp(r'^([A-Z])[.)]\s+(.+)$');
    return [
      for (final option in head['options'] as List)
        {
          'value': pattern.firstMatch((option as String).trim())!.group(1)!,
          'label': pattern.firstMatch(option.trim())!.group(2)!.trim(),
        }
    ];
  }

  Map<String, dynamic> dto() => {
        'resource_id': _examId,
        'kind': 'reading',
        'release_sha': ReadingCam15ThreePin.releaseSha,
        'sections': [
          for (final p in parts) {'id': p.id, 'title': p.title, 'body': p.html}
        ],
        'questions': jsonDecode(jsonEncode(questions)),
      };

  // Mock-only artificial grading: deliberately not the Cambridge answer bank.
  String mockAnswer(int n) {
    if (n == 14) return 'i';
    if (n == 27) return 'B';
    if (n == 28) return 'B';
    final bank = questions[n - 1]['options'] as List?;
    return bank == null
        ? (n <= 7 ? 'TRUE' : 'fixture-word')
        : bank.first['value'] as String;
  }
}

class _Catalog extends ReadingCatalogService {
  _Catalog(this.fixture);
  final _PublicFixture fixture;
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [_item];
  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async =>
      fixture.parts;
}

class _Server {
  _Server() {
    client = SupabaseClient('https://candidate.invalid', 'fixture-public-key',
        httpClient: MockClient(_handle));
    exact = ReadingCam15ThreeService(client);
    legacy = AssessmentService(client);
  }
  late final SupabaseClient client;
  late final ReadingCam15ThreeService exact;
  late final AssessmentService legacy;
  final fixture = _PublicFixture();
  Completer<void>? submitGate;
  final calls = <String>[];
  String mode = 'ready';
  Map<String, dynamic>? answers;

  http.Response _response(http.Request request, Object data,
          [int status = 200]) =>
      http.Response(jsonEncode(data), status,
          request: request, headers: {'content-type': 'application/json'});

  Future<http.Response> _handle(http.Request request) async {
    final name = request.url.pathSegments.last;
    calls.add(name);
    final params = jsonDecode(request.body) as Map;
    switch (name) {
      case 'get_reading_cam15_3_exam':
        expect(params, {'p_test_id': _examId});
        if (mode == 'missing') {
          return _response(
              request, {'code': 'PGRST202', 'message': 'Not found'}, 404);
        }
        final dto = fixture.dto();
        if (mode == 'wrong-release') dto['release_sha'] = 'other';
        if (mode == 'prior-q6-only-release') {
          dto['release_sha'] =
              '49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8';
        }
        if (mode == 'wrong-section') {
          (dto['sections'] as List)[0]['body'] = 'drift';
        }
        if (mode == 'wrong-bank') {
          (dto['questions'] as List)[13]['options'][0]['label'] = 'drift';
        }
        if (mode == 'leak') {
          (dto['questions'] as List)[0]['answer'] = 'fixture-only';
        }
        return _response(request, dto);
      case 'begin_reading_cam15_3_exam':
        expect(params['p_test_id'], _examId);
        expect(params.keys.toSet(), {'p_test_id', 'p_submission_key'});
        return _response(request, _attempt);
      case 'submit_reading_cam15_3_exam':
        expect(params.keys.toSet(), {'p_attempt_id', 'p_answers'});
        expect(params['p_attempt_id'], _attempt);
        answers = Map<String, dynamic>.from(params['p_answers'] as Map);
        await submitGate?.future;
        final score = answers!.entries
            .where((entry) =>
                entry.value ==
                fixture.mockAnswer(int.parse(entry.key.split('_q').last)))
            .length;
        return _response(request, {
          'result_id': _attempt,
          'score': score,
          'total_questions': 40,
          'band_score': null,
          'score_origin': 'server_exact_cam15_3_pending_v1',
          'release_sha': mode == 'wrong-result'
              ? 'other'
              : ReadingCam15ThreePin.releaseSha,
        });
      case 'get_reading_cam15_3_exam_review':
        expect(params, {'p_attempt_id': _attempt});
        return _response(request, {
          'attempt_id': _attempt,
          'release_sha': mode == 'wrong-review'
              ? 'other'
              : ReadingCam15ThreePin.releaseSha,
          'submitted_answers': answers,
          'transcripts': {},
          'questions': {
            for (var n = 1; n <= 40; n++)
              _id(n): {
                'answer': fixture.mockAnswer(n),
                'alternatives': [],
                'explanation': 'Synthetic transport explanation',
              },
          }
        });
      default:
        fail('Unexpected RPC; exam must never use legacy fallback');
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
    if (key == 'flutter.user:candidate-fixture-reader:private:v1') {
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

void main() {
  late _Server server;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('candidate-fixture-reader');
    server = _Server();
  });
  tearDown(() async {
    await server.client.dispose();
    UserScope.instance.selectForTesting(null);
  });

  test('source-derived exact public candidate pin and 40 IDs', () async {
    final dto = await server.exact.getContent();
    final exam = ReadingFullExam.parse(_item, server.fixture.parts, dto);
    expect(exam.questions, hasLength(40));
    expect(exam.questions.elementAt(13).options.map((o) => o.value),
        ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x']);
    expect(exam.questions.elementAt(26).options.map((o) => o.value),
        ['A', 'B', 'C', 'D', 'E', 'F']);
    expect(exam.questions.elementAt(27).options,
        exam.questions.elementAt(26).options);
    expect(server.calls, ['get_reading_cam15_3_exam']);
  });

  for (final mode in [
    'missing', 'wrong-release', 'prior-q6-only-release', 'wrong-bank', 'leak',
  ]) {
    test('candidate content fails closed: $mode (no legacy fallback)',
        () async {
      server.mode = mode;
      await expectLater(server.exact.getContent(), throwsA(anything));
      expect(server.calls, ['get_reading_cam15_3_exam']);
    });
  }

  test('wrong section or drifted local catalog is not accepted', () async {
    server.mode = 'wrong-section';
    final dto = await server.exact.getContent();
    expect(() => ReadingFullExam.parse(_item, server.fixture.parts, dto),
        throwsFormatException);
    server.mode = 'ready';
    final fresh = await server.exact.getContent();
    final first = server.fixture.parts.first;
    final drifted = [
      ReadingCatalogPassage(
          id: first.id,
          title: first.title,
          part: first.part,
          html: '${first.html} ',
          questions: first.questions),
      ...server.fixture.parts.skip(1)
    ];
    expect(() => ReadingFullExam.parse(_item, drifted, fresh),
        throwsFormatException);
  });

  test('result and review release mismatches cannot surface scores/keys',
      () async {
    server.mode = 'wrong-result';
    await expectLater(
        server.exact.submit(_attempt, {_id(14): 'i'}), throwsFormatException);
    server.mode = 'wrong-review';
    await expectLater(server.exact.review(_attempt), throwsFormatException);
    expect(server.calls,
        ['submit_reading_cam15_3_exam', 'get_reading_cam15_3_exam_review']);
  });

  test('stale owner is blocked before any candidate RPC', () async {
    UserScope.instance.selectForTesting('candidate-other-reader');
    await expectLater(server.exact.getContent(), throwsA(anything));
    await expectLater(server.exact.begin('fixture-key'), throwsA(anything));
    await expectLater(
        server.exact.submit(_attempt, {_id(14): 'i'}), throwsA(anything));
    await expectLater(server.exact.review(_attempt), throwsA(anything));
    expect(server.calls, isEmpty);
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    final stopwatch = Stopwatch()..start();
    while (finder.evaluate().isEmpty &&
        stopwatch.elapsed < const Duration(seconds: 8)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: CloudReadingScreen(
            service: _Catalog(server.fixture),
            assessmentService: server.legacy,
            cam15ThreeService: server.exact,
            initialTestId: _examId)));
    await tester.pumpAndSettle();
  }

  testWidgets('missing candidate RPC shows view-only and never opens v1',
      (tester) async {
    server.mode = 'missing';
    await open(tester);
    await waitFor(tester, find.textContaining('Đề chỉ xem'));
    expect(find.text('Làm đề 40 câu'), findsNothing);
    expect(server.calls, ['get_reading_cam15_3_exam']);
  });

  testWidgets(
      'wrong release receipt blocks score and retry reuses blank attempt; review fails closed',
      (tester) async {
    await open(tester);
    await waitFor(tester, find.text('Làm đề 40 câu'));
    Future<void> tap(Finder finder) async {
      await tester.tap(finder.hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await tap(find.text('Làm đề 40 câu'));
    await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
    server.mode = 'wrong-result';
    await tap(find.text('Sang câu hỏi'));
    await tap(find.text('Nộp đề'));
    await tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
    await waitFor(tester, find.textContaining('Chưa xác nhận được điểm'));
    expect(find.text('Tổng kết Reading'), findsNothing);
    expect(await tester.runAsync(() => Cam15ThreeReceipts().read()), isEmpty);
    expect(server.answers, isEmpty);
    expect(server.calls.where((x) => x == 'begin_reading_cam15_3_exam'),
        hasLength(1));
    server.mode = 'wrong-review';
    await tap(find.text('Thử gửi lại'));
    await waitFor(tester, find.text('Đúng 0/40 câu'));
    await waitFor(tester, find.text('Tải lại đáp án'));
    expect(find.text('Ôn đáp án'), findsNothing);
    server.mode = 'ready';
    await tap(find.text('Tải lại đáp án'));
    await waitFor(tester, find.text('Ôn đáp án'));
    expect(server.calls.where((x) => x == 'submit_reading_cam15_3_exam'),
        hasLength(2));
    expect(server.calls.where((x) => x == 'begin_reading_cam15_3_exam'),
        hasLength(1));
    expect(server.answers, isEmpty);
    final retained = await tester
        .runAsync(() => ReadingFullScoreRepository().readReceipts());
    expect(retained, isEmpty);
  });

  Future<void> submitBlank(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 740);
    addTearDown(tester.view.reset);
    await open(tester);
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
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Nộp đề'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  for (final switchOwner in [false, true]) {
    testWidgets('Back during server grading, switch owner: $switchOwner', (
      tester,
    ) async {
      final gate = server.submitGate = Completer<void>();
      await submitBlank(tester, switchOwner ? 390 : 320);
      for (var i = 0; i < 100 && server.answers == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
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
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(
        server.calls.where((name) => name == 'submit_reading_cam15_3_exam'),
        hasLength(1),
      );
      expect(server.calls, isNot(contains('get_reading_cam15_3_exam_review')));
      final rows = await tester.runAsync(() => Cam15ThreeReceipts().read());
      if (switchOwner) {
        expect(rows, isEmpty);
        UserScope.instance.selectForTesting('candidate-fixture-reader');
        expect(
          await tester.runAsync(() => Cam15ThreeReceipts().read()),
          isEmpty,
        );
      } else {
        expect(rows!.single.attemptId, _attempt);
        expect(rows.single.correct, 0);
      }
    });
  }

  for (final throwOnFailure in [false, true]) {
    testWidgets('retry local save without resubmit, throw: $throwOnFailure', (
      tester,
    ) async {
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _FailReceiptOnce(throwOnFailure: throwOnFailure);
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(
        () => SharedPreferencesStorePlatform.instance = originalStore,
      );
      await submitBlank(tester, throwOnFailure ? 390 : 320);
      await waitFor(tester, find.text('Lưu lại kết quả'));
      expect(find.text('Đúng 0/40 câu'), findsOneWidget);
      final unsaved = await tester.runAsync(() => Cam15ThreeReceipts().read());
      expect(unsaved, isEmpty);
      final callsBeforeSave = server.calls
          .where((name) => name == 'submit_reading_cam15_3_exam')
          .length;
      await tester.tap(find.text('Lưu lại kết quả'));
      await waitFor(tester, find.text('Đã lưu điểm trên thiết bị này.'));
      expect(
        server.calls.where((name) => name == 'submit_reading_cam15_3_exam'),
        hasLength(callsBeforeSave),
      );
      final saved = await tester.runAsync(() => Cam15ThreeReceipts().read());
      expect(saved?.single.correct, 0);
      expect(saved?.single.answered, 0);
      expect(saved?.length, 1);
      expect(store.writes, hasLength(2));
      expect(store.writes.last, store.writes.first);
      UserScope.instance.selectForTesting('other');
      await tester.pumpAndSettle();
      expect(find.text('Đúng 0/40 câu'), findsNothing);
      expect(await tester.runAsync(() => Cam15ThreeReceipts().read()), isEmpty);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('candidate Roman and shared banks, result and review at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      await open(tester);
      await waitFor(tester, find.text('Làm đề 40 câu'));
      Future<void> tap(Finder finder) async {
        await tester.tap(finder.hitTestable());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tap(find.text('Làm đề 40 câu'));
      await waitFor(tester, find.text('Đã trả lời 0/40 câu'));
      await tap(find.text('Câu hỏi'));
      await tap(find.byKey(const ValueKey('reading-full-part-2')));
      final list = find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      Finder option(int n, String value) =>
          find.byKey(ValueKey('reading-full-answer-$n-$value'));
      Future<void> choose(int n, String value) async {
        final target = option(n, value);
        final dropdown = find.byKey(ValueKey('reading-full-answer-$n-dropdown'));
        // The fixture's Roman and shared matching banks retain their verified
        // values. Open the matching dropdown; single choice remains a chip.
        final type = server.fixture.questions[n - 1]['type'];
        if (type == 'matching-info' || type == 'matching-heading') {
          await tester.scrollUntilVisible(dropdown, 180,
              scrollable: list, maxScrolls: 150);
          await tester.pumpAndSettle();
          await tester.ensureVisible(dropdown);
          await tap(dropdown);
          await tester.pumpAndSettle();
          await tester.ensureVisible(target.last);
          await tap(target.last);
          final selected = tester.widget<DropdownButton<String>>(dropdown);
          expect(selected.value, value);
          final item = selected.items!.firstWhere((i) => i.value == value);
          expect(((item.child as Padding).child as Text).data, startsWith('$value · '));
        } else {
          await tester.scrollUntilVisible(target, 180,
              scrollable: list, maxScrolls: 150);
          await tester.pumpAndSettle();
          await tester.ensureVisible(target);
          await tap(target);
          expect(tester.widget<FilterChip>(target).selected, isTrue);
          expect((tester.widget<FilterChip>(target).label as Text).data, startsWith('$value · '));
        }
      }

      await choose(14, 'i');
      await tap(find.byKey(const ValueKey('reading-full-part-3')));
      await choose(27, 'A');
      await choose(28, 'B');
      expect(find.text('Đã trả lời 3/40 câu'), findsOneWidget);
      await tap(find.text('Bài đọc'));
      await tap(find.text('Câu hỏi'));
      expect(find.text('Đã trả lời 3/40 câu'), findsOneWidget);
      await tap(find.text('Nộp đề'));
      expect(
          find.text('Còn 37 câu bỏ trống hoặc chưa chọn đủ.'), findsOneWidget);
      await tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
      await waitFor(tester, find.text('Tổng kết Reading'));
      expect(server.answers, {_id(14): 'i', _id(27): 'A', _id(28): 'B'});
      expect(find.text('Đúng 2/40 câu'), findsOneWidget);
      await waitFor(tester, find.text('Ôn đáp án'));
      expect(find.text('Câu sai (1)'), findsOneWidget);
      expect(find.text('Bỏ trống (37)'), findsOneWidget);
      expect(server.calls, [
        'get_reading_cam15_3_exam',
        'begin_reading_cam15_3_exam',
        'submit_reading_cam15_3_exam',
        'get_reading_cam15_3_exam_review'
      ]);
      final receipt = await tester.runAsync(() => Cam15ThreeReceipts().read());
      expect(receipt?.single.answered, 3);
      expect(receipt?.single.correct, 2);
      final retained = await tester
          .runAsync(() => ReadingFullScoreRepository().readReceipts());
      expect(retained, isEmpty); // No Cam15-3 result is misfiled as cam15-4.
      expect(tester.takeException(), isNull);
    });
  }
}
