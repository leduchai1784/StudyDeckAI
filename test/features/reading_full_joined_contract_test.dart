import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_full_exam.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _path = String.fromEnvironment('READING_JOINED_CONTRACT');
const _entry = ReadingCatalogItem(
    id: 'cam-15-4', title: 'Fixture only', book: 15, number: 4, questionCount: 40);

class _Catalog extends ReadingCatalogService {
  _Catalog(this.dto);
  final Map<String, dynamic> dto;

  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [_entry];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem item) async {
    final sections = (dto['sections'] as List).cast<Map>();
    final questions = (dto['questions'] as List).cast<Map>();
    return [
      for (var part = 0; part < 3; part++)
        ReadingCatalogPassage(
          id: sections[part]['id'] as String,
          title: sections[part]['title'] as String,
          html: sections[part]['body'] as String,
          part: part + 1,
          questions: [
            for (final row in questions
                .skip(part * 13)
                .take(part == 2 ? 14 : 13))
              {
                'id': row['id'],
                'question_number': row['number'],
                'question_type': row['type'],
                'question_text': row['prompt'],
              },
          ],
        ),
    ];
  }
}

void main() {
  if (_path.isEmpty) return;
  final data = jsonDecode(File(_path).readAsStringSync()) as Map<String, dynamic>;
  final public = data['advertised'] as Map<String, dynamic>;
  final catalog = _Catalog(public);
  test('actual SQL public payload is fully eligible in the Flutter model', () async {
    final exam = ReadingFullExam.parse(_entry, await catalog.loadTest(_entry), public);
    expect(exam.questions, hasLength(40));
    expect(exam.parts, hasLength(3));
  });

  late SupabaseClient client;
  late AssessmentService service;
  final calls = <String>[];
  setUp(() {
    UserScope.instance.selectForTesting('synthetic-sql-owner');
    calls.clear();
    client = SupabaseClient('https://joined-fixture.invalid', 'fixture-public',
        httpClient: MockClient((request) async {
      final method = request.url.pathSegments.last;
      calls.add(method);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final Object? response;
      switch (method) {
        case 'get_reading_full_exam':
          expect(body['p_test_id'], _entry.id);
          response = public;
          break;
        case 'begin_reading_full_exam':
          expect(body['p_test_id'], _entry.id);
          response = data['attempt'];
          break;
        case 'submit_reading_full_exam':
          expect(body['p_attempt_id'], data['attempt']);
          expect(body['p_answers'], data['picks']);
          response = data['result'];
          break;
        case 'get_reading_full_exam_review':
          expect(body['p_attempt_id'], data['attempt']);
          response = data['reviewed'];
          break;
        default:
          fail('Unexpected Reading RPC');
      }
      return http.Response(jsonEncode(response), 200, request: request,
          headers: {'content-type': 'application/json'});
    }));
    service = AssessmentService(client);
  });
  tearDown(() async {
    await client.dispose();
    UserScope.instance.selectForTesting(null);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('SQL-generated Reading contract from catalog at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: CloudReadingScreen(service: catalog, assessmentService: service)));
      await tester.pumpAndSettle();

      Future<void> waitFor(Finder finder) async {
        final watch = Stopwatch()..start();
        while (finder.evaluate().isEmpty &&
            watch.elapsed < const Duration(seconds: 7)) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(finder, findsWidgets);
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        await tester.tap(finder.hitTestable());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tap(find.text('Cambridge 15 · Test 4'));
      await tap(find.text('Làm đề 40 câu'));
      await tap(find.text('Câu hỏi'));
      await tap(find.byKey(const ValueKey('reading-full-answer-1-TRUE')));
      final scroll = find.descendant(
          of: find.byType(ListView), matching: find.byType(Scrollable)).first;
      final fill = find.byKey(const ValueKey('reading-full-answer-2'));
      await tester.scrollUntilVisible(fill, 180, scrollable: scroll);
      await tester.enterText(fill, 'OAK BRIDGE');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tap(find.text('Phần 3'));
      expect(find.text('Câu 27'), findsOneWidget);
      final multiple = find.byKey(const ValueKey('reading-full-answer-33-A'));
      final vertical = find.descendant(
        of: find.byType(ListView),
        matching: find.byWidgetPredicate(
            (widget) => widget is Scrollable &&
                widget.axisDirection == AxisDirection.down),
      ).first;
      for (var step = 0; step < 24 && multiple.evaluate().isEmpty; step++) {
        final viewport = tester.getRect(vertical);
        await tester.dragFrom(
          Offset(viewport.left + 8, viewport.center.dy),
          const Offset(0, -250),
        );
        await tester.pumpAndSettle();
      }
      expect(multiple, findsOneWidget);
      await tester.ensureVisible(multiple);
      await tester.pumpAndSettle();
      await tap(multiple);
      expect(find.text('Đã trả lời 3/40 câu'), findsOneWidget);
      await tap(find.text('Nộp đề'));
      await tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
      await waitFor(find.text('Đúng 2/40 câu'));
      expect(find.text('Sai 1 • Bỏ trống 37'), findsOneWidget);
      await waitFor(find.text('Đáp án: TRUE'));
      expect(calls, [
        'get_reading_full_exam',
        'begin_reading_full_exam',
        'submit_reading_full_exam',
        'get_reading_full_exam_review',
      ]);
      expect(tester.takeException(), isNull);
    });
  }
}
