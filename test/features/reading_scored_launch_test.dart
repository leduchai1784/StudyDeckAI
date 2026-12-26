import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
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
  int detailCalls = 0;
  Completer<void>? heldDetail;

  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [_item];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async {
    detailCalls++;
    final hold = heldDetail;
    heldDetail = null;
    if (hold != null) await hold.future;
    return _parts;
  }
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
  bool denyContent = false;
  Completer<void>? heldContent;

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
        final deny = denyContent;
        final hold = heldContent;
        heldContent = null;
        if (hold != null) await hold.future;
        if (deny) return reply({'code': '42501', 'message': 'Not released'}, 400);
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

  Future<void> waitForContentCalls(WidgetTester tester, int count) async {
    final elapsed = Stopwatch()..start();
    while (server.calls.where((call) => call == 'get_reading_full_exam').length < count &&
        elapsed.elapsed < const Duration(seconds: 6)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(server.calls.where((call) => call == 'get_reading_full_exam'),
        hasLength(count));
  }

  for (final (width, scale) in [(320.0, 1.0), (390.0, 1.5)]) {
    testWidgets('Reading book readiness keeps position at $width $scale',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final gate = Completer<void>();
      server.heldContent = gate;
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: CloudReadingScreen(
            service: _Catalog(), assessmentService: server.service),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambridge IELTS 15'));
      await tester.pumpAndSettle();
      await waitForContentCalls(tester, 1);
      final preview = find.text('Xem đề');
      final before = tester.getRect(preview);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(server.calls, ['get_reading_full_exam']);
      gate.complete();
      await waitFor(tester, find.text('Làm đề 40 câu'));
      expect(tester.getRect(preview), before);
      expect(server.calls, ['get_reading_full_exam']);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.text('Xem trước · Không chấm điểm'), findsOneWidget);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(server.calls, ['get_reading_full_exam']);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Làm đề 40 câu'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('stale Reading book readiness cannot expose score after owner changes',
      (tester) async {
    final gate = Completer<void>();
    server.heldContent = gate;
    await tester.pumpWidget(MaterialApp(
      home: CloudReadingScreen(
          service: _Catalog(), assessmentService: server.service),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambridge IELTS 15'));
    await tester.pumpAndSettle();
    await waitForContentCalls(tester, 1);
    server.denyContent = true;
    UserScope.instance.selectForTesting('other-reading-owner');
    await tester.pump();
    // The injected AssessmentService is bound to the original lease.
    // A replacement owner cannot reuse it for a new RPC.
    gate.complete();
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Xem đề'), findsOneWidget);
    expect(find.text('Làm đề 40 câu'), findsNothing);
    expect(server.calls, ['get_reading_full_exam']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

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
      await tester.tap(find.text('Cambridge IELTS 15'));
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

  Future<void> captureRetry(WidgetTester tester, GlobalKey shot, String name) async {
    final capture = Platform.environment['LEARNING_SEARCH_CAPTURE_DIR'];
    if (capture == null) return;
    final boundary = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$capture/$name.png').writeAsBytes(data.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Reading rechecks failed book readiness without duplicate RPC at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      server.denyContent = true;
      final failedGate = Completer<void>();
      server.heldContent = failedGate;
      final catalog = _Catalog();
      final shot = GlobalKey();
      if (Platform.environment['LEARNING_SEARCH_CAPTURE_DIR'] != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle
                .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
      }
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: width == 320 ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: RepaintBoundary(key: shot, child: child!),
        ),
        home: CloudReadingScreen(
            service: catalog, assessmentService: server.service),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambridge IELTS 15'));
      await tester.pumpAndSettle();
      await waitForContentCalls(tester, 1);
      final preview = find.text('Xem đề');
      final before = tester.getRect(preview);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      failedGate.complete();
      final retry = find.widgetWithText(SecondaryButton, 'Kiểm tra lại chấm điểm');
      await waitFor(tester, retry);
      expect(tester.getRect(preview), before);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(server.calls, ['get_reading_full_exam']);
      expect(catalog.detailCalls, 1);
      await captureRetry(tester, shot, '${width.toInt()}-reading-readiness-retry');

      // Two callbacks before rebuild must start just one new public detail
      // read and subsequently just one exact readiness RPC. Hold the public
      // read directly in the widget test zone to observe a deterministic
      // pending frame before releasing the asynchronous HTTP request.
      server.denyContent = false;
      final gate = Completer<void>();
      catalog.heldDetail = gate;
      final callback = tester.widget<SecondaryButton>(retry).onPressed!;
      callback();
      callback();
      await tester.pumpAndSettle();
      expect(catalog.detailCalls, 2);
      expect(catalog.heldDetail, isNull);
      expect(gate.isCompleted, isFalse);
      expect(server.calls, ['get_reading_full_exam']);
      expect(find.text('Đang kiểm tra…'), findsOneWidget);
      expect(retry, findsNothing);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(tester.getRect(preview), before);
      gate.complete();
      await waitForContentCalls(tester, 2);
      await waitFor(tester, find.text('Làm đề 40 câu'));
      expect(tester.getRect(preview), before);
      expect(server.calls, ['get_reading_full_exam', 'get_reading_full_exam']);
      await captureRetry(tester, shot, '${width.toInt()}-reading-readiness-recovered');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Home Reading direct preview can retry readiness in place',
      (tester) async {
    server.denyContent = true;
    await tester.pumpWidget(MaterialApp(
      home: CloudReadingScreen(service: _Catalog(),
          assessmentService: server.service, initialTestId: _item.id),
    ));
    await tester.pumpAndSettle();
    final retry = find.widgetWithText(SecondaryButton, 'Kiểm tra lại chấm điểm');
    await waitFor(tester, retry);
    expect(find.textContaining('Đề chỉ xem'), findsOneWidget);
    expect(find.text('Làm đề 40 câu'), findsNothing);
    await tester.tap(find.text('Câu hỏi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Fixture prompt 1'), findsWidgets);
    final answer = find.byKey(ValueKey(
        'preview-answer-1-${UserScope.instance.generation}'));
    await tester.ensureVisible(answer);
    await tester.enterText(answer, 'synthetic answer');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('synthetic answer'), findsOneWidget);
    server.denyContent = false;
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await waitFor(tester, find.text('Làm đề 40 câu'));
    expect(find.textContaining('Fixture prompt 1'), findsWidgets);
    expect(find.text('synthetic answer'), findsOneWidget);
    expect(server.calls, ['get_reading_full_exam', 'get_reading_full_exam']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('old Reading retry callback is inert after account leaves',
      (tester) async {
    server.denyContent = true;
    await tester.pumpWidget(MaterialApp(
      home: CloudReadingScreen(service: _Catalog(),
          assessmentService: server.service, initialTestId: _item.id),
    ));
    await tester.pumpAndSettle();
    final retry = find.widgetWithText(SecondaryButton, 'Kiểm tra lại chấm điểm');
    await waitFor(tester, retry);
    final callback = tester.widget<SecondaryButton>(retry).onPressed!;
    UserScope.instance.selectForTesting(null);
    await tester.pump();
    callback();
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(find.text('Làm đề 40 câu'), findsNothing);
    expect(server.calls, ['get_reading_full_exam']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest Reading view stays reference-only without readiness retry',
      (tester) async {
    UserScope.instance.selectForTesting(null);
    await tester.pumpWidget(MaterialApp(
      home: CloudReadingScreen(service: _Catalog(),
          assessmentService: server.service, initialTestId: _item.id),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đề chỉ xem'), findsOneWidget);
    expect(find.text('Kiểm tra lại chấm điểm'), findsNothing);
    expect(find.text('Làm đề 40 câu'), findsNothing);
    expect(server.calls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
