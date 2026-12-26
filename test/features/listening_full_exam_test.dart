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
      'refresh_token': 'fixture-refresh',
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

// Use the plugin's existing method/event channel boundary, not a real URL.
class _AudioBoundary {
  _AudioBoundary() {
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'), _handle);
  }

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final urls = <String>[];
  final resumed = <String>[];
  final stopped = <String>[];
  final rates = <double>[];
  final players = <String>[];
  Completer<void>? preparation;
  bool failResumeOnce = false;

  Future<Object?> _handle(MethodCall call) async {
    final args = call.arguments as Map;
    final id = args['playerId'] as String;
    switch (call.method) {
      case 'create':
        players.add(id);
        messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
      case 'setSourceUrl':
        urls.add(args['url'] as String);
        final pending = preparation;
        if (pending != null) await pending.future;
        await messenger.handlePlatformMessage(
          'xyz.luan/audioplayers/events/$id',
          const StandardMethodCodec().encodeSuccessEnvelope(
              {'event': 'audio.onPrepared', 'value': true}),
          (_) {},
        );
      case 'resume':
        if (failResumeOnce) {
          failResumeOnce = false;
          throw PlatformException(code: 'fixture-playback-failed');
        }
        resumed.add(id);
      case 'stop':
        stopped.add(id);
      case 'setPlaybackRate':
        rates.add((args['playbackRate'] as num).toDouble());
      case 'getCurrentPosition':
        return 1000;
      case 'getDuration':
        return 40000;
    }
    return null;
  }

  void clear() {
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'), null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'), null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'), null);
    for (final id in players) {
      messenger.setMockMethodCallHandler(
          MethodChannel('xyz.luan/audioplayers/events/$id'), null);
    }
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

  Future<void> open(WidgetTester tester, {GlobalKey? shot}) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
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
      expect(find.text('Luyện tập'), findsOneWidget);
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
  for (final width in [320.0,390.0]) {
    testWidgets('actual Cambridge route submits once, retries frozen answers and reviews at $width',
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
          File('$capture/${width.toInt()}-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      await open(tester, shot: shot);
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
      await frame('practice');
      // Open settings without touching the media plugin or the fixture URL.
      final callCountBeforeSettings = server.calls.length;
      await tester.tap(find.byTooltip('Cài đặt âm thanh'));
      await tester.pumpAndSettle();
      expect(find.text('Tốc độ'), findsOneWidget);
      expect(find.text('Giọng đọc máy'), findsNothing);
      await tester.tap(find.text('1.25x'));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, '1.25x')).selected, true);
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
      expect(find.text('1/1'), findsOneWidget);
      expect(find.byTooltip('Nghe âm thanh gốc'), findsOneWidget);
      await frame('review');
      final audio = _AudioBoundary()..failResumeOnce = true;
      addTearDown(audio.clear);
      // Failure must not turn into synthesized speech or a successful UI state.
      await tester.ensureVisible(find.byTooltip('Nghe âm thanh gốc'));
      await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
      await tester.pump();
      await waitFor(tester,
          () => find.textContaining('Không phát được âm thanh gốc').evaluate().isNotEmpty);
      expect(audio.urls, ['https://fixture.invalid/part1.mp3']);
      expect(audio.resumed, isEmpty);
      expect(find.byTooltip('Dừng âm thanh'), findsNothing);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
      await tester.pump();
      await waitFor(tester, () => find.byTooltip('Dừng âm thanh').evaluate().isNotEmpty);
      expect(audio.urls, List.filled(2, 'https://fixture.invalid/part1.mp3'));
      expect(audio.resumed, hasLength(1));
      expect(audio.rates, [1.25]);
      // Stop before judging the summary or navigating.
      await tester.tap(find.byTooltip('Dừng âm thanh'));
      await tester.pumpAndSettle();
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
  testWidgets('pending original audio cannot resume after part or owner changes',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final audio = _AudioBoundary();
    addTearDown(audio.clear);
    await open(tester);
    final entry = find.text('Làm bài chấm điểm (40 câu)');
    await waitFor(tester, () => entry.evaluate().isNotEmpty);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(tester, () => find.text('Part 1').evaluate().isNotEmpty);

    // Hold the native preparation boundary. Switch away and back before
    // completion: even ABA must not start the prior requested recording.
    audio.preparation = Completer<void>();
    await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
    await tester.pump();
    await waitFor(tester, () => audio.urls.isNotEmpty);
    await tester.tap(find.text('Part 2'));
    await tester.pump();
    await tester.tap(find.text('Part 1'));
    await tester.pump();
    audio.preparation!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(audio.urls, ['https://fixture.invalid/part1.mp3']);
    expect(audio.resumed, isEmpty);
    expect(find.byTooltip('Dừng âm thanh'), findsNothing);
    expect(find.textContaining('Không phát được âm thanh gốc'), findsNothing);

    // Retry a different part; invalidating the owner while preparation is
    // pending must also prevent resume and remove private question content.
    await tester.tap(find.text('Part 2'));
    await tester.pumpAndSettle();
    audio.preparation = Completer<void>();
    await tester.tap(find.byTooltip('Nghe âm thanh gốc'));
    await tester.pump();
    await waitFor(tester, () => audio.urls.length == 2);
    UserScope.instance.selectForTesting('another-owner');
    await tester.pump();
    audio.preparation!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(audio.urls.last, 'https://fixture.invalid/part2.mp3');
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
}
