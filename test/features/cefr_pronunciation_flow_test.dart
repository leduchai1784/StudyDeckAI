import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_pronunciation_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/cefr_browser_recording.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';
import 'package:studydeck_ai/features/flashcard/models/cefr_round_evidence.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_catalog_browser.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/models/vocabulary_completeness.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

class _Catalog extends CloudLearningCatalog {
  bool fail = false;
  bool preview = false;
  bool empty = false;
  @override
  Future<VocabularyCatalogPage> combinedCefrPage({int offset = 0}) async =>
      VocabularyCatalogPage(
        items: [
          for (final level in cefrLevels)
            VocabularyTopicSummary(
              collection: VocabularyCollection.cefr,
              courseId: 'combined-cefr',
              lessonId: 'combined-cefr-$level',
              title: 'CEFR $level',
              orderIndex: cefrLevels.indexOf(level),
              releaseDescription: 'fixture',
              cefrLevel: level,
            ),
        ],
        totalTopics: 6,
        nextOffset: null,
        releaseDescription: 'fixture',
      );

  @override
  Future<Map<String, dynamic>> vocabularyTopic(
    VocabularyTopicSummary summary,
  ) async {
    if (fail) throw StateError('offline');
    return {
      'id': summary.cefrLevel,
      'title': summary.title,
      'catalog_preview': preview,
      'words': [
        if (!empty)
          for (var i = 0; i < 6; i++)
            {
              'id': 100 + i,
              'title': [
                'borrow',
                'quiet',
                'choose',
                'carry',
                'arrive',
                'spring'
              ][i],
              'viword': [
                'mượn',
                'yên tĩnh',
                'lựa chọn',
                'mang theo',
                'đến nơi',
                'mùa xuân'
              ][i],
              'description': i == 0
                  ? 'Dùng tạm đồ của người khác rồi trả lại.'
                  : 'Definition $i',
              'transcription': [
                '/ˈbɑːr.oʊ/',
                '/ˈkwaɪət/',
                '/tʃuːz/',
                '/ˈkæri/',
                '/əˈraɪv/',
                '/sprɪŋ/'
              ][i],
              'example': [
                'Can I borrow your pen?',
                'The library is quiet.',
                'Choose a book you like.',
                'I carry a bag to class.',
                'We arrive at eight.',
                'I love spring.'
              ][i],
              'review_status': 'approved',
              'level': summary.cefrLevel,
            },
      ],
    };
  }
}

class _WebRecordingFixture extends CefrBrowserRecording {
  _WebRecordingFixture(this.result, {this.denied = false, this.startGate});
  final Future<String?> result;
  final bool denied;
  final Future<void>? startGate;
  bool started = false;
  bool disposed = false;
  int stops = 0;

  @override
  Future<void> start() async {
    if (denied) throw StateError('Fixture permission denied');
    if (startGate != null) await startGate;
    started = true;
  }

  @override
  Future<String?> stop() {
    stops++;
    return result;
  }

  @override
  void dispose() => disposed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shotKey = GlobalKey();
  setUp(() {
    // This microphone/recording fixture explicitly uses the mocked native
    // sample reader; vocabulary bank tests cover bundled word audio separately.
    SharedPreferences.setMockInitialValues({'studydeck_word_audio_source_v1':'device'});
    UserScope.instance.selectForTesting('cefr-direct');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (_) async => 1,
    );
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<GoRouter> build(WidgetTester tester, _Catalog catalog) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: VocabularyCatalogBrowser(cefr: true, catalog: catalog),
          ),
        ),
        GoRoute(
          path: '/ielts-topic',
          builder: (_, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary,
            catalog: catalog,
          ),
        ),
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/flashcard-review',
            ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (_, child) => RepaintBoundary(key: shotKey, child: child)),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> fonts(WidgetTester tester) async {
    await tester.runAsync(() async {
      final fonts = FontLoader('BeVietnamPro');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        fonts.addFont(rootBundle
            .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
      }
      await fonts.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
      final noto = File('/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf');
      if (noto.existsSync()) {
        await (FontLoader('Noto Sans')
              ..addFont(
                  Future.value(ByteData.sublistView(noto.readAsBytesSync()))))
            .load();
      }
    });
  }

  Future<void> snapshot(WidgetTester tester, String name) async {
    final folder = Platform.environment['CEFR_PRONUNCIATION_CAPTURE_DIR'];
    if (folder == null) return;
    if (tester.view.physicalSize.width == 320) name = '320-$name';
    final boundary =
        shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 2);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      img.dispose();
    });
  }

  void platformMocks(WidgetTester tester, String? Function() stopPath,
      {String? temporaryPath, bool Function()? permission}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
      messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
      addTearDown(() =>
          messenger.setMockMethodCallHandler(MethodChannel(channel), null));
    }

    if (temporaryPath != null) {
      handle('plugins.flutter.io/path_provider', (_) async => temporaryPath);
    }
    handle('xyz.luan/audioplayers.global', (_) async => null);
    handle('xyz.luan/audioplayers.global/events', (_) async => null);
    handle('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        handle('xyz.luan/audioplayers/events/$id', (_) async => null);
      }
      return null;
    });
    handle('com.llfbandit.record/messages', (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['recorderId'];
        handle('com.llfbandit.record/events/$id', (_) async => null);
      }
      if (call.method == 'hasPermission') return permission?.call() ?? true;
      return call.method == 'stop' ? stopPath() : null;
    });
  }


  Future<void> openWebRound(
    WidgetTester tester,
    CefrBrowserRecording Function() factory, {
    double width = 390,
    int wordCount = 2,
    bool mixed = false,
    List<bool?>? exits,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    platformMocks(tester, () => null);
    final words = [
      for (var i = 0; i < wordCount; i++)
        EduWord.fromJson({
          'id': 100 + i,
          'title': ['apple', 'book', 'chair', 'door'][i],
          'transcription': ['/ˈæpəl/', '/bʊk/', '/tʃeə/', '/dɔː/'][i],
          'viword': ['quả táo', 'quyển sách', 'ghế', 'cửa'][i],
          'level': 'A1',
        }),
    ];
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await context.push<bool>('/flashcard-review');
              exits?.add(result);
            },
            child: const Text('Mở bộ thẻ'),
          ),
        ),
      ),
      // Exact production screen with only the recorder boundary replaced.
      GoRoute(
        path: '/flashcard-review',
        builder: (_, __) => FlashcardReviewScreen(
          level: 'A1',
          levelTitle: 'CEFR A1',
          customWords: words,
          cefrPractice: true,
          browserRecordingFactory: factory,
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: theme ?? AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở bộ thẻ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi chế độ'));
    await tester.pumpAndSettle();
    final tile = find.byKey(ValueKey(
        mixed ? 'cefr-mode-mixed' : 'cefr-mode-pronunciation'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final confirm = find.text(
        mixed ? 'Bắt đầu với Tổng hợp' : 'Bắt đầu với Phát âm');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> startWebRecording(WidgetTester tester) async {
    final microphone = find.descendant(
        of: find.byType(FlashcardPronunciationView),
        matching: find.byIcon(Icons.mic_rounded));
    await tester.ensureVisible(microphone);
    await tester.pump();
    expect(microphone.hitTestable(), findsOneWidget);
    await tester.tap(microphone);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> stopWebRecording(WidgetTester tester, {bool settle = true}) async {
    final stop = find.descendant(
        of: find.byType(FlashcardPronunciationView),
        matching: find.byIcon(Icons.stop_rounded));
    await tester.ensureVisible(stop);
    await tester.pump();
    expect(stop.hitTestable(), findsOneWidget);
    await tester.tap(stop);
    await tester.pump();
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> webTap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('CEFR local Web pronunciation contrast $width $brightness',
          (tester) async {
        await openWebRound(tester,
            () => _WebRecordingFixture(Future.value('blob:fixture')),
            width: width, theme: brightness == Brightness.dark
                ? AppTheme.darkTheme : AppTheme.lightTheme);
        void readable(Color foreground, Color background, double minimum) {
          final values = [foreground.computeLuminance(), background.computeLuminance()]..sort();
          expect((values.last + 0.05) / (values.first + 0.05),
              greaterThanOrEqualTo(minimum));
        }
        final pronunciation = find.byType(FlashcardPronunciationView);
        final ipa = find.descendant(of: pronunciation,
            matching: find.byWidgetPredicate((widget) =>
                widget is Text && (widget.data?.startsWith('/') ?? false)));
        expect(ipa, findsOneWidget);
        final surface = AppColors.of(tester.element(ipa)).surface;
        readable(tester.widget<Text>(ipa).style!.color!, surface, 4.5);
        await startWebRecording(tester);
        final stop = find.descendant(of: pronunciation,
            matching: find.byIcon(Icons.stop_rounded));
        final box = tester.widgetList<Container>(find.ancestor(of: stop,
            matching: find.byType(Container))).firstWhere((box) =>
                box.decoration is BoxDecoration &&
                (box.decoration as BoxDecoration).color == const Color(0xFFE11D48));
        readable(tester.widget<Icon>(stop).color!,
            (box.decoration as BoxDecoration).color!, 3);
        final recording = find.textContaining('Đang thu 00:');
        readable(tester.widget<Text>(recording).style!.color!, surface, 4.5);
        await stopWebRecording(tester);
        expect(find.text('1/2 từ đã thu âm'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('CEFR Web records distinct words, then summarizes ungraded at $width',
        (tester) async {
      final attempts = <_WebRecordingFixture>[];
      final exits = <bool?>[];
      await openWebRound(tester, () {
        final attempt = _WebRecordingFixture(Future.value('blob:fixture'));
        attempts.add(attempt);
        return attempt;
      }, width: width, exits: exits);
      expect(find.text('Tự luyện'), findsOneWidget);
      expect(find.text('Tổng kết'), findsNothing);
      await startWebRecording(tester);
      expect(attempts.single.started, isTrue);
      expect(find.text('Tổng kết'), findsNothing);
      await stopWebRecording(tester);
      expect(attempts.single.stops, 1);
      final replay = find.text('Nghe lại giọng của bạn');
      await tester.ensureVisible(replay);
      expect(replay.hitTestable(), findsOneWidget);
      expect(find.text('1/2 từ đã thu âm'), findsOneWidget);
      // Finishing a partial self-practice must not claim all cards completed.
      await webTap(tester, 'Tổng kết');
      expect(find.text('Đã thu âm 1/2 từ'), findsOneWidget);
      expect(find.text('Hoàn thành lượt học'), findsNothing);
      await webTap(tester, 'Tiếp tục tự luyện');
      expect(find.text('1/2 từ đã thu âm'), findsOneWidget);
      // Re-recording the same word is one distinct recorded word.
      await startWebRecording(tester);
      await stopWebRecording(tester);
      expect(attempts, hasLength(2));
      expect(find.text('1/2 từ đã thu âm'), findsOneWidget);
      await webTap(tester, 'Sau');
      await startWebRecording(tester);
      await stopWebRecording(tester);
      expect(find.text('2/2 từ đã thu âm'), findsOneWidget);
      await webTap(tester, 'Tổng kết');
      expect(find.text('Tổng kết tự luyện'), findsOneWidget);
      expect(find.text('Đã thu âm 2/2 từ'), findsOneWidget);
      expect(find.text('Không chấm điểm phát âm trên Web.'), findsOneWidget);
      expect(find.text('100%'), findsNothing);
      final stats = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('A1'));
      expect(stats, isEmpty);
      final deck = await tester.runAsync(
          () => FlashcardProgressService().getDeckProgress('A1'));
      expect(deck!.completedCards, 0);
      expect(deck.completedAt, isNull);
      final receipts = await tester.runAsync(() =>
          VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.cefr));
      expect(receipts, isEmpty);
      await webTap(tester, 'Về bộ thẻ');
      expect(find.text('Mở bộ thẻ'), findsOneWidget);
      expect(exits, [null], reason: 'Self-practice is not graded completion');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('CEFR Web failed or empty recordings and stale navigation do not count',
      (tester) async {
    final pending = Completer<String?>();
    final attempts = <_WebRecordingFixture>[
      _WebRecordingFixture(Future.value(null), denied: true),
      _WebRecordingFixture(Future.value(null)),
      _WebRecordingFixture(Future.value('')),
      _WebRecordingFixture(pending.future),
    ];
    var index = 0;
    await openWebRound(tester, () => attempts[index++]);
    await startWebRecording(tester);
    await tester.pumpAndSettle();
    expect(find.text('Tổng kết'), findsNothing);
    for (var i = 0; i < 2; i++) {
      await startWebRecording(tester);
      await stopWebRecording(tester);
      expect(find.text('Tổng kết'), findsNothing);
      expect(find.text('Nghe lại giọng của bạn'), findsNothing);
    }
    await startWebRecording(tester);
    await stopWebRecording(tester, settle: false);
    await webTap(tester, 'Sau');
    // Return to the same word: the previous visit's stop is stale.
    await webTap(tester, 'Trước');
    pending.complete('blob:stale');
    await tester.pumpAndSettle();
    expect(attempts.last.disposed, isTrue);
    expect(find.text('0/2 từ đã thu âm'), findsOneWidget);
    expect(find.text('Tổng kết'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CEFR Web pending microphone start canceled by leaving word',
      (tester) async {
    final start = Completer<void>();
    final attempt = _WebRecordingFixture(Future.value('blob:unused'),
        startGate: start.future);
    await openWebRound(tester, () => attempt);
    await startWebRecording(tester);
    await webTap(tester, 'Sau');
    start.complete();
    await tester.pumpAndSettle();
    expect(attempt.disposed, isTrue);
    expect(attempt.stops, 0);
    expect(find.text('0/2 từ đã thu âm'), findsOneWidget);
    expect(find.text('Tổng kết'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CEFR Web pending stop does not survive account change',
      (tester) async {
    final pending = Completer<String?>();
    final attempt = _WebRecordingFixture(pending.future);
    await openWebRound(tester, () => attempt);
    await startWebRecording(tester);
    await stopWebRecording(tester, settle: false);
    UserScope.instance.selectForTesting('other-learner');
    await tester.pumpAndSettle();
    UserScope.instance.selectForTesting('cefr-direct');
    pending.complete('blob:stale-owner');
    await tester.pumpAndSettle();
    expect(attempt.disposed, isTrue);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text('Tổng kết'), findsNothing);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('A1'));
    expect(stats, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CEFR mixed separates a real correct response from recorded-only words',
      (tester) async {
    await openWebRound(tester,
        () => _WebRecordingFixture(Future.value('blob:fixture')),
        wordCount: 4, mixed: true);
    await tester.enterText(find.byType(TextField), 'apple');
    await tester.pump();
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();
    // Listening and cloze inputs blink indefinitely; bounded pumps allow the
    // actual transition without waiting for those cursors to stop animating.
    Future<void> advance(String label, int position) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      expect(find.text('Đang xem $position/4'), findsOneWidget);
    }
    await advance('Tiếp tục', 2);
    await advance('Sau', 3);
    await advance('Sau', 4);
    expect(find.text('Tự luyện'), findsOneWidget);
    expect(find.text('1/4 từ đã học'), findsOneWidget);
    await startWebRecording(tester);
    await stopWebRecording(tester);
    expect(find.text('1/4 từ đã học'), findsOneWidget);
    await webTap(tester, 'Tổng kết');
    expect(find.text('Tổng kết tự luyện'), findsOneWidget);
    expect(find.text('1/4 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('Đúng 1/1'), findsOneWidget);
    expect(find.text('Đã thu âm 1/4 từ'), findsOneWidget);
    expect(find.text('100%'), findsNothing);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('A1'));
    expect(stats!.keys, [100]);
    expect(stats[100]!.isMastered, isTrue);
    final deck = await tester.runAsync(
        () => FlashcardProgressService().getDeckProgress('A1'));
    expect(deck!.completedCards, 1);
    expect(deck.completedAt, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
        'CEFR pronunciation ${width.toInt()}: ready / recording / no audio',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await fonts(tester);
      platformMocks(tester, () => null);
      await build(tester, _Catalog());
      await tester.tap(find.text('A1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đổi chế độ'));
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('cefr-mode-pronunciation'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final confirm = find.text('Bắt đầu với Phát âm');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Sau'));
        await tester.pumpAndSettle();
      }
      final view = find.byType(FlashcardPronunciationView);
      expect(find.text('Carry'), findsOneWidget);
      expect(find.text('Mang theo'), findsOneWidget);
      expect(
          tester.widget<FlashcardPronunciationView>(view).word.title, 'carry');

      void checkRow(Finder a, Finder b, {String? c}) {
        final x = tester.getCenter(a);
        final y = tester.getCenter(b);
        expect(x.dx, lessThan(y.dx));
        expect((x.dy - y.dy).abs(), lessThan(3));
        if (c != null) {
          final z = tester.getCenter(find.text(c));
          expect(z.dx, greaterThan(y.dx));
          expect((z.dy - y.dy).abs(), lessThan(3));
        }
      }

      checkRow(find.text('Phát âm AI'), find.byTooltip('Nghe mẫu'));
      checkRow(find.text('Trước'), find.text('4 / 6'), c: 'Sau');
      await snapshot(tester, 'pronunciation-01-ready');
      await tester.tap(
          find.descendant(of: view, matching: find.byIcon(Icons.mic_rounded)));
      await tester.pump(const Duration(milliseconds: 200));
      checkRow(find.text('Trước'), find.text('4 / 6'), c: 'Sau');
      await snapshot(tester, 'pronunciation-02-recording');
      await tester.tap(
          find.descendant(of: view, matching: find.byIcon(Icons.stop_rounded)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa thu được giọng nói.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Tiếp tục'), findsNothing);
      await snapshot(tester, 'pronunciation-03-warning');

      await tester.tap(find.text('Sau'));
      await tester.pumpAndSettle();
      expect(find.text('Arrive'), findsOneWidget);
      expect(find.textContaining('Chưa thu được giọng nói.'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('CEFR native permission denial can retry without grading',
      (tester) async {
    var checks = 0;
    var requests = 0;
    platformMocks(tester, () => null, permission: () {
      checks++;
      return false;
    });
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async {
        requests++;
        throw StateError('No audio');
      },
    ));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: FlashcardPronunciationView(
          word: EduWord.fromJson({'id': 1, 'title': 'carry', 'viword': 'mang'}),
          cefrLayout: true,
          evaluationService: service,
          onAnswer: (_) => fail('Cannot grade denied recording'),
          onSpeak: () {},
        ),
      ),
    ));
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Cần Quyền Microphone'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(checks, 2);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.stop_rounded), findsNothing);
    expect(requests, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  for (final brightness in Brightness.values) {
  testWidgets(
      'CEFR only shows result from validated evaluation; no speech is not graded $brightness',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir =
        Directory.systemTemp.createTempSync('cefr-pronunciation-fixture');
    addTearDown(() => dir.deleteSync(recursive: true));
    final source = File('${dir.path}/synthetic.m4a')
      ..writeAsBytesSync([1, 2, 3]);
    final empty = File('${dir.path}/empty.m4a')..createSync();
    String stopPath = empty.path;
    platformMocks(tester, () => stopPath, temporaryPath: dir.path);
    await fonts(tester);
    var requests = 0;
    var ready = false;
    var score = 84;
    String? reference;
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        expect(operation, 'shadowing');
        requests++;
        reference = input['reference'] as String;
        return AiGatewayReply(200, {
          'output': {
            'no_speech_detected': !ready,
            'accuracy_score': ready ? score : 0,
            'fluency_score': ready ? 82 : 0,
            'completeness_score': ready ? 100 : 0,
            'ai_feedback': ready
                ? 'Phản hồi mẫu để kiểm tra giao diện.'
                : 'Không có giọng nói.',
            'words': [
              if (ready)
                {'word': 'carry', 'confidence': 0.84, 'status': 'correct'}
            ],
          }
        });
      },
    ));

    final word = EduWord.fromJson({
      'id': 103,
      'title': 'carry',
      'viword': 'mang theo',
      'transcription': '/ˈkæri/',
      'level': 'A1',
    });
    final answers = <bool>[];
    final evidence = CefrRoundEvidence();
    await tester.pumpWidget(MaterialApp(
      theme: brightness == Brightness.dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      home: Scaffold(
        appBar: AppBar(title: const Text('Kết quả AI · Dữ liệu kiểm thử')),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 160),
          child: FlashcardPronunciationView(
            word: word,
            cefrLayout: true,
            evaluationService: service,
            onAnswer: (passed) {
              answers.add(passed);
              evidence.record(word.id, FlashcardStudyMode.pronunciation, passed);
            },
            onSpeak: () {},
          ),
        ),
      ),
      builder: (_, child) => RepaintBoundary(key: shotKey, child: child),
    ));

    Future<void> recordAndStop(Finder done) async {
      await tester.tap(find.byIcon(Icons.mic_rounded));
      final stop = find.byIcon(Icons.stop_rounded);
      for (var i = 0; i < 40 && stop.evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 14)));
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(stop, findsOneWidget);
      await tester.tap(stop);
      for (var i = 0; i < 40 && done.evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 14)));
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(done, findsOneWidget);
    }

    final warning = find.textContaining('Chưa thu được giọng nói.');
    await recordAndStop(warning);
    expect(requests, 0);
    stopPath = source.path;
    await recordAndStop(warning);
    expect(requests, 1);
    expect(answers, isEmpty);
    expect(evidence.summarize([word.id]), isEmpty);
    expect(find.text('Tiếp tục'), findsNothing);
    ready = true;
    await recordAndStop(find.text('84%'));
    expect(requests, 2);
    expect(
        reference, 'carry'); // UI capitalization does not change AI reference.
    expect(answers, isEmpty);
    expect(evidence.summarize([word.id]), isEmpty);
    final again = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Nói lại'),
    );
    final next = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Tiếp tục'),
    );
    expect(again.style!.backgroundColor!.resolve({}), LearnHub.sky);
    expect(next.style!.backgroundColor!.resolve({}), LearnHub.green);
    expect(next.style!.side!.resolve({}),
        const BorderSide(color: LearnHub.ink, width: 2));
    final wordBottom = tester.getBottomLeft(find.text('Mang theo')).dy;
    final scoreTop = tester.getTopLeft(find.text('84%')).dy;
    final feedbackTop =
        tester.getTopLeft(find.text('Phản hồi mẫu để kiểm tra giao diện.')).dy;
    final replayTop = tester.getTopLeft(find.text('Nghe lại giọng của bạn')).dy;
    expect(scoreTop - wordBottom, lessThan(48));
    expect(scoreTop, lessThan(feedbackTop));
    expect(feedbackTop, lessThan(replayTop));
    if (brightness == Brightness.light) {
      await snapshot(tester, 'pronunciation-04-result-fixture');
    }
    void scoreReadable(int value) {
      final label = find.text('$value%');
      final box = tester.widgetList<Container>(find.ancestor(of: label,
          matching: find.byType(Container))).firstWhere((box) =>
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).shape == BoxShape.circle);
      final background = Color.alphaBlend((box.decoration as BoxDecoration).color!,
          AppColors.of(tester.element(label)).surface);
      final values = [tester.widget<Text>(label).style!.color!.computeLuminance(),
          background.computeLuminance()]..sort();
      expect((values.last + 0.05) / (values.first + 0.05), greaterThanOrEqualTo(4.5));
    }
    scoreReadable(84);
    for (final value in [70, 40, 84]) {
      await tester.tap(find.text('Nói lại'));
      await tester.pumpAndSettle();
      score = value;
      await recordAndStop(find.text('$value%'));
      scoreReadable(value);
      expect(answers, isEmpty);
    }
    expect(requests, 5);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(answers, [true]);
    final graded = evidence.summarize([word.id]).single;
    expect(graded.mode, FlashcardStudyMode.pronunciation);
    expect(graded.answered, 1);
    expect(graded.passed, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  }
}
