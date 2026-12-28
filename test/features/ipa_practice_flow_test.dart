// Synthetic catalog/account fixtures only. No production Auth/provider requests.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/tts_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:studydeck_ai/shared/widgets/app_states.dart';

import '../support/ipa_practice_fixtures.dart';


const _secondPair = IpaMinimalPairCategory(
    id: 'second-pair',
    soundPairTitle: '/ɪ/ – /iː/',
    wordPairLabel: 'ship / sheep',
    description: 'Test-only second pair',
    questions: [
      IpaQuestion(
          id: 'second-q',
          wordA: 'ship',
          ipaA: '/ʃɪp/',
          wordB: 'sheep',
          ipaB: '/ʃiːp/',
          targetWord: 'sheep'),
    ]);

class _HistoryFixtureRemote extends FakeIpaRemote {
  bool categoryOnly = false;
  Completer<void>? initialLoadGate;
  bool initialLoadRequested = false;
  final requested = <(String, int)>[];
  final holdNext = <(String, int), Completer<void>>{};
  final failNext = <(String, int)>{};

  @override
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0}) async {
    if (categoryId == null && attemptId == null && initialLoadGate != null) {
      initialLoadRequested = true;
      await initialLoadGate!.future;
    }
    if (categoryOnly && categoryId == null && attemptId == null) return [];
    if (categoryId != null) {
      final key = (categoryId, offset);
      requested.add(key);
      final gate = holdNext.remove(key);
      final fail = failNext.remove(key);
      if (gate != null) await gate.future;
      if (fail) throw StateError('Synthetic history read failed');
    }
    return super.fetch(
        attemptId: attemptId, categoryId: categoryId, offset: offset);
  }
}

void main() {
  var audioAvailable = true;
  var voiceAvailable = true;
  Object? declared = 2;
  var visible = 2;
  var includeIncomplete = false;
  var includeSecondPair = false;
  var empty = false;
  var missingKey = false;
  Completer<void>? speechGate;
  Completer<void>? stopGate;
  final spoken = <String>[];
  late UserScope scope;
  late IpaProgressService progress;
  late _HistoryFixtureRemote remote;
  late SupabaseClient catalogClient;
  final boundary = GlobalKey();

  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    audioAvailable = voiceAvailable = true;
    declared = visible = 2;
    includeIncomplete = false;
    includeSecondPair = false;
    empty = missingKey = false;
    speechGate = null;
    stopGate = null;
    spoken.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'isLanguageAvailable') return voiceAvailable;
      if (call.method == 'stop' && stopGate != null) await stopGate!.future;
      if (call.method == 'speak') {
        final args = call.arguments;
        spoken.add(args is Map ? args['text'] as String : args as String);
        if (speechGate != null) await speechGate!.future;
        return audioAvailable ? 1 : 0;
      }
      return 1;
    });
    scope = UserScope.forTesting()..selectForTesting('ipa-fixture-owner');
    remote = _HistoryFixtureRemote();
    progress = IpaProgressService(scope: scope, remote: remote);
    catalogClient = SupabaseClient(
        'https://ipa-fixture.invalid', 'public-fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
      Object body = [];
      if (request.url.path.endsWith('/ipa_categories')) {
        body = [
          {
            'id': pair.id,
            'sound_pair_title': pair.soundPairTitle,
            'word_pair_label': pair.wordPairLabel,
            'description': pair.description,
            if (declared != null) 'total_questions': declared,
            'sound_type': 'vowel'
          },
          if (includeSecondPair)
            {
              'id': _secondPair.id,
              'sound_pair_title': _secondPair.soundPairTitle,
              'word_pair_label': _secondPair.wordPairLabel,
              'description': _secondPair.description,
              'total_questions': _secondPair.questions.length,
              'sound_type': 'vowel',
            },
          if (includeIncomplete)
            {
              'id': 'incomplete',
              'sound_pair_title': 'Incomplete',
              'word_pair_label': 'Incomplete pair',
              'total_questions': 1,
            }
        ];
      } else if (request.url.path.endsWith('/ipa_questions')) {
        body = [
          if (!empty)
            for (final q in pair.questions.take(visible))
              {
                'id': q.id,
                'category_id': pair.id,
                'word_a': q.wordA,
                'ipa_a': q.ipaA,
                'word_b': q.wordB,
                'ipa_b': q.ipaB,
                if (!missingKey) 'target_word': q.targetWord,
              },
          if (includeSecondPair)
            for (final q in _secondPair.questions)
              {
                'id': q.id,
                'category_id': _secondPair.id,
                'word_a': q.wordA,
                'ipa_a': q.ipaA,
                'word_b': q.wordB,
                'ipa_b': q.ipaB,
                'target_word': q.targetWord,
              },
        ];
      }
      return http.Response(jsonEncode(body), 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    ListeningService.overrideForTesting =
        ListeningService(client: catalogClient);
  });

  tearDown(() async {
    progress.dispose();
    scope.dispose();
    ListeningService.overrideForTesting = null;
    await catalogClient.dispose();
  });

  Future<void> pump(WidgetTester tester,
      {double width = 390,
      double height = 844,
      bool dark = false,
      bool fromHub = false,
      String? initialAttemptId,
      double scale = 1}) async {
    await tester.runAsync(() async {
      await ListeningService.effective.fetchIpaCategories();
      await TtsService().init();
    });
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router =
        GoRouter(initialLocation: fromHub ? '/' : '/listening/ipa', routes: [
      GoRoute(path: '/', builder: (context, state) => const LearningOverview()),
      GoRoute(
          path: '/listening/ipa',
          builder: (context, state) => RepaintBoundary(
              key: boundary,
              child: ListeningIpaScreen(
                  progress: progress,
                  initialSoundPairId: initialAttemptId == null ? null : pair.id,
                  initialAttemptId: initialAttemptId))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (_, child) => MediaQuery(
          data: MediaQueryData(
              size: Size(width, height),
              padding: const EdgeInsets.only(top: 24, bottom: 20),
              textScaler: TextScaler.linear(scale)),
          child: child!),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_IPA')) return;
    await tester.runAsync(() async {
      final picture = await (boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      await Directory('scratch').create(recursive: true);
      await File('scratch/ipa-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      picture.dispose();
    });
  }

  Finder choice(String text) => find.descendant(
      of: find.byWidgetPredicate((w) => w is Visibility && w.visible),
      matching: find.text(text));

  for (final width in [320.0, 390.0]) {
    testWidgets('partial catalog blocks practice until refetched at $width',
        (tester) async {
      visible = 1;
      await pump(tester, fromHub: true, width: width, scale: 2);
      await tap(tester, find.text('Phân biệt âm IPA'));
      await tap(tester, find.text(pair.wordPairLabel));
      expect(progress.attempts, isEmpty);
      expect(remote.rows, isEmpty);
      expect(progress.localPracticeEvidence.correct, isNull);
      expect(find.text('Cặp âm này chưa đủ dữ liệu để luyện.'), findsOneWidget);
      visible = 2;
      await tap(tester, find.text('Tải lại cặp âm'));
      expect(progress.attempts, isEmpty);
      await tap(tester, find.text('Bắt đầu luyện'));
      expect(progress.attempts.single.questionIds, ['q1', 'q2']);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'catalog to feedback, result and separate wrong-only retry at $width',
        (tester) async {
      await pump(tester,
          fromHub: true, width: width, height: width == 320 ? 720 : 844);
      final prefix = width.toInt();
      await tap(tester, find.text('Phân biệt âm IPA'));
      expect(find.text('Nghe rõ từng cặp âm'), findsOneWidget);
      expect(find.textContaining('Chọn cặp âm, nhấn loa'), findsNothing);
      expect(find.textContaining('không phải điểm IELTS'), findsNothing);
      await tap(tester, find.text('Nguyên âm'));
      expect(
          ['Tất cả', 'Nguyên âm', 'Phụ âm']
              .map((name) => tester.getCenter(find.text(name)).dy)
              .toSet(),
          hasLength(1));
      await capture(tester, '$prefix-01-catalog');
      await tap(tester, find.text(pair.wordPairLabel));
      final q = pair.questions.first;
      expect(progress.attempts.single.cursor, 0);
      expect(progress.localPracticeEvidence.correct, isNull);
      expect(progress.localExactPracticeHistory, isEmpty);
      expect(find.byTooltip('Nghe từ cần chọn'), findsOneWidget);
      expect(find.byTooltip('Nghe từ bad'), findsNothing);
      final speaker = find.byIcon(Icons.volume_up_rounded);
      List<Rect> geometry() {
        expect(speaker, findsOneWidget);
        expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
        return [
          tester.getRect(
              find.ancestor(of: speaker, matching: find.byType(FilledButton))),
          for (final word in ['bad', 'bed'])
            tester.getRect(
                find.ancestor(of: choice(word), matching: find.byType(Card))),
        ];
      }

      final initial = geometry();
      expect(initial[0].size, const Size.square(56));
      expect(initial[1].size, initial[2].size);
      await capture(tester, '$prefix-02-question');
      await tap(tester, choice('bad'));
      expect(progress.attempts.single.answers, isEmpty);
      await tap(tester, find.byIcon(Icons.volume_up_rounded));
      expect(spoken.last, q.targetWord);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(choice(q.ipaA), findsOneWidget);
      expect(find.text('Chính xác!'), findsNothing);
      expect(find.text('Từ vừa nghe: ${q.targetWord}'), findsNothing);
      await tap(tester, choice('bed'));
      expect(progress.attempts.single.answers, {'q1': 'bed'});
      expect(progress.localExactPracticeHistory, isEmpty);
      expect(find.textContaining('Chưa đúng.'), findsNothing);
      expect(find.text('Từ vừa nghe: ${q.targetWord}'), findsOneWidget);
      final correctCard = tester.widget<Card>(find.ancestor(
          of: choice(q.targetWord), matching: find.byType(Card)));
      final wrongCard = tester.widget<Card>(find.ancestor(
          of: choice('bed'), matching: find.byType(Card)));
      expect(correctCard.color, LearningArea.vocabulary.backgroundFor(
          tester.element(choice(q.targetWord))));
      expect(wrongCard.color, AppTheme.lightTheme.colorScheme.errorContainer);
      expect(tester.widget<Icon>(find.byIcon(Icons.check_circle)).color,
          AppTheme.success);
      final wrong = tester.widget<Icon>(find.byIcon(Icons.cancel));
      expect(wrong.semanticLabel, 'Bạn đã chọn sai');
      expect(wrong.color, AppTheme.lightTheme.colorScheme.error);
      expect(geometry(), initial);
      await capture(tester, '$prefix-03-wrong');
      await tap(tester, find.byTooltip('Nghe lại đề'));
      expect(spoken.last, q.targetWord);
      await tap(tester, choice('bad'));
      expect(progress.attempts.single.answers, {'q1': 'bed'});
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, find.byIcon(Icons.volume_up_rounded));
      await tap(tester, choice('bed'));
      expect(find.text('Từ vừa nghe: ${pair.questions[1].targetWord}'), findsOneWidget);
      expect(find.text('Chính xác!'), findsNothing);
      expect(geometry(), initial);
      await capture(tester, '$prefix-04-correct');
      await tap(tester, find.text('Xem kết quả'));
      expect(find.text('1/2'), findsOneWidget);
      expect(progress.attempts.single.completed, isTrue);
      expect(progress.localPracticeEvidence.correct, 1);
      expect(progress.localPracticeEvidence.total, 2);
      expect(progress.localPracticeEvidence.count, 1);
      final exact = progress.localExactPracticeHistory.single;
      expect(exact.correct, 1);
      expect(exact.total, 2);
      expect(exact.matchesPair(pair,
          locale: TtsService().voice.locale,
          rate: TtsService().speechRate, browserTts: false), isTrue);
      await capture(tester, '$prefix-05-summary');
      expect(speaker, findsNWidgets(2));
      audioAvailable = false;
      await tap(tester, speaker.first);
      final error = find.textContaining('Chưa phát được âm thanh');
      expect(tester.getTopLeft(error).dy,
          greaterThan(tester.getBottomLeft(speaker.last).dy));
      audioAvailable = true;
      await tap(tester, find.text('Thử lại'));
      expect(spoken.last, q.wordA);
      expect(error, findsNothing);
      await tap(tester, find.text('Luyện lại 1 câu sai'));
      await capture(tester, '$prefix-06-retry');
      expect(progress.attempts.length, 2);
      final retry = progress.attempts.first;
      expect(retry.questionIds, ['q1']);
      expect(retry.parentId, isNotNull);
      expect(progress.attempts.last.correct(pair), 1);
      await tap(tester, find.byIcon(Icons.volume_up_rounded));
      await tap(tester, choice('bad'));
      await tap(tester, find.text('Xem kết quả'));
      expect(find.text('1/1'), findsOneWidget);
      expect(progress.attempt(retry.id)!.completed, isTrue);
      expect(progress.localPracticeEvidence.correct, 1);
      expect(progress.localPracticeEvidence.total, 2);
      expect(progress.localPracticeEvidence.count, 1);
      expect(progress.localExactPracticeHistory.single.attemptId,
          exact.attemptId);
      expect(tester.takeException(), isNull);
    });
  }

  void seedPairHistory(IpaMinimalPairCategory category, int count) {
    for (var i = 0; i < count; i++) {
      var attempt = IpaPracticeAttempt.start(category);
      for (final question in category.questions) {
        attempt = attempt.answer(question, question.targetWord).next();
      }
      remote.rows[attempt.id] =
          IpaRemoteRecord(attempt, 1, newIpaPracticeId());
    }
  }

  Future<void> tapPending(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump(const Duration(milliseconds: 100));
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target.hitTestable());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Catalog never claims full pair completion from a truncated old receipt',
      (tester) async {
    final old = IpaPracticeAttempt.start(pair, questionIds: ['q1'])
        .answer(pair.questions.first, 'bad').next();
    remote.rows[old.id] = IpaRemoteRecord(old, 1, newIpaPracticeId());
    await pump(tester, width: 320, dark: true, scale: 1.5);
    expect(find.textContaining('Có lượt trước'), findsOneWidget);
    expect(find.textContaining('Đã hoàn thành'), findsNothing);
    expect(find.byKey(ValueKey('ipa-pair-progress-${pair.id}')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Catalog shows verified answer coverage for an active attempt',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair)
        .answer(pair.questions.first, 'bad').next();
    remote.rows[saved.id] = IpaRemoteRecord(saved, 2, newIpaPracticeId());
    await pump(tester, width: 390, dark: true, scale: 1.5);
    final bar = find.byKey(ValueKey('ipa-pair-progress-${pair.id}'));
    expect(tester.widget<LinearProgressIndicator>(bar).value, .5);
    expect(find.textContaining('Đang học'), findsOneWidget);
    await tap(tester, find.text(pair.wordPairLabel));
    expect(find.text('Đang xem 2/2'), findsOneWidget);
    expect(progress.attempts.single.id, saved.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Late hearing after account switch never enables the next learner',
      (tester) async {
    await pump(tester, width: 320, dark: true);
    await tap(tester, find.text(pair.wordPairLabel));
    final saved = progress.attempts.single;
    final gate = Completer<void>();
    speechGate = gate;
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await tapPending(tester, find.byTooltip('Nghe từ cần chọn'));
    expect(spoken, [pair.questions.first.targetWord]);
    scope.selectForTesting('other-fixture-owner');
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chọn nhóm âm'), findsOneWidget);
    expect(find.text('Bạn nghe được từ nào?'), findsNothing);
    expect(progress.attempts, isEmpty);
    expect(remote.rows[saved.id]!.attempt.answers, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('IPA initial load exits on account switch at $width',
        (tester) async {
      seedPairHistory(pair, 1);
      final gate = Completer<void>();
      remote.initialLoadGate = gate;
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      await pump(tester, fromHub: true, width: width, scale: 1.3);
      await tapPending(tester, find.text('Phân biệt âm IPA'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(remote.initialLoadRequested, isTrue);
      final prefs = await SharedPreferences.getInstance();
      const oldKey = 'user:ipa-fixture-owner:private:v1';
      final before = prefs.getString(oldKey);
      scope.selectForTesting('other-fixture-owner');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(LoadingState), findsNothing);
      expect(find.text('Phiên học đã thay đổi'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LoadingState), findsNothing);
      expect(find.text('Phiên học đã thay đổi'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text(pair.wordPairLabel), findsNothing);
      expect(progress.attempts, isEmpty);
      expect(prefs.getString(oldKey), before);
      expect(prefs.getString('user:other-fixture-owner:private:v1'), isNull);
      expect(remote.rows, hasLength(1));
      await capture(tester, '${width.toInt()}-session-changed');
      await tap(tester, find.byTooltip('Quay lại'));
      expect(find.text('Phân biệt âm IPA'), findsOneWidget);
      expect(find.text('Phiên học đã thay đổi'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final inFlight in [false, true]) {
    testWidgets(
        'same-attempt remote cursor advance requires its own listen (inFlight=$inFlight)',
        (tester) async {
      final saved = IpaPracticeAttempt.start(pair);
      remote.rows[saved.id] = IpaRemoteRecord(saved, 1, newIpaPracticeId());
      await pump(tester, width: inFlight ? 390 : 320);
      final history = Completer<void>();
      addTearDown(() {
        if (!history.isCompleted) history.complete();
      });
      remote.holdNext[(pair.id, 0)] = history;
      await tapPending(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
      expect(remote.requested, [(pair.id, 0)]);
      await tapPending(tester, find.text('Tiếp tục bài dở'));
      await tester.pumpAndSettle();
      expect(progress.attempt(saved.id)!.currentId, 'q1');

      if (inFlight) {
        final speech = Completer<void>();
        speechGate = speech;
        addTearDown(() {
          if (!speech.isCompleted) speech.complete();
        });
        await tapPending(tester, find.byTooltip('Nghe từ cần chọn'));
        expect(find.byIcon(Icons.graphic_eq), findsOneWidget);
      } else {
        await tap(tester, find.byTooltip('Nghe từ cần chọn'));
        expect(find.byTooltip('Nghe lại đề'), findsOneWidget);
      }
      expect(spoken, ['bad']);

      // A detail-history response can merge a higher revision into the
      // current attempt even after the detail view's generation is stale.
      final advanced = saved.answer(pair.questions.first, 'bad').next();
      remote.rows[saved.id] =
          IpaRemoteRecord(advanced, 2, newIpaPracticeId());
      history.complete();
      await tester.pumpAndSettle();
      expect(progress.attempt(saved.id)!.currentId, 'q2');
      if (inFlight) {
        speechGate!.complete();
        await tester.pumpAndSettle();
        speechGate = null;
      }
      expect(find.text('Đang xem 2/2'), findsOneWidget);
      expect(spoken, ['bad']);

      await tap(tester, choice('bed'));
      expect(progress.attempt(saved.id)!.answers, {'q1': 'bad'},
          reason: 'A completed or late q1 playback must never unlock q2.');
      expect(remote.rows[saved.id]!.revision, 2);
      expect(find.byTooltip('Nghe từ cần chọn'), findsOneWidget);
      await tap(tester, find.byTooltip('Nghe từ cần chọn'));
      expect(spoken, ['bad', 'bed']);
      await tap(tester, choice('bed'));
      expect(progress.attempt(saved.id)!.answers, {'q1': 'bad', 'q2': 'bed'});
      await tap(tester, find.text('Xem kết quả'));
      expect(progress.attempt(saved.id)!.completed, isTrue);
      expect(progress.localPracticeEvidence.correct, 2);
      expect(progress.localExactPracticeHistory, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('remote completion of active IPA attempt opens existing result',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair);
    remote.rows[saved.id] = IpaRemoteRecord(saved, 1, newIpaPracticeId());
    await pump(tester, width: 320);
    final history = Completer<void>();
    addTearDown(() {
      if (!history.isCompleted) history.complete();
    });
    remote.holdNext[(pair.id, 0)] = history;
    await tapPending(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    await tapPending(tester, find.text('Tiếp tục bài dở'));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Nghe từ cần chọn'));
    final finished = saved
        .answer(pair.questions.first, 'bad')
        .next()
        .answer(pair.questions.last, 'bad')
        .next();
    remote.rows[saved.id] =
        IpaRemoteRecord(finished, 2, newIpaPracticeId());
    history.complete();
    await tester.pumpAndSettle();
    expect(progress.attempt(saved.id)!.completed, isTrue);
    expect(find.text('Bạn đã hoàn thành!'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('Bạn nghe được từ nào?'), findsNothing);
    expect(find.text('Xem kết quả'), findsNothing);
    expect(progress.attempts, hasLength(1));
    expect(progress.localPracticeEvidence.correct, 1);
    expect(remote.rows[saved.id]!.revision, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mismatched remote target cannot reuse listen or submit result',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair);
    remote.rows[saved.id] = IpaRemoteRecord(saved, 1, newIpaPracticeId());
    await pump(tester, width: 320);
    final history = Completer<void>();
    addTearDown(() {
      if (!history.isCompleted) history.complete();
    });
    remote.holdNext[(pair.id, 0)] = history;
    await tapPending(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    await tapPending(tester, find.text('Tiếp tục bài dở'));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Nghe từ cần chọn'));
    expect(spoken, ['bad']);

    // Structurally legal history, but its target snapshot no longer matches
    // the visible pair. Never expose a Next/finish action for this state.
    final drifted = IpaPracticeAttempt(
      id: saved.id,
      categoryId: saved.categoryId,
      questionIds: saved.questionIds,
      answers: {'q1': 'bad', 'q2': 'bed'},
      targetWords: {...saved.targetWords, 'q2': 'bad'},
      cursor: 1,
      startedAt: saved.startedAt,
    );
    remote.rows[saved.id] = IpaRemoteRecord(drifted, 2, newIpaPracticeId());
    history.complete();
    await tester.pumpAndSettle();
    expect(find.text('Nội dung đã thay đổi. Hãy mở lại cặp âm.'), findsOneWidget);
    expect(find.text('Bạn nghe được từ nào?'), findsNothing);
    expect(find.text('Xem kết quả'), findsNothing);
    expect(progress.attempt(saved.id)!.completed, isFalse);
    expect(progress.localPracticeEvidence.correct, isNull);
    expect(remote.rows[saved.id]!.revision, 2);
    expect(progress.attempts, hasLength(1));
    await tap(tester, find.byTooltip('Quay lại'));
    expect(find.text('Bắt đầu luyện'), findsOneWidget);
    expect(find.text('Tiếp tục bài dở'), findsNothing);
    expect(remote.rows[saved.id]!.revision, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('IPA second-pair history loads while previous pair page is held',
      (tester) async {
    includeSecondPair = true;
    remote.categoryOnly = true;
    seedPairHistory(pair, 21);
    seedPairHistory(_secondPair, 1);
    await pump(tester);
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    remote.holdNext[(pair.id, 0)] = gate;
    await tapPending(tester, find.byTooltip('Nghe mẫu và xem lịch sử').first);
    expect(remote.requested, [(pair.id, 0)]);
    // Back while A is still in flight, then select B's own history.
    await tapPending(tester, find.byTooltip('Quay lại'));
    expect(find.text('Chọn nhóm âm'), findsOneWidget);
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử').last);
    expect(remote.requested, [(pair.id, 0), (_secondPair.id, 0)]);
    expect(find.text(_secondPair.wordPairLabel), findsOneWidget);
    expect(find.text('Luyện cả cặp âm'), findsOneWidget);
    expect(find.text('Xem lượt cũ hơn'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    // The old rows can merge into same-account cache, but not B's UI/cursor.
    expect(find.text(_secondPair.wordPairLabel), findsOneWidget);
    expect(find.text('Luyện cả cặp âm'), findsOneWidget);
    expect(find.text('Xem lượt cũ hơn'), findsNothing);
    expect(progress.attempts.where((a) => a.categoryId == pair.id), hasLength(20));
    expect(progress.attempts.where((a) => a.categoryId == _secondPair.id), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('IPA reopening same pair refreshes page zero and ignores old cursor',
      (tester) async {
    remote.categoryOnly = true;
    seedPairHistory(pair, 41);
    await pump(tester);
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    expect(remote.requested, [(pair.id, 0)]);
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(20));
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    remote.holdNext[(pair.id, 20)] = gate;
    await tapPending(tester, find.text('Xem lượt cũ hơn'));
    expect(remote.requested, [(pair.id, 0), (pair.id, 20)]);
    await tapPending(tester, find.byTooltip('Quay lại'));
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    expect(remote.requested, [(pair.id, 0), (pair.id, 20), (pair.id, 0)]);
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(20));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(20));
    final before = remote.requested.length;
    await tap(tester, find.text('Xem lượt cũ hơn'));
    expect(remote.requested.skip(before), [(pair.id, 20)]);
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(40));
    await tap(tester, find.text('Xem lượt cũ hơn'));
    expect(remote.requested.last, (pair.id, 40));
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(41));
    expect(find.text('Xem lượt cũ hơn'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('IPA older history read failure retries the exact page',
      (tester) async {
    remote.categoryOnly = true;
    seedPairHistory(pair, 21);
    await pump(tester);
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    remote.failNext.add((pair.id, 20));
    await tap(tester, find.text('Xem lượt cũ hơn'));
    expect(find.text('Chưa tải được lịch sử của cặp âm này.'), findsOneWidget);
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(20));
    expect(remote.requested, [(pair.id, 0), (pair.id, 20)]);
    await tap(tester, find.text('Thử tải lại lịch sử'));
    expect(remote.requested, [(pair.id, 0), (pair.id, 20), (pair.id, 20)]);
    expect(find.text('Luyện cả cặp âm'), findsNWidgets(21));
    expect(find.text('Chưa tải được lịch sử của cặp âm này.'), findsNothing);
    expect(find.text('Xem lượt cũ hơn'), findsNothing);
    expect(tester.takeException(), isNull);
  });


  testWidgets('IPA held history response cannot return after account switch',
      (tester) async {
    remote.categoryOnly = true;
    seedPairHistory(pair, 1);
    await pump(tester);
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    remote.holdNext[(pair.id, 0)] = gate;
    final prefs = await SharedPreferences.getInstance();
    const oldKey = 'user:ipa-fixture-owner:private:v1';
    final before = prefs.getString(oldKey);
    await tapPending(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    expect(remote.requested, [(pair.id, 0)]);
    scope.selectForTesting('other-fixture-owner');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Chọn nhóm âm'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chọn nhóm âm'), findsOneWidget);
    expect(find.text('Luyện cả cặp âm'), findsNothing);
    expect(find.text('Thử tải lại lịch sử'), findsNothing);
    expect(progress.attempts, isEmpty);
    expect(prefs.getString(oldKey), before);
    expect(prefs.getString('user:other-fixture-owner:private:v1'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('optional samples keep history accessible without starting',
      (tester) async {
    await pump(tester);
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    final q = pair.questions.first;
    expect(find.byIcon(Icons.volume_up_rounded), findsNWidgets(2));
    await tap(tester, find.text('${q.wordA}  ${q.ipaA}'));
    await tap(tester, find.text('${q.wordB}  ${q.ipaB}'));
    expect(spoken, [q.wordA, q.wordB]);
    expect(progress.attempts, isEmpty);
    await tap(tester, find.text('Bắt đầu luyện'));
    await tap(tester, find.byTooltip('Quay lại'));
    expect(find.text('Tiếp tục bài dở'), findsOneWidget);
  });

  for (final completed in [false, true]) {
    testWidgets(
      'Back while stopping audio cannot reopen an IPA attempt (completed=$completed)',
      (tester) async {
        var saved = IpaPracticeAttempt.start(pair);
        if (completed) {
          saved = saved
              .answer(pair.questions[0], 'bad')
              .next()
              .answer(pair.questions[1], 'bed')
              .next();
        }
        await progress.save(saved);
        await progress.sync();
        await pump(tester);
        await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
        stopGate = Completer<void>();
        final resume = find.text(
          completed ? 'Luyện cả cặp âm' : 'Tiếp tục bài dở',
        );
        await tester.ensureVisible(resume);
        await tester.pumpAndSettle();
        await tester.tap(resume);
        await tester.pump();
        // Stop from the earlier navigation is still pending. The learner is
        // allowed to return to the catalog; that navigation must stay final.
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pump();
        expect(find.text('Chọn nhóm âm'), findsOneWidget);
        stopGate!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Chọn nhóm âm'), findsOneWidget);
        expect(find.text('Bạn nghe được từ nào?'), findsNothing);
        expect(find.text('Bạn đã hoàn thành!'), findsNothing);
        expect(progress.attempts.single.id, saved.id);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('fresh device resumes feedback at 320px, 2x text in dark mode',
      (tester) async {
    final answer =
        IpaPracticeAttempt.start(pair).answer(pair.questions.first, 'bad');
    remote.rows[answer.id] = IpaRemoteRecord(answer, 2, newIpaPracticeId());
    await pump(tester, width: 320, height: 640, dark: true, scale: 2);
    await tap(tester, find.text('Tiếp tục luyện'));
    final heard = find.text('Từ vừa nghe: ${pair.questions.first.targetWord}');
    await tester.ensureVisible(heard);
    await tester.pumpAndSettle();
    expect(heard.hitTestable(), findsOneWidget);
    expect(find.text('Chính xác!'), findsNothing);
    final choiceCard = tester.widget<Card>(find.ancestor(
        of: choice('bad'), matching: find.byType(Card)));
    final foreground = tester.widget<Text>(choice('bad')).style!.color!;
    final background = choiceCard.color!;
    final luminance = [foreground.computeLuminance(), background.computeLuminance()]..sort();
    expect((luminance.last + .05) / (luminance.first + .05), greaterThanOrEqualTo(4.5));
    expect(progress.attempt(answer.id)!.selectedWord, 'bad');
    final button = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, 'Câu tiếp theo'));
    expect(button.onPressed, isNotNull);
    await capture(tester, 'dark-large');
    await tap(tester, find.text('Câu tiếp theo'));
    expect(progress.attempt(answer.id)!.cursor, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Roadmap resumes exact existing IPA attempt and cursor, without a new attempt',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair)
        .answer(pair.questions.first, 'bad')
        .next();
    await progress.save(saved);
    await progress.sync();
    await pump(tester, initialAttemptId: saved.id);
    expect(find.text('Đang xem 2/2'), findsOneWidget);
    expect(find.text('1/2 câu đã trả lời'), findsOneWidget);
    expect(progress.attempts, hasLength(1));
    expect(progress.attempt(saved.id)!.cursor, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('old replay ending after Next cannot unlock another question',
      (tester) async {
    await pump(tester);
    await tap(tester, find.text(pair.wordPairLabel));
    await tap(tester, find.byIcon(Icons.volume_up_rounded));
    await tap(tester, choice('bad'));
    speechGate = Completer<void>();
    await tap(tester, find.byTooltip('Nghe lại đề'));
    expect(find.byIcon(Icons.graphic_eq), findsOneWidget);
    expect(
        tester
            .widget<PopupMenuButton<Object>>(find.byWidgetPredicate(
                (widget) => widget is PopupMenuButton<Object> &&
                    widget.tooltip == 'Giọng đọc'))
            .enabled,
        isFalse);
    await tap(tester, find.text('Câu tiếp theo'));
    speechGate!.complete();
    await tester.pumpAndSettle();
    await tap(tester, choice('bed'));
    expect(progress.attempts.single.answers, {'q1': 'bad'});
    expect(find.byTooltip('Nghe từ cần chọn'), findsOneWidget);
  });

  testWidgets('changing accent invalidates a completed listen', (tester) async {
    await pump(tester);
    await TtsService().setVoice(TtsVoice.us);
    await tap(tester, find.text(pair.wordPairLabel));
    await tap(tester, find.byIcon(Icons.volume_up_rounded));
    await tap(tester, find.byTooltip('Giọng đọc'));
    await tap(tester, find.text(TtsVoice.uk.label));
    await tap(tester, choice('bad'));
    expect(progress.attempts.single.answers, isEmpty);
    await tap(tester, find.byTooltip('Nghe từ cần chọn'));
    await tap(tester, choice('bad'));
    expect(progress.attempts.single.answers, hasLength(1));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.byTooltip('Nghe từ cần chọn'));
    await tap(tester, choice('bed'));
    await tap(tester, find.text('Xem kết quả'));
    expect(progress.localPracticeHistory.single.correct, 2);
    // Voice change did not break practice or score, but cannot certify a
    // uniform exact representation of the original full round.
    expect(progress.localExactPracticeHistory, isEmpty);
    await TtsService().setVoice(TtsVoice.us);
  });

  testWidgets('failed replay locks choices until successful retry',
      (tester) async {
    await pump(tester);
    await tap(tester, find.text(pair.wordPairLabel));
    await tap(tester, find.byIcon(Icons.volume_up_rounded));
    expect(find.byTooltip('Nghe lại đề'), findsOneWidget);
    audioAvailable = false;
    await tap(tester, find.byTooltip('Nghe lại đề'));
    await tap(tester, choice('bad'));
    expect(progress.attempts.single.answers, isEmpty);
    audioAvailable = true;
    await tap(tester, find.text('Thử lại'));
    expect(find.text('Thử lại'), findsNothing);
    await tap(tester, choice('bad'));
    expect(progress.attempts.single.answers, hasLength(1));
  });

  testWidgets('audio failure cannot silently submit an unanswered guess',
      (tester) async {
    audioAvailable = false;
    await pump(tester);
    await tap(tester, find.text(pair.wordPairLabel));
    await tap(tester, find.byIcon(Icons.volume_up_rounded));
    expect(find.textContaining('Chưa phát được âm thanh'), findsOneWidget);
    await tap(tester, choice('bad'));
    expect(progress.attempts.single.answers, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid sibling does not block a complete pair', (tester) async {
    includeIncomplete = true;
    await pump(tester);
    expect(find.text('Incomplete pair'), findsOneWidget);
    await tap(tester, find.text(pair.wordPairLabel));
    expect(progress.attempts.single.questionIds, ['q1', 'q2']);
  });

  testWidgets('a previously truncated original cannot resume after repair',
      (tester) async {
    final old = IpaPracticeAttempt.start(pair, questionIds: ['q1']);
    remote.rows[old.id] = IpaRemoteRecord(old, 1, newIpaPracticeId());
    await pump(tester);
    expect(find.text('Tiếp tục luyện'), findsNothing);
    await tap(tester, find.byTooltip('Nghe mẫu và xem lịch sử'));
    expect(find.text('Tiếp tục bài dở'), findsNothing);
    await tap(tester, find.text('Bắt đầu luyện'));
    expect(progress.attempt(old.id)!.questionIds, ['q1']);
    expect(progress.attempts.first.questionIds, ['q1', 'q2']);
  });

  for (final count in <Object?>[null, '2', 2.0, false, 0, -1, 1, 3]) {
    testWidgets('invalid count $count (${count.runtimeType}) blocks practice',
        (tester) async {
      declared = count;
      await pump(tester);
      await tap(tester, find.text(pair.wordPairLabel));
      expect(progress.attempts, isEmpty);
      expect(find.text('Tải lại cặp âm'), findsOneWidget);
      expect(remote.rows, isEmpty);
    });
  }

  testWidgets('incomplete checkpoint keeps unsynced history without uploading',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair);
    remote.offline = true;
    await progress.save(saved);
    await progress.sync();
    remote.offline = false;
    declared = 3;
    await pump(tester, initialAttemptId: saved.id);
    expect(find.text('Bạn nghe được từ nào?'), findsNothing);
    expect(find.text('Bắt đầu lượt mới'), findsNothing);
    expect(find.text('Tải lại cặp âm'), findsOneWidget);
    expect(remote.rows, isEmpty);
    expect(progress.attempts.single.id, saved.id);
  });

  for (final noRows in [true, false]) {
    testWidgets('no scoring for ${noRows ? "empty pair" : "missing key"}',
        (tester) async {
      empty = noRows;
      missingKey = !noRows;
      await pump(tester);
      await tap(tester, find.text(pair.wordPairLabel));
      expect(
          tester
              .widget<PrimaryButton>(
                  find.widgetWithText(PrimaryButton, 'Bắt đầu luyện'))
              .onPressed,
          isNull);
      expect(find.text('Nghe mẫu'), noRows ? findsNothing : findsOneWidget);
      expect(progress.attempts, isEmpty);
    });
  }

  testWidgets('missing voice, retry and Back at 320 dp', (tester) async {
    voiceAvailable = false;
    await pump(tester, width: 320, height: 640, scale: 1.4);
    await tap(tester, find.text('Phụ âm'));
    expect(find.text('Chưa có cặp âm trong nhóm này'), findsOneWidget);
    await tap(tester, find.text('Nguyên âm'));
    await tap(tester, find.text(pair.wordPairLabel));
    await tap(tester, find.byIcon(Icons.volume_up_rounded));
    expect(find.textContaining('Thiết bị chưa có'), findsOneWidget);
    expect(spoken, isEmpty);
    voiceAvailable = true;
    await tap(tester, find.text('Thử lại'));
    expect(spoken.single, pair.questions.first.targetWord);
    await tap(tester, choice('bad'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Chọn nhóm âm'), findsOneWidget);
    await tap(tester, find.text(pair.wordPairLabel));
    expect(find.text('Từ vừa nghe: ${pair.questions.first.targetWord}'), findsOneWidget);
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.byTooltip('Quay lại'));
    await tap(tester, find.text(pair.wordPairLabel));
    expect(find.text('Đang xem 2/2'), findsOneWidget);
    expect(progress.attempts.single.cursor, 1);
    expect(progress.attempts.single.answers, {'q1': 'bad'});
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final action in ['launch', 'cancel', 'remote', 'fork']) {
        testWidgets(
            'IPA conflict dialog consumes each callback once $width dark=$dark action=$action',
            (tester) async {
          // Real progress service with two distinct revisions, isolated
          // synthetic account and remote; never touch production learner data.
          await progress.load();
          final initial = IpaPracticeAttempt.start(pair);
          await progress.save(initial);
          await progress.sync();
          final elsewhere =
              initial.answer(pair.questions.first, 'bad').next();
          remote.rows[initial.id] =
              IpaRemoteRecord(elsewhere, 2, newIpaPracticeId());
          final local = initial.answer(pair.questions.first, 'bed');
          await progress.save(local);
          await progress.sync();
          expect(progress.statusFor(initial.id), IpaSyncStatus.conflict);

          await pump(tester, fromHub: true, width: width, dark: dark,
              scale: 1.5);
          await tap(tester, find.text('Phân biệt âm IPA'));
          await tap(tester, find.text(pair.wordPairLabel));
          expect(find.text('Bạn nghe được từ nào?'), findsOneWidget);
          expect(progress.attempt(initial.id)!.selectedWord, 'bed');
          final resolve = find.widgetWithText(
              TextButton, 'Chọn bản để tiếp tục');
          await tester.ensureVisible(resolve);
          await tester.pumpAndSettle();
          if (action == 'launch') {
            final open = tester.widget<TextButton>(resolve).onPressed!;
            open();
            open();
            await tester.pumpAndSettle();
          } else {
            await tap(tester, resolve);
          }
          expect(find.text('Tiếp tục lượt nào?'), findsOneWidget);

          final label = switch (action) {
            'remote' => 'Dùng bản tài khoản',
            'fork' => 'Giữ thành lượt mới',
            _ => 'Để sau',
          };
          final choice = find.widgetWithText(TextButton, label);
          expect(choice.hitTestable(), findsOneWidget);
          if (action == 'launch') {
            await tap(tester, choice);
          } else {
            final decide = tester.widget<TextButton>(choice).onPressed!;
            decide();
            decide();
            await tester.pumpAndSettle();
          }
          expect(find.text('Tiếp tục lượt nào?'), findsNothing,
              reason: 'one action dismisses exactly one conflict prompt');
          expect(find.text('Bạn nghe được từ nào?'), findsOneWidget,
              reason: 'queued callbacks may not leave the active practice');
          await progress.sync();
          await tester.pumpAndSettle();
          if (action == 'remote') {
            expect(progress.attempts, hasLength(1));
            expect(progress.attempt(initial.id)!.cursor, 1);
            expect(progress.attempt(initial.id)!.answers['q1'], 'bad');
            expect(remote.rows, hasLength(1));
            expect(find.text('Đang xem 2/2'), findsOneWidget);
          } else if (action == 'fork') {
            expect(progress.attempts, hasLength(2),
                reason: 'exactly one requested fork, never two');
            final fork = progress.attempts
                .singleWhere((attempt) => attempt.id != initial.id);
            expect(fork.selectedWord, 'bed');
            expect(progress.attempt(initial.id)!.answers['q1'], 'bad');
            expect(remote.rows, hasLength(2));
            expect(find.text('Đang xem 1/2'), findsOneWidget);
          } else {
            expect(progress.statusFor(initial.id), IpaSyncStatus.conflict);
            expect(progress.attempts, hasLength(1));
            expect(progress.attempt(initial.id)!.selectedWord, 'bed');
            expect(remote.rows[initial.id]!.attempt.answers['q1'], 'bad');
            expect(remote.rows, hasLength(1));
            // A fresh intentional reopen remains possible after cancel.
            await tap(tester, resolve);
            expect(find.text('Tiếp tục lượt nào?'), findsOneWidget);
            await tap(tester, find.text('Để sau'));
            expect(find.text('Tiếp tục lượt nào?'), findsNothing);
            expect(find.text('Bạn nghe được từ nào?'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
