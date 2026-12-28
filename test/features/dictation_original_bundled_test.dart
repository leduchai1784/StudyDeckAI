import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _UnavailableCatalogue extends ListeningService {
  @override
  Future<List<DictationExercise>> fetchDictationExercises(
      {bool forceRefresh = false}) async =>
      throw StateError('Cloud catalogue unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    ListeningService.overrideForTesting = _UnavailableCatalogue();
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('original-dictation-owner');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'), (_) async => 1);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
      }
      return null;
    });
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });

  test('all original exact texts and immutable bundled MP3 bytes match manifest', () async {
    final manifest = jsonDecode(await rootBundle.loadString(
      'assets/audio/dictation_sd_v1_manifest.json')) as Map<String, dynamic>;
    expect(manifest['schema'], 1);
    final clips = (manifest['clips'] as List).cast<Map<String, dynamic>>();
    expect(clips, hasLength(15));
    final texts = <String>{}, hashes = <String>{}, ids = <String>{};
    for (final exercise in DictationOriginalPractice.exercises) {
      expect(exercise.sentences, hasLength(5));
      expect(exercise.durationMinutes, 0);
      expect(dictationExerciseFingerprint(exercise), isNotNull);
      expect(DictationOriginalPractice.exerciseById(exercise.id), same(exercise));
      for (final sentence in exercise.sentences) {
        final asset = DictationOriginalPractice.assetFor(exercise, sentence)!;
        final row = clips.singleWhere((item) => item['asset'] == 'assets/$asset');
        expect(ids.add(row['sentence_id'] as String), isTrue);
        expect(texts.add(sentence.targetText), isTrue);
        expect(row['text_sha256'], sha256.convert(utf8.encode(sentence.targetText)).toString());
        final loaded = await rootBundle.load('assets/$asset');
        expect(loaded.lengthInBytes, row['bytes']);
        final bytes = loaded.buffer.asUint8List(loaded.offsetInBytes, loaded.lengthInBytes);
        final hash = sha256.convert(bytes).toString();
        expect(row['audio_sha256'], hash);
        expect(hashes.add(hash), isTrue);
        expect(row['duration_seconds'], greaterThan(0));
        expect(row['voice'], 'slt');
        expect(sentence.isAccurate(sentence.targetText), isTrue);
        expect(sentence.isAccurate('${sentence.targetText} extra'), isFalse);
      }
    }
    expect(ids, hasLength(15));
    final exercise = DictationOriginalPractice.exercises.first;
    const foreign = DictationSentence(sentenceNumber: 1, targetText: 'Foreign');
    expect(DictationOriginalPractice.assetFor(exercise, foreign), isNull);
    final review = DictationExercise(
      id: '${exercise.id}_review', title: 'Review', bandLevel: '',
      sourceTopic: '', durationMinutes: 0, sentences: [exercise.sentences.first],
    );
    expect(DictationOriginalPractice.assetFor(review, review.sentences.first), isNull);
    expect(DictationOriginalPractice.assetFor(review, review.sentences.first,
      wrongReview: true), DictationOriginalPractice.assetFor(exercise, exercise.sentences.first));
  });

  Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
    final directory = Platform.environment['DICTATION_LIBRARY_CAPTURE_DIR'];
    if (directory == null) return;
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$directory/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> viewport(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
  }

  ElevatedButton check(WidgetTester tester) => tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));

  Future<void> fill(WidgetTester tester, String text) async {
    final field = find.byType(TextField).first;
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
  }

  Future<void> play(WidgetTester tester) async {
    final button = find.byTooltip('Phát câu nghe');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      final label = brightness.name;
      testWidgets('actual local catalogue direct entry $width $label',
          (tester) async {
        await viewport(tester, width);
        final key = GlobalKey();
        final router = GoRouter(initialLocation: '/dictation', routes: [
          GoRoute(path: '/dictation', builder: (_, __) => DictationLibraryScreen(archivedFixtureExercises: DictationOriginalPractice.exercises)),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: key, child: child!),
          ),
        ));
        await tester.pumpAndSettle();
        await capture(tester, key, '${width.toInt()}-$label-dictation-original-catalog');
        final card = find.byKey(const ValueKey('dictation-original-market'));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(ListeningDictationScreen), findsOneWidget);
        expect(find.text('Câu 1/5'), findsOneWidget);
        expect(find.text(DictationOriginalPractice.sourceVoice), findsOneWidget);
        expect(check(tester).onPressed, isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('bundled completion gates first-check and exact score $width $label',
          (tester) async {
        await viewport(tester, width);
        final key = GlobalKey();
        final exercise = DictationOriginalPractice.exercises.first;
        final pending = <Completer<bool>>[];
        final requests = <String>[];
        final speeds = <double>[];
        await tester.pumpWidget(MaterialApp(
          theme: brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: key, child: child!),
          ),
          home: ListeningDictationScreen(exercise: exercise,
            playBundledAudio: (asset, speed) {
              requests.add(asset);
              speeds.add(speed);
              final next = Completer<bool>();
              pending.add(next);
              return next.future;
            },
          ),
        ));
        await tester.pumpAndSettle();
        expect(requests, isEmpty, reason: 'no autonomous browser audio');
        await capture(tester, key, '${width.toInt()}-$label-dictation-original-practice');
        await fill(tester, exercise.sentences.first.targetText);
        expect(check(tester).onPressed, isNull);
        await play(tester);
        expect(requests, ['audio/dictation_sd_v1_station_01.mp3']);
        expect(check(tester).onPressed, isNull, reason: 'start alone is not completion');
        pending.first.complete(false);
        await tester.pumpAndSettle();
        expect(find.text('Chưa phát được bản đọc máy có sẵn.'), findsOneWidget);
        expect(check(tester).onPressed, isNull);
        await tester.ensureVisible(find.text('0.75x'));
        await tester.tap(find.text('0.75x'));
        await tester.pump();
        await play(tester);
        expect(speeds, [1.0, 0.75]);
        pending[1].complete(true);
        await tester.pumpAndSettle();
        expect(check(tester).onPressed, isNotNull);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Câu tiếp theo'));
        await tester.pumpAndSettle();
        expect(find.text('Câu 2/5'), findsOneWidget);
        expect(requests, hasLength(2));
        await fill(tester, 'wrong answer');
        expect(check(tester).onPressed, isNull);
        await play(tester);
        expect(requests.last, 'audio/dictation_sd_v1_station_02.mp3');
        pending[2].complete(true);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kết thúc'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem kết quả'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final receipts = await DictationScoreRepository().readHistory();
          expect(receipts, hasLength(1));
          final receipt = receipts.single;
          expect(receipt.exerciseId, exercise.id);
          expect(receipt.contentFingerprint, dictationExerciseFingerprint(exercise));
          expect(receipt.exactCount, 1);
          expect(receipt.checkedCount, 2);
          expect(receipt.totalCount, 5);
        });
        await capture(tester, key, '${width.toInt()}-$label-dictation-original-result');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('late bundled completion from wrong owner cannot unlock or save',
      (tester) async {
    final pending = Completer<bool>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: ListeningDictationScreen(exercise: DictationOriginalPractice.exercises.first,
        playBundledAudio: (_, __) => pending.future),
    ));
    await tester.pumpAndSettle();
    await fill(tester, 'The next train leaves from platform three.');
    await play(tester);
    UserScope.instance.selectForTesting('original-dictation-other');
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'), findsNothing);
    await tester.runAsync(() async {
      expect(await DictationScoreRepository().readHistory(), isEmpty);
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('actual Dictation route does not substitute local originals when Cloud fails',
      (tester) async {
    final router = GoRouter(initialLocation: '/dictation', routes: [
      userRoutes.whereType<GoRoute>().singleWhere((route) => route.path == '/dictation'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách chép chính tả từ máy chủ.'), findsOneWidget);
    for (final theme in ['station', 'campus', 'market']) {
      expect(find.byKey(ValueKey('dictation-original-$theme')), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}
