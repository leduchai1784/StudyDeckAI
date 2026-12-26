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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shotKey = GlobalKey();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

  testWidgets(
      'CEFR only shows result from validated evaluation; no speech is not graded',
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
            'accuracy_score': ready ? 84 : 0,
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
      theme: AppTheme.lightTheme,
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
    await snapshot(tester, 'pronunciation-04-result-fixture');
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
