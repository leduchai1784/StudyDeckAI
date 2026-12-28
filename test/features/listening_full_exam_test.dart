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
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_full_exam_repository.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_full_exam.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_full_exam_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const owner = 'synthetic-listener';
const attempt = 'synthetic-attempt';
const candidate = ListeningFullExam.candidate;
const item = ListeningTest(
  id: candidate,
  title: 'Synthetic Listening fixture',
  subtitle: 'Synthetic data only',
  bookSeries: 17,
  bandTarget: '',
  durationMinutes: 30,
  declaredTotalQuestions: 40,
  sections: [],
);

String questionId(int n) => 'synthetic-q$n';

Map<String, dynamic> payload({bool leak = false, int count = 40,
    bool badUrl = false, bool duplicate = false}) => {
  'resource_id': candidate,
  'kind': 'listening',
  'sections': [
    for (var n = 1; n <= 4; n++)
      {'id': 'section-$n', 'part': n, 'title': 'Synthetic part $n',
       'instruction': 'Answer the fixture questions.',
       'audio_url': badUrl ? 'http://fixture.invalid/audio' : 'https://fixture.invalid/part$n.mp3'},
  ],
  'questions': [
    for (var n = 1; n <= count; n++)
      {'id': duplicate && n == 2 ? questionId(1) : questionId(n),
       'section_id': 'section-${1+(n-1)~/10}', 'number': n,
       'type': n == 2 ? 'choice' : 'text', 'prompt': 'Synthetic prompt $n',
       'options': n == 2 ? [
         {'value': 'A', 'label': 'A. Option one'},
         {'value': 'B', 'label': 'B. Option two'},
       ] : null,
       if (leak && n == 1) 'answer': 'Private fixture key'},
  ],
};

Map<String, dynamic> review(Map<String, dynamic> answers) => {
  'attempt_id': attempt,
  'submitted_answers': answers,
  'transcripts': {
    for (var n = 1; n <= 4; n++) 'section-$n': 'Synthetic transcript for part $n only.',
  },
  'questions': {
    for (var n = 1; n <= 40; n++)
      questionId(n): {
        'answer': n == 2 ? 'B' : 'fixture',
        'explanation': 'Synthetic evidence $n',
        'correct': answers[questionId(n)] == (n == 2 ? 'B' : 'fixture'),
      },
  },
};

class _Server {
  _Server() {
    client = SupabaseClient('https://listening.invalid','fixture-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(_handle));
  }
  late final SupabaseClient client;
  String mode = 'ready';
  final calls = <String>[];
  final submissions = <Map<String, dynamic>>[];
  bool failSubmitOnce = false, failReviewOnce = false;

  Future<void> signIn() async {
    final jwt = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$jwt.test',
      'refresh_token': 'test-fixture-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z', 'app_metadata': {}, 'user_metadata': {}},
    }));
  }

  Future<http.Response> _handle(http.Request request) async {
    final method = request.url.pathSegments.last;
    calls.add(method);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    http.Response reply(Object data, [int status = 200]) => http.Response(
        jsonEncode(data), status, request: request,
        headers: {'content-type': 'application/json'});
    switch (method) {
      case 'is_listening_full_exam_available':
        expect(body, {'p_test_id': candidate});
        if (mode == 'missing') {
          return reply({'code':'PGRST202','message':'Not deployed'}, 404);
        }
        return reply(mode != 'disabled');
      case 'get_listening_full_exam':
        expect(body, {'p_test_id': candidate});
        return reply(payload(leak: mode == 'leak', count: mode == 'partial' ? 39 : 40));
      case 'begin_listening_full_exam':
        expect(body['p_test_id'], candidate);
        expect(body['p_submission_key'], isA<String>());
        return reply(attempt);
      case 'submit_listening_full_exam':
        expect(body.keys.toSet(), {'p_attempt_id','p_answers'});
        expect(body['p_attempt_id'], attempt);
        submissions.add(Map<String,dynamic>.from(body['p_answers'] as Map));
        if (failSubmitOnce) {
          failSubmitOnce = false;
          return reply({'code':'503','message':'Fixture unavailable'},503);
        }
        return reply({'result_id':attempt,'score':1,'total_questions':40,
          'band_score':null,'score_origin':'server_exact_v1'});
      case 'get_listening_full_exam_review':
        expect(body, {'p_attempt_id':attempt});
        if (failReviewOnce) {
          failReviewOnce = false;
          return reply({'code':'503','message':'Fixture unavailable'},503);
        }
        return reply(review(submissions.last));
      case 'get_listening_full_evidence':
        return reply({'count':1,'latest_score':0,'latest_total':40});
      default:
        fail('Unexpected Listening RPC');
    }
  }
}

// Deterministic media adapter: tests the real screen's prepare/resume boundary,
// no plugin or external media requests. The production adapter uses
// audioplayers for the exact server-loaded URL.
class _AudioFixture {
  final urls = <String>[];
  final resumed = <String>[];
  final rates = <double>[];
  Completer<void>? preparation;
  bool failResumeOnce = false;
  ListeningFullExamAudio create() => _FixturePlayer(this);
}

class _FixturePlayer implements ListeningFullExamAudio {
  _FixturePlayer(this.fixture);
  final _AudioFixture fixture;
  String? url;
  bool stopped = false;

  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();

  @override
  Future<void> prepare(String value) async {
    url = value;
    fixture.urls.add(value);
    final pending = fixture.preparation;
    if (pending != null) await pending.future;
  }

  @override
  Future<void> resume() async {
    // Deliberately record every invocation, even after a stop: the screen,
    // not the fixture, must reject stale source preparation.
    if (fixture.failResumeOnce) {
      fixture.failResumeOnce = false;
      throw StateError('Fixture playback failure');
    }
    fixture.resumed.add(url!);
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    fixture.rates.add(rate);
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> dispose() async {
    stopped = true;
  }
}

void main() {
  test('strict public Listening projection and exact all-40 identities', () {
    final exam = ListeningFullExam.fromPayload(payload());
    expect(exam.sections, hasLength(4));
    expect(exam.questions, hasLength(40));
    for (final bad in [
      payload(leak: true), payload(count: 39),
      payload(badUrl: true), payload(duplicate: true),
    ]) {
      expect(() => ListeningFullExam.fromPayload(bad), throwsFormatException);
    }
    final wrongId = payload()..['resource_id'] = 'another-test';
    expect(() => ListeningFullExam.fromPayload(wrongId), throwsFormatException);
  });

  test('review only trusts server correctness consistent with submitted total', () {
    final exam = ListeningFullExam.fromPayload(payload());
    final answers = {questionId(1): 'fixture', questionId(2): 'A'};
    final r = review(answers);
    final verified = ListeningFullReview.fromPayload(r, exam, attempt, answers, 1);
    expect(verified.questions[questionId(1)]?.correct, true);
    expect(verified.questions[questionId(2)]?.correct, false);
    expect(() => ListeningFullReview.fromPayload(r, exam, attempt, answers, 2),
        throwsFormatException);
    expect(() => ListeningFullReview.fromPayload(r, exam, attempt, {}, 0),
        throwsFormatException);
  });

  late _Server server;
  setUp(() async {
    server = _Server();
    await server.signIn();
    UserScope.instance.selectForTesting(owner);
    ListeningService.overrideForTesting = ListeningService(client: server.client);
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
    await server.client.dispose();
  });

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    final clock = Stopwatch()..start();
    while (!condition() && clock.elapsed < const Duration(seconds: 8)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(condition(), true);
  }

  Future<void> open(WidgetTester tester, {GlobalKey? shot, bool dark = false}) async {
    await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => shot == null
            ? child!
            : RepaintBoundary(key: shot, child: child),
        home: const CambridgeTestsListScreen(volume: 17, tests: [item])));
    await waitFor(tester, () => server.calls.contains('is_listening_full_exam_available'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  for (final mode in ['missing','disabled']) {
    testWidgets('Listening scored entry hidden for $mode', (tester) async {
      server.mode = mode;
      await open(tester);
      expect(find.text('Luyện nghe'), findsOneWidget);
      expect(find.text('Làm bài chấm điểm (40 câu)'), findsNothing);
      expect(server.calls, ['is_listening_full_exam_available']);
      expect(tester.takeException(), isNull);
    });
  }
  for (final mode in ['partial','leak']) {
    testWidgets('malformed server content does not create a Listening attempt ($mode)', (tester) async {
      server.mode = mode;
      await open(tester);
      final entry = find.text('Làm bài chấm điểm (40 câu)');
      await waitFor(tester, () => entry.evaluate().isNotEmpty);
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      // Do not pumpAndSettle while a deliberate loading spinner is active.
      // The Supabase mock uses a real decode isolate, so allow a real async turn.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await waitFor(tester, () => find.textContaining('Đề chưa mở chấm').evaluate().isNotEmpty);
      expect(server.calls, ['is_listening_full_exam_available','get_listening_full_exam']);
      expect(find.text('Nộp đề'), findsNothing);
    });
  }
  void expectReadable(WidgetTester tester, Finder finder, Color background) {
    final widget = tester.widget<Text>(finder);
    final foreground = widget.style?.color ??
        DefaultTextStyle.of(tester.element(finder)).style.color;
    expect(foreground, isNotNull);
    final f = foreground!.computeLuminance();
    final b = background.computeLuminance();
    final ratio = f > b ? (f + .05) / (b + .05) : (b + .05) / (f + .05);
    expect(ratio, greaterThanOrEqualTo(4.5));
  }

  for (final width in [320.0,390.0]) {
    for (final dark in [false, true]) {
    testWidgets('actual Cambridge route submits once, retries frozen answers and reviews at $width (${dark ? 'dark' : 'light'})',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width,844);
      addTearDown(tester.view.reset);
      server.failSubmitOnce = true;
      server.failReviewOnce = true;
      final capture = Platform.environment['LISTENING_FULL_CAPTURE_DIR'];
      final shot = GlobalKey();
      if (capture != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular','Medium','SemiBold','Bold']) {
            font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        });
      }
      Future<void> frame(String name) async {
        if (capture == null) return;
        await tester.pump();
        final boundary = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${dark ? 'dark-' : ''}${width.toInt()}-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      await open(tester, shot: shot, dark: dark);
      final entry = find.text('Làm bài chấm điểm (40 câu)');
      await waitFor(tester, () => entry.evaluate().isNotEmpty);
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      // Do not pumpAndSettle while a deliberate loading spinner is active.
      // The Supabase mock uses a real decode isolate, so allow a real async turn.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final field = find.byKey(const ValueKey('listening-full-answer-1'));
      await waitFor(tester, () => field.evaluate().isNotEmpty);
      expect(find.text('Đã trả lời 0/40 câu'), findsOneWidget);
      expect(find.text('Part 1'), findsOneWidget);
      expect(find.text('Part 4'), findsOneWidget);
      final partChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Part 1'));
      expect(partChip.selected, true);
      expect(partChip.selectedColor, AppColors.sky);
      expect(partChip.checkmarkColor, AppColors.ink);
      expectReadable(tester, find.text('Part 1'), AppColors.sky);
      await frame('practice');
      // Open settings without touching the media plugin or the fixture URL.
      final callCountBeforeSettings = server.calls.length;
      await tester.tap(find.byTooltip('Cài đặt âm thanh'));
      await tester.pumpAndSettle();
      expect(find.text('Tốc độ'), findsOneWidget);
      expect(find.text('Giọng đọc máy'), findsNothing);
      await tester.tap(find.text('1.25x'));
      await tester.pumpAndSettle();
      final rateChip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1.25x'));
      expect(rateChip.selected, true);
      expect(rateChip.selectedColor, AppColors.sky);
      expect(rateChip.checkmarkColor, AppColors.ink);
      expectReadable(tester, find.text('1.25x'), AppColors.sky);
      await frame('settings');
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      expect(server.calls.length, callCountBeforeSettings);
      await tester.ensureVisible(field);
      await tester.enterText(field,'fixture');
      await tester.pump();
      tester.testTextInput.hide();
      final choice = find.byKey(const ValueKey('listening-full-2-A'));
      await tester.scrollUntilVisible(choice,200,
          scrollable:find.byType(Scrollable).first);
      await tester.tap(choice);
      await tester.pump();
      expect(find.text('Đã trả lời 2/40 câu'), findsOneWidget);
      final answerChip = tester.widget<ChoiceChip>(choice);
      expect(answerChip.selectedColor, AppColors.sky);
      expect(answerChip.checkmarkColor, AppColors.ink);
      expectReadable(tester, find.text('A. Option one'), AppColors.sky);
      await tester.tap(find.text('Nộp đề'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Còn 38 câu bỏ trống.'),findsOneWidget);
      await tester.tap(find.descendant(of:find.byType(AlertDialog),matching:find.text('Nộp đề')));
      await tester.pump();
      final retry = find.text('Thử gửi lại');
      await waitFor(tester, () => find.textContaining('Chưa xác nhận được điểm').evaluate().isNotEmpty);
      expect(server.submissions, hasLength(1));
      await tester.tap(retry);
      await tester.pump();
      await waitFor(tester, () => find.text('Đúng 1/40 câu').evaluate().isNotEmpty);
      expect(server.submissions, hasLength(2));
      expect(server.submissions[1],server.submissions[0]);
      expect(server.submissions[0],{questionId(1):'fixture',questionId(2):'A'});
      expect(find.text('Sai 1 • Bỏ trống 38'),findsOneWidget);
      expect(find.text('2.5%'), findsOneWidget);
      expectReadable(tester, find.text('2.5%'), AppColors.mint);
      expect(find.text('Đã trả lời 2/40 câu'), findsOneWidget);
      await waitFor(tester, () => find.text('Tải lại đáp án').evaluate().isNotEmpty);
      await tester.tap(find.text('Tải lại đáp án'));
      await tester.pump();
      await waitFor(tester, () => find.text('Ôn đáp án').evaluate().isNotEmpty);
      expect(server.calls.where((c)=>c=='begin_listening_full_exam'),hasLength(1));
      expect(find.text('Đúng 1/40 câu'),findsOneWidget);
      await frame('summary');
      // The review is a separate, read-only view of the validated receipt.
      final callsBeforeReview = server.calls.length;
      final wrong = find.text('Ôn 1 câu sai');
      await tester.ensureVisible(wrong);
      await tester.tap(wrong);
      await tester.pumpAndSettle();
      expect(find.text('Part 1 · Câu 2'), findsOneWidget);
      expect(find.text('A. Option one'), findsOneWidget);
      expect(find.text('B. Option two'), findsOneWidget);
      expectReadable(tester, find.text('B. Option two'), AppColors.mint);
      expectReadable(tester, find.text('A. Option one'),
          (dark ? AppColors.dark : AppColors.light).errorContainer);
      expect(find.text('1/1'), findsOneWidget);
      expect(find.byTooltip('Nghe âm thanh gốc'), findsOneWidget);
      await frame('review');
      await tester.tap(find.text('Về tổng kết'));
      await tester.pumpAndSettle();
      expect(find.text('Đúng 1/40 câu'), findsOneWidget);
      final all = find.text('Xem lại tất cả');
      await tester.ensureVisible(all);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.text('Part 1 · Câu 1'), findsOneWidget);
      expect(find.text('1/40'), findsOneWidget);
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();
      expect(find.text('Part 1 · Câu 2'), findsOneWidget);
      expect(find.text('2/40'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Đúng 1/40 câu'), findsOneWidget);
      expect(server.calls.length, callsBeforeReview);
      // Review must not introduce a new submit, receipt or review request.
      expect(server.submissions, hasLength(2));
      final wrongAgain = find.text('Ôn 1 câu sai');
      await tester.ensureVisible(wrongAgain);
      await tester.tap(wrongAgain);
      await tester.pumpAndSettle();
      UserScope.instance.selectForTesting('other-synthetic-user');
      await tester.pumpAndSettle();
      expect(find.text('Đúng 1/40 câu'),findsNothing);
      expect(find.text('Part 1 · Câu 2'), findsNothing);
      expect(find.byTooltip('Nghe âm thanh gốc'), findsNothing);
      expect(find.textContaining('Cần phiên đăng nhập hiện tại'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Listening wrong review rapid next keeps last question $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, dark: dark);
        final entry = find.text('Làm bài chấm điểm (40 câu)');
        await waitFor(tester, () => entry.evaluate().isNotEmpty);
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final first = find.byKey(const ValueKey('listening-full-answer-1'));
        await waitFor(tester, () => first.evaluate().isNotEmpty);
        final scroll = find.byType(Scrollable).first;
        await tester.ensureVisible(first);
        await tester.enterText(first, 'fixture');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final second = find.byKey(const ValueKey('listening-full-2-A'));
        await tester.scrollUntilVisible(second, 150, scrollable: scroll);
        await tester.tap(second.hitTestable());
        await tester.pumpAndSettle();
        final third = find.byKey(const ValueKey('listening-full-answer-3'));
        await tester.scrollUntilVisible(third, 150, scrollable: scroll);
        await tester.enterText(third, 'wrong');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nộp đề'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Còn 37 câu bỏ trống.'), findsOneWidget);
        await tester.tap(find.descendant(of: find.byType(AlertDialog),
            matching: find.text('Nộp đề')));
        await tester.pump();
        await waitFor(tester, () => find.text('Đúng 1/40 câu').evaluate().isNotEmpty);
        await tester.pump(const Duration(milliseconds: 350));
        final wrong = find.text('Ôn 2 câu sai');
        for (var i = 0; i < 30 && wrong.evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(const Duration(milliseconds: 50));
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(wrong, findsOneWidget);
        await tester.pumpAndSettle();
        final before = List<String>.of(server.calls);
        expect(server.submissions.single,
            {questionId(1): 'fixture', questionId(2): 'A', questionId(3): 'wrong'});
        await tester.ensureVisible(wrong);
        await tester.pumpAndSettle();
        expect(wrong.hitTestable(), findsOneWidget);
        await tester.tap(wrong.hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Part 1 · Câu 2'), findsOneWidget);
        expect(find.text('1/2'), findsOneWidget);
        final next = find.text('Câu tiếp theo');
        expect(next.hitTestable(), findsOneWidget);
        await tester.tap(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.text('Part 1 · Câu 3'), findsOneWidget);
        expect(find.text('2/2'), findsOneWidget);
        final finish = find.text('Về tổng kết');
        await tester.tap(finish);
        await tester.tap(finish);
        await tester.pumpAndSettle();
        expect(find.text('Tổng kết Listening'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Đúng 1/40 câu'), -150,
            scrollable: find.byType(Scrollable).first);
        expect(find.text('Đúng 1/40 câu'), findsOneWidget);
        expect(server.calls, before);
        expect(server.submissions, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('scored Listening at 320dp large text can open and close settings',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await open(tester);
    final entry = find.text('Làm bài chấm điểm (40 câu)');
    await waitFor(tester, () => entry.evaluate().isNotEmpty);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(tester, () => find.text('Part 1').evaluate().isNotEmpty);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final settings = find.byTooltip('Cài đặt âm thanh');
    await tester.scrollUntilVisible(settings, 100,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('Tốc độ'), findsOneWidget);
    expect(find.text('Giọng đọc máy'), findsNothing);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(server.submissions, isEmpty);
  });
  Future<void> openWithMedia(WidgetTester tester, _AudioFixture audio) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: ListeningFullExamScreen(
        title: 'Synthetic Listening fixture',
        repository: ListeningFullExamRepository(server.client),
        audioFactory: audio.create,
      ),
    ));
    await waitFor(tester, () => find.text('Part 1').evaluate().isNotEmpty);
  }

  testWidgets('validated wrong review replays exact original part, retry keeps receipt',
      (tester) async {
    final audio = _AudioFixture()..failResumeOnce = true;
    await openWithMedia(tester, audio);
    final field = find.byKey(const ValueKey('listening-full-answer-1'));
    await tester.ensureVisible(field);
    await tester.enterText(field, 'fixture');
    await tester.pump();
    tester.testTextInput.hide();
    final choice = find.byKey(const ValueKey('listening-full-2-A'));
    await tester.scrollUntilVisible(choice, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(choice);
    await tester.pump();
    await tester.tap(find.text('Nộp đề'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Nộp đề')));
    await tester.pump();
    await waitFor(tester, () => find.text('Ôn đáp án').evaluate().isNotEmpty);
    final callsBefore = List.of(server.calls);
    expect(server.submissions, hasLength(1));
    expect(find.text('Đúng 1/40 câu'), findsOneWidget);
    final wrong = find.text('Ôn 1 câu sai');
    await tester.ensureVisible(wrong);
    await tester.tap(wrong);
    await tester.pumpAndSettle();
    expect(find.text('Part 1 · Câu 2'), findsOneWidget);
    final settings = find.byTooltip('Cài đặt âm thanh');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5x'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    final play = find.byTooltip('Nghe âm thanh gốc');
    final playButton = find.byWidgetPredicate((widget) => widget is IconButton &&
        widget.tooltip == 'Nghe âm thanh gốc');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump();
    await waitFor(tester, () => find.textContaining('Không phát được âm thanh gốc').evaluate().isNotEmpty);
    await waitFor(tester, () => tester.widget<IconButton>(playButton).onPressed != null);
    expect(audio.urls, ['https://fixture.invalid/part1.mp3']);
    expect(audio.resumed, isEmpty);
    expect(find.textContaining('Không phát được âm thanh gốc'), findsOneWidget);
    expect(find.byTooltip('Dừng âm thanh'), findsNothing);

    await tester.tap(play);
    await tester.pump();
    await waitFor(tester, () => find.byTooltip('Dừng âm thanh').evaluate().isNotEmpty);
    expect(audio.urls, List.filled(2, 'https://fixture.invalid/part1.mp3'));
    expect(audio.resumed, ['https://fixture.invalid/part1.mp3']);
    expect(audio.rates, [1.5]);
    await tester.tap(find.byTooltip('Dừng âm thanh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Về tổng kết'));
    await tester.pumpAndSettle();
    expect(find.text('Đúng 1/40 câu'), findsOneWidget);
    expect(server.calls, callsBefore);
    expect(server.submissions, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending original audio cannot resume after part or owner changes',
      (tester) async {
    final audio = _AudioFixture();
    await openWithMedia(tester, audio);
    // Hold preparation while switching Part 1 -> Part 2 -> Part 1.
    // The fake player does not self-guard, so any stale resume fails the test.
    audio.preparation = Completer<void>();
    await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
    await tester.pump();
    expect(audio.urls, ['https://fixture.invalid/part1.mp3']);
    final part2 = find.widgetWithText(ChoiceChip, 'Part 2');
    final part1 = find.widgetWithText(ChoiceChip, 'Part 1');
    await tester.tap(part2);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(part2).selected, true);
    await tester.tap(part1);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(part1).selected, true);
    audio.preparation!.complete();
    await tester.pumpAndSettle();
    expect(audio.resumed, isEmpty);
    expect(find.byTooltip('Dừng âm thanh'), findsNothing);
    expect(find.textContaining('Không phát được âm thanh gốc'), findsNothing);

    // A second pending preparation from a different Part is invalidated by
    // the account generation. Its content and playback action must disappear.
    await tester.tap(part2);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(part2).selected, true);
    audio.preparation = Completer<void>();
    await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
    await tester.pump();
    expect(audio.urls.last, 'https://fixture.invalid/part2.mp3');
    UserScope.instance.selectForTesting('another-owner');
    await tester.pump();
    audio.preparation!.complete();
    await tester.pumpAndSettle();
    expect(audio.resumed, isEmpty);
    expect(find.byTooltip('Nghe âm thanh gốc'), findsNothing);
    expect(find.textContaining('Cần phiên đăng nhập hiện tại'), findsOneWidget);
    expect(server.submissions, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('own evidence zero is not missing and account switch denies access', () async {
    final repository = ListeningFullExamRepository(server.client);
    final evidence = await repository.evidence();
    expect(evidence.correct,0);
    expect(evidence.total,40);
    expect(evidence.count,1);
    UserScope.instance.selectForTesting('other-synthetic-user');
    await expectLater(repository.evidence(),throwsA(isA<UserScopeException>()));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final repeatLaunch in [false, true]) {
        testWidgets(
            'Scored Listening settings callback is single-flight $width dark=$dark launch=$repeatLaunch',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = 1.5;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await open(tester, dark: dark);

          Future<void> tap(Finder target) async {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          final entry = find.text('Làm bài chấm điểm (40 câu)');
          await waitFor(tester, () => entry.evaluate().isNotEmpty);
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          await waitFor(tester, () => find.text('Part 1').evaluate().isNotEmpty);
          expect(find.byType(ListeningFullExamScreen), findsOneWidget);
          final field = find.byKey(const ValueKey('listening-full-answer-1'));
          if (field.evaluate().isEmpty) {
            await tester.scrollUntilVisible(field, 150,
                scrollable: find.byType(Scrollable).first);
          }
          await tester.ensureVisible(field);
          await tester.enterText(field, 'Scored draft');
          tester.testTextInput.hide();
          await tester.pumpAndSettle();

          final settings = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Cài đặt âm thanh');
          if (settings.evaluate().isEmpty) {
            await tester.scrollUntilVisible(settings, -150,
                scrollable: find.byType(Scrollable).first);
          }
          await tester.ensureVisible(settings);
          await tester.pumpAndSettle();
          if (repeatLaunch) {
            final launch = tester.widget<IconButton>(settings).onPressed!;
            launch();
            launch();
            await tester.pumpAndSettle();
          } else {
            await tap(settings);
          }
          expect(find.text('Cài đặt âm thanh'), findsOneWidget);
          expect(find.text('Giọng đọc máy'), findsNothing);
          final speed = find.widgetWithText(ChoiceChip, '1.25x');
          await tap(speed);
          expect(tester.widget<ChoiceChip>(speed).selected, isTrue);
          final close = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Đóng');
          if (repeatLaunch) {
            await tap(close);
          } else {
            final dismiss = tester.widget<IconButton>(close).onPressed!;
            dismiss();
            dismiss();
            await tester.pumpAndSettle();
          }
          expect(find.text('Cài đặt âm thanh'), findsNothing);
          expect(find.byType(ListeningFullExamScreen), findsOneWidget,
              reason: 'settings callbacks must never close the exam');
          if (field.evaluate().isEmpty) {
            await tester.scrollUntilVisible(field, 150,
                scrollable: find.byType(Scrollable).first);
          }
          expect(tester.state<FormFieldState<String>>(field).value,
              'Scored draft');
          expect(server.submissions, isEmpty);
          final calls = List.of(server.calls);
          if (settings.evaluate().isEmpty) {
            await tester.scrollUntilVisible(settings, -150,
                scrollable: find.byType(Scrollable).first);
          }
          await tap(settings);
          expect(tester.widget<ChoiceChip>(speed).selected, isTrue);
          await tap(close);
          expect(find.byType(ListeningFullExamScreen), findsOneWidget);
          expect(server.calls, calls);
          expect(server.submissions, isEmpty);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
