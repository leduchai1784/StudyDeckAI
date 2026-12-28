import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';

void main() {
  late SupabaseClient client;
  late ListeningService service;
  setUp(() {
    client = SupabaseClient('https://dictation-test.invalid', 'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
      final rows = request.url.path.endsWith('/dictation_sentences')
          ? [
              {'sentence_number': 1, 'target_text': 'Real practice sentence.'},
              {'sentence_number': 2, 'target_text': 'Another sentence.'},
            ]
          : [
              {
                'id': 'a',
                'title': 'Higher band',
                'band_level': 'Band 6.5 - 7.5',
                'category': 'numbers'
              },
              {
                'id': 'b',
                'title': 'Lower band',
                'band_level': 'Band 4.0 - 5.0',
                'category': 'spelling'
              },
            ];
      return http.Response(jsonEncode(rows), 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    service = ListeningService(client: client);
    ListeningService.overrideForTesting = service;
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    await client.dispose();
  });

  test('owner-authorized public self-practice loads actual sentences',
      () async {
    const summary = DictationExercise(
        id: 'a',
        title: 'Practice',
        bandLevel: 'Band 6.5 - 7.5',
        sourceTopic: '',
        durationMinutes: 1,
        sentences: []);
    final detail = await service.fetchDictationDetail(summary);
    expect(detail.sentences.map((sentence) => sentence.targetText),
        ['Real practice sentence.', 'Another sentence.']);
    expect(detail.sentences.first.audioUrl, isNull);
  });

  testWidgets('band choices come from downloaded rows and filter real items',
      (tester) async {
    await tester.runAsync(() => service.fetchDictationExercises());
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const DictationLibraryScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();
    final bandMenu = find.byType(DropdownButton<String>).last;
    await tester.tap(bandMenu);
    await tester.pumpAndSettle();
    expect(find.text('Band 5.5 - 7.0'), findsNothing);
    final choice = find.text('Band 4.0 - 5.0').last;
    expect(choice, findsOneWidget);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Lower band'), findsOneWidget);
    expect(find.text('Higher band'), findsNothing);
  });

  testWidgets('ascending band sort changes exercise order', (tester) async {
    await tester.runAsync(() => service.fetchDictationExercises());
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const DictationLibraryScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thứ tự mặc định'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Band điểm tăng dần'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Lower band')).dy,
        lessThan(tester.getTopLeft(find.text('Higher band')).dy));
  });

  test('incomplete or denied public content never falls back to a fixture',
      () async {
    const summary = DictationExercise(
        id: 'missing',
        title: 'Unavailable',
        bandLevel: '',
        sourceTopic: '',
        durationMinutes: 1,
        sentences: []);
    for (final status in [200, 403]) {
      final unavailable = SupabaseClient(
          'https://dictation-denied.invalid', 'public-test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async => http.Response(
              status == 200
                  ? '[]'
                  : '{"message":"permission denied","code":"42501"}',
              status,
              request: request,
              headers: {'content-type': 'application/json'})));
      try {
        await expectLater(
            ListeningService(client: unavailable).fetchDictationDetail(summary),
            throwsA(status == 200
                ? isA<FormatException>()
                : isA<PostgrestException>()));
      } finally {
        await unavailable.dispose();
      }
    }
  });

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final confirm in [false, true]) {
        testWidgets(
            'Dictation finish dialog consumes its callback once $width $brightness confirm=$confirm',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          UserScope.instance.selectForTesting('dictation-finish-owner');
          addTearDown(() => UserScope.instance.selectForTesting(null));
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(
              const MethodChannel('flutter_tts'), (_) async => 1);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global'),
              (_) async => null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global/events'),
              (_) async => null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers'), (call) async {
            if (call.method == 'create') {
              final id = (call.arguments as Map)['playerId'];
              messenger.setMockMethodCallHandler(
                  MethodChannel('xyz.luan/audioplayers/events/$id'),
                  (_) async => null);
            }
            return null;
          });
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          await tester.runAsync(() => service.fetchDictationExercises());
          final router = GoRouter(
            initialLocation: '/dictation',
            routes: [
              userRoutes.whereType<GoRoute>().singleWhere(
                    (route) => route.path == '/dictation',
                  ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();

          Future<void> tap(Finder target) async {
            await tester.ensureVisible(target);
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          // Enter through the real catalogue, not an isolated dialog.
          await tap(find.text('Higher band'));
          expect(find.byType(ListeningDictationScreen), findsOneWidget);
          expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
          await tap(find.text('Kết thúc'));
          expect(find.text('Kết thúc bài học?'), findsOneWidget);
          final callback = confirm
              ? tester
                  .widget<ElevatedButton>(
                      find.widgetWithText(ElevatedButton, 'Xem kết quả'))
                  .onPressed!
              : tester
                  .widget<TextButton>(
                      find.widgetWithText(TextButton, 'Luyện tiếp'))
                  .onPressed!;
          // Same rendered callback can be queued twice before the dialog
          // has rebuilt/finished its route transition.
          callback();
          callback();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(ListeningDictationScreen), findsOneWidget,
              reason: 'Closing the confirmation must not pop the lesson.');
          expect(find.text('Kết thúc bài học?'), findsNothing);
          if (!confirm) {
            expect(find.text('Câu 1/2'), findsOneWidget);
            await tap(find.text('Kết thúc'));
            await tap(find.text('Xem kết quả'));
          }
          expect(find.text('Kết quả lượt luyện'), findsOneWidget);
          expect(find.text('Chưa kiểm tra câu nào'), findsOneWidget);
          expect(await tester.runAsync(
                  () => DictationScoreRepository().readHistory()),
              isEmpty,
              reason: 'Finishing without a check must not persist a score.');
          await tap(find.byTooltip('Quay lại'));
          expect(find.byType(DictationLibraryScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Dictation ignores a late playback request at ${width}dp',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('dictation-playback-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final oldStop = Completer<int>();
      var firstStop = true;
      final spoken = <String>[];
      messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (call) async {
          if (call.method == 'stop' && firstStop) {
            firstStop = false;
            return oldStop.future;
          }
          if (call.method == 'speak') {
            final args = call.arguments;
            spoken.add((args is Map ? args['text'] : args) as String);
          }
          return 1;
        },
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'),
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (call) async {
          if (call.method == 'create') {
            final id = (call.arguments as Map)['playerId'];
            messenger.setMockMethodCallHandler(
              MethodChannel('xyz.luan/audioplayers/events/$id'),
              (_) async => null,
            );
          }
          return null;
        },
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      const exercise = DictationExercise(
        id: 'playback-race',
        title: 'Practice',
        bandLevel: '',
        sourceTopic: '',
        durationMinutes: 1,
        sentences: [
          DictationSentence(sentenceNumber: 1, targetText: 'First sentence.'),
          DictationSentence(sentenceNumber: 2, targetText: 'Second sentence.'),
        ],
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: ListeningDictationScreen(
          exercise: exercise,
          // Native audio platform initialization is process-global in tests;
          // these synthetic sentences use TTS only. Control the independent
          // recorded-audio stop so each viewport can reach the real TTS gate.
          stopRecordedAudio: () async {},
        ),
      ));
      // Native player creation/stop may finish without requesting another
      // frame; pump bounded time until the TTS gate is actually reached.
      for (var tick = 0; tick < 20 && firstStop; tick++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(firstStop, isFalse);
      expect(spoken, isEmpty);
      final next = find.text('Sau');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.textContaining('Câu 2/2'), findsOneWidget);
      expect(spoken, ['Second sentence.']);

      // Release the older sentence's pending TTS stop after the new
      // sentence is already active. It must not start speech for sentence 1.
      oldStop.complete(1);
      await tester.pumpAndSettle();
      expect(spoken, ['Second sentence.']);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final initiallyPlayable in [true, false]) {
      testWidgets('Recorded Dictation source is reversible at $width playable=$initiallyPlayable',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('dictation-source-choice-owner');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final spoken = <String>[];
        final recorded = <String>[];
        var recordingPlayable = initiallyPlayable;
        messenger.setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (call) async {
          if (call.method == 'speak') {
            final args = call.arguments;
            spoken.add((args is Map ? args['text'] : args) as String);
          }
          return 1;
        });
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
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        const exercise = DictationExercise(
          id: 'mixed-source-fixture',
          title: 'Current cloud practice', bandLevel: '', sourceTopic: '',
          durationMinutes: 1,
          sentences: [
            DictationSentence(sentenceNumber: 1, targetText: 'First sentence.',
                audioUrl: 'https://audio.invalid/one'),
            DictationSentence(sentenceNumber: 2, targetText: 'Second sentence.'),
          ],
        );
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: ListeningDictationScreen(
            exercise: exercise,
            stopRecordedAudio: () async {},
            playRecordedAudio: (url, _) async {
              recorded.add(url);
              if (!recordingPlayable) throw StateError('fixture recording failed');
            },
          ),
        ));
        await tester.pumpAndSettle();
        expect(recorded, ['https://audio.invalid/one']);
        expect(spoken, isEmpty);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        ElevatedButton check() => tester.widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));
        final input = find.byType(TextField);
        await tester.ensureVisible(input);
        await tester.enterText(input, 'First sentence.');
        await tester.pumpAndSettle();
        expect(check().enabled, initiallyPlayable);
        // The original URL can be bypassed deliberately without waiting for
        // failure, but selecting a source does not itself play or award credit.
        await tap(find.byTooltip('Cài đặt giọng đọc'));
        expect(find.text('Nguồn âm thanh'), findsOneWidget);
        final original = find.widgetWithText(ListTile, 'Bản thu của bài học');
        expect(tester.widget<ListTile>(original).trailing, isA<Icon>());
        await tap(find.widgetWithText(ListTile, 'Giọng đọc hệ thống · Anh–Mỹ'));
        expect(recorded, hasLength(1));
        expect(spoken, isEmpty);
        expect(find.text('Giọng đọc hệ thống · Anh–Mỹ'), findsOneWidget);
        expect(check().enabled, initiallyPlayable);
        await tap(find.byTooltip('Phát câu nghe'));
        expect(spoken, ['First sentence.']);
        expect(check().enabled, isTrue);
        // Returning to the supplied original URL is also explicit.
        await tap(find.byTooltip('Cài đặt giọng đọc'));
        expect(tester.widget<ListTile>(
            find.widgetWithText(ListTile, 'Giọng đọc hệ thống · Anh–Mỹ')).trailing, isA<Icon>());
        await tap(original);
        expect(find.text('Bản thu của bài học'), findsOneWidget);
        expect(recorded, hasLength(1));
        expect(spoken, hasLength(1));
        recordingPlayable = true;
        await tap(find.byTooltip('Phát câu nghe'));
        expect(recorded, ['https://audio.invalid/one', 'https://audio.invalid/one']);
        expect(spoken, hasLength(1));
        await tap(find.text('Kiểm tra câu trả lời'));
        expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
        await tap(find.text('Câu tiếp theo'));
        expect(spoken.last, 'Second sentence.');
        await tap(find.byTooltip('Cài đặt giọng đọc'));
        expect(find.text('Giọng đọc máy'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Bản thu của bài học'), findsNothing);
        expect(tester.widget<ListTile>(
            find.widgetWithText(ListTile, 'Anh–Mỹ')).trailing, isA<Icon>());
        await tap(find.byTooltip('Đóng'));
        expect(find.byType(ListeningDictationScreen), findsOneWidget);
        expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
        expect(await tester.runAsync(
            () => DictationScoreRepository().readHistory()), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Failed recording requires explicit voice fallback at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('dictation-audio-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final spoken = <String>[];
      final recorded = <String>[];
      var rejectTts = false;
      messenger.setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), (call) async {
        if (call.method == 'speak') {
          final args = call.arguments;
          spoken.add((args is Map ? args['text'] : args) as String);
          return rejectTts ? 0 : 1;
        }
        return 1;
      });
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
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      const exercise = DictationExercise(
        id: 'recorded-failure',
        title: 'Practice', bandLevel: '', sourceTopic: '', durationMinutes: 1,
        sentences: [
          DictationSentence(sentenceNumber: 1, targetText: 'First sentence.',
              audioUrl: 'https://audio.invalid/one'),
          DictationSentence(sentenceNumber: 2, targetText: 'Second sentence.'),
        ],
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: ListeningDictationScreen(
          exercise: exercise,
          stopRecordedAudio: () async {},
          playRecordedAudio: (url, _) async {
            recorded.add(url);
            throw StateError('fixture media failed');
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(recorded, ['https://audio.invalid/one']);
      expect(spoken, isEmpty);
      expect(find.text('Chưa phát được bản thu của câu này.'), findsOneWidget);
      expect(find.text('Bản thu của bài học'), findsOneWidget);
      expect(find.byTooltip('Cài đặt giọng đọc'), findsOneWidget);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      ElevatedButton check() => tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));
      final field = find.byType(TextField);
      await tester.enterText(field, 'First wrong.');
      await tester.pumpAndSettle();
      expect(check().enabled, isFalse);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      await tap(find.text('Thử nghe lại'));
      expect(recorded, hasLength(2));
      expect(spoken, isEmpty);
      await tap(find.text('Dùng giọng đọc hệ thống'));
      expect(spoken, ['First sentence.']);
      expect(find.textContaining('Giọng đọc hệ thống'), findsOneWidget);
      expect(find.byTooltip('Cài đặt giọng đọc'), findsOneWidget);
      expect(find.textContaining('Chưa phát được'), findsNothing);
      expect(check().enabled, isTrue);
      await tap(find.text('Kiểm tra câu trả lời'));
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      rejectTts = true;
      await tap(find.text('Câu tiếp theo'));
      expect(spoken.last, 'Second sentence.');
      expect(find.text('Chưa phát được giọng đọc hệ thống.'), findsOneWidget);
      expect(find.text('Dùng giọng đọc hệ thống'), findsNothing);
      await tester.enterText(field, 'Second sentence.');
      await tester.pumpAndSettle();
      expect(check().enabled, isFalse);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      rejectTts = false;
      await tap(find.text('Thử nghe lại'));
      expect(spoken.last, 'Second sentence.');
      expect(find.textContaining('Chưa phát được'), findsNothing);
      expect(check().enabled, isTrue);
      await tap(find.text('Kiểm tra câu trả lời'));
      await tap(find.text('Hoàn thành bài tập'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('2/2'), findsOneWidget);
      final history = await tester.runAsync(() => DictationScoreRepository().readHistory());
      expect(history, hasLength(1));
      final original = history!.single;
      expect(original.checkedCount, 2);
      expect(original.exactCount, 1);
      final review = find.text('Luyện lại 1 câu cần ôn');
      await tester.scrollUntilVisible(review.hitTestable(), 100,
          scrollable: find.descendant(of: find.byType(ListView),
              matching: find.byType(Scrollable)));
      await tap(review);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Đã kiểm tra: 0/1'), findsOneWidget);
      expect(find.text('Chưa phát được bản thu của câu này.'), findsOneWidget);
      await tester.enterText(field, 'First sentence.');
      await tester.pumpAndSettle();
      expect(check().enabled, isFalse);
      await tap(find.text('Dùng giọng đọc hệ thống'));
      expect(check().enabled, isTrue);
      await tap(find.text('Kiểm tra câu trả lời'));
      await tap(find.text('Hoàn thành bài tập'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('1/1'), findsOneWidget);
      final afterReview = await tester.runAsync(
          () => DictationScoreRepository().readHistory());
      expect(afterReview!.map((score) => score.toJson()), [original.toJson()]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('Stale successful recording cannot unlock a failed next sentence at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('dictation-stale-audio-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final spoken = <String>[];
      messenger.setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), (call) async {
        if (call.method == 'speak') {
          final args = call.arguments;
          spoken.add((args is Map ? args['text'] : args) as String);
        }
        return 1;
      });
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
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      final old = Completer<void>();
      final requests = <String>[];
      addTearDown(() { if (!old.isCompleted) old.complete(); });
      const exercise = DictationExercise(
        id: 'stale-recording', title: 'Practice', bandLevel: '',
        sourceTopic: '', durationMinutes: 1,
        sentences: [
          DictationSentence(sentenceNumber: 1, targetText: 'First sentence.',
              audioUrl: 'https://audio.invalid/one'),
          DictationSentence(sentenceNumber: 2, targetText: 'Second sentence.',
              audioUrl: 'https://audio.invalid/two'),
        ],
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: ListeningDictationScreen(
          exercise: exercise,
          stopRecordedAudio: () async {},
          playRecordedAudio: (url, _) async {
            requests.add(url);
            if (url.endsWith('/one')) {
              await old.future;
            } else {
              throw StateError('fixture media failed');
            }
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(requests, ['https://audio.invalid/one']);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      await tap(find.text('Sau'));
      expect(find.text('Chưa phát được bản thu của câu này.'), findsOneWidget);
      expect(requests, ['https://audio.invalid/one', 'https://audio.invalid/two']);
      old.complete();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Second sentence.');
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời')).enabled,
          isFalse);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      expect(spoken, isEmpty);
      await tap(find.text('Kết thúc'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('Chưa kiểm tra câu nào'), findsOneWidget);
      expect(await tester.runAsync(() => DictationScoreRepository().readHistory()), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      final theme = brightness == Brightness.dark
          ? AppTheme.darkTheme : AppTheme.lightTheme;
    testWidgets('Dictation answer states at ${width}dp $brightness', (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('dictation-widget-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('flutter_tts'), (_) async => 1);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'),
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (call) async {
          if (call.method == 'create') {
            final id = (call.arguments as Map)['playerId'];
            messenger.setMockMethodCallHandler(
              MethodChannel('xyz.luan/audioplayers/events/$id'),
              (_) async => null,
            );
          }
          return null;
        },
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.runAsync(() => service.fetchDictationExercises());
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: LearningOverview()),
        ),
        userRoutes
            .whereType<GoRoute>()
            .singleWhere((r) => r.path == '/dictation'),
      ]);
      addTearDown(router.dispose);
      final shot = GlobalKey();
      final capture = Platform.environment['DICTATION_LIBRARY_CAPTURE_DIR'];
      if (capture != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        });
      }
      await tester.pumpWidget(
        MaterialApp.router(theme: theme, routerConfig: router,
            builder: (_, child) => RepaintBoundary(key: shot, child: child)),
      );
      Future<void> frame(String name) async {
        if (capture == null) return;
        final layer = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-${brightness.name}-dictation-$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Chép chính tả'));
      await tap(find.text('Higher band'));
      expect(await tester.runAsync(() => DictationScoreRepository().readHistory()),
          isEmpty);
      LinearProgressIndicator progress() =>
          tester.widget<LinearProgressIndicator>(find.byWidgetPredicate(
            (widget) => widget is LinearProgressIndicator &&
                widget.semanticsLabel == 'Tiến độ kiểm tra câu',
          ));
      void readable(Color fg, Color bg, String label) {
        final values = [fg.computeLuminance(), bg.computeLuminance()]..sort();
        expect((values.last + 0.05) / (values.first + 0.05),
            greaterThanOrEqualTo(4.5), reason: label);
      }
      void readableBox(Finder box, String label) {
        final fill =
            (tester.widget<Container>(box).decoration! as BoxDecoration).color!;
        final text = tester.widget<Text>(
            find.descendant(of: box, matching: find.byType(Text)).first);
        readable(text.style!.color!, fill, label);
      }
      readableBox(find.byKey(const ValueKey('dictation-sentence-tab-0')),
          'current sentence');
      await frame('practice');
      expect(find.byTooltip('Phát câu nghe'), findsOneWidget);
      expect(find.byTooltip('Cài đặt giọng đọc'), findsOneWidget);
      // Merely moving to the last sentence must not show 100% completion.
      expect(progress().value, 0);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      await tap(find.text('Sau'));
      expect(find.textContaining('Câu 2/2'), findsOneWidget);
      expect(progress().value, 0);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      await tap(find.text('Trước'));
      expect(find.textContaining('Câu 1/2'), findsOneWidget);
      expect(progress().value, 0);
      await tap(find.byTooltip('Phát câu nghe'));
      expect(find.text('Nghe câu trước khi kiểm tra.'), findsNothing);
      final field = find.byType(TextField);
      final check = find.text('Kiểm tra câu trả lời');
      ElevatedButton button() => tester
          .widget(find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));
      InputDecoration decoration() =>
          tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration;
      expect(button().enabled, isFalse);
      expect((decoration().enabledBorder as OutlineInputBorder).borderRadius,
          BorderRadius.circular(AppRadius.input));
      await tap(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      // Two leading extra tokens must not hide the three LCS-matched words.
      // Coverage is still 100%, but the sentence itself is non-exact.
      await tester.enterText(field, 'extra extra Real practice sentence.');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(decoration().focusedBorder,
          theme.inputDecorationTheme.focusedBorder);
      expect(button().enabled, isTrue);
      expect(check, findsOneWidget);
      expect(tester.getBottomLeft(check).dy, lessThanOrEqualTo(500));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(decoration().enabledBorder!.borderSide.color,
          theme.colorScheme.error);
      expect(find.text('Từ đáp án khớp: 100%'), findsOneWidget);
      expect(find.byWidgetPredicate((widget) =>
          widget is Icon && widget.semanticLabel == 'Câu chưa đúng' &&
              widget.icon == Icons.cancel_rounded &&
              widget.color == theme.colorScheme.error),
          findsOneWidget);
      expect(find.textContaining('kiểm tra từ dư và khoảng trắng'), findsOneWidget);
      Color? chipFill(String word) {
        final chip = find.byWidgetPredicate((widget) =>
            widget is Container && widget.child is Text &&
            (widget.child as Text).data == word &&
            widget.decoration is BoxDecoration);
        expect(chip, findsOneWidget);
        return (tester.widget<Container>(chip).decoration as BoxDecoration).color;
      }
      for (final word in ['Real', 'practice', 'sentence.']) {
        expect(chipFill(word), const Color(0xFFDCFCE7),
            reason: '100% LCS coverage must mark each matched target word green.');
      }
      expect(progress().value, .5);
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      await tester.ensureVisible(find.text('Từ đáp án khớp: 100%'));
      await tester.pumpAndSettle();
      await frame('feedback');
      await tap(find.text('Đáp án'));
      final revealPanel = find.byKey(const ValueKey('dictation-reveal-panel'));
      final revealFill = (tester.widget<Container>(revealPanel).decoration!
          as BoxDecoration).color!;
      final revealed = find.descendant(of: revealPanel,
          matching: find.text('Real practice sentence.'));
      expect(revealed, findsOneWidget);
      readable(tester.widget<Text>(revealed).style!.color!, revealFill,
          'revealed reference');
      expect(progress().value, .5);
      await tap(find.text('Làm lại'));
      expect(progress().value, .5);
      expect(button().enabled, isFalse);
      // The middle word is missing and two extra words precede the final
      // match. Alignment must agree with the score, not the one-word lookahead.
      await tester.enterText(field, 'Real extra extra sentence.');
      await tester.pumpAndSettle();
      await tap(check);
      expect(find.text('Từ đáp án khớp: 66%'), findsOneWidget);
      expect(chipFill('Real'), const Color(0xFFDCFCE7));
      expect(chipFill('practice'), const Color(0xFFFEE2E2));
      expect(chipFill('sentence.'), const Color(0xFFDCFCE7));
      expect(decoration().enabledBorder!.borderSide.color,
          theme.colorScheme.error);
      expect(progress().value, .5);
      await tap(find.text('Làm lại'));
      await tester.enterText(field, 'Real practice sentence.');
      await tester.pumpAndSettle();
      await tap(check);
      expect(decoration().enabledBorder!.borderSide.color,
          LearningArea.vocabulary.foregroundFor(tester.element(field)));
      expect(find.text('Từ đáp án khớp: 100%'), findsOneWidget);
      expect(find.byWidgetPredicate((widget) =>
          widget is Icon && widget.semanticLabel == 'Câu đúng' &&
              widget.icon == Icons.check_circle_rounded &&
              widget.color == LearningArea.vocabulary.foregroundFor(tester.element(field))), findsOneWidget);
      expect(find.textContaining('kiểm tra từ dư và khoảng trắng'), findsNothing);
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      expect(progress().value, .5);

      // Retrying clears the current editor/feedback but preserves the first
      // checked response for the session result.
      await tap(find.text('Làm lại'));
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      await tap(find.text('Sau'));
      expect(progress().value, .5);
      await tap(find.text('Trước'));
      expect(progress().value, .5);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(check, findsOneWidget);
      expect(button().enabled, isFalse);
      expect(find.textContaining('Từ đáp án khớp:'), findsNothing);
      // Answering/revealing/resetting does not save an original receipt until
      // the learner explicitly finishes. The original failed check survives.
      expect(await tester.runAsync(() => DictationScoreRepository().readHistory()),
          isEmpty);
      await tap(find.text('Kết thúc'));
      await tap(find.text('Xem kết quả'));
      final history = await tester.runAsync(
          () => DictationScoreRepository().readHistory());
      final exact = await tester.runAsync(() => service.fetchDictationDetail(
          service.cachedDictationExercises.singleWhere((e) => e.id == 'a')));
      expect(history, hasLength(1));
      final saved = history!.single;
      expect(saved.checkedCount, 1);
      expect(saved.exactCount, 0);
      expect(saved.wordMatchPercent, 100);
      expect(saved.matchesExercise(exact!), isTrue);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Từ đáp án khớp'), findsOneWidget);
      expect(find.text('0 câu'), findsOneWidget);
      expect(find.text('Câu đúng'), findsOneWidget);
      final original = saved.toJson();
      expect(find.text('1/2'), findsOneWidget);
      await frame('summary');
      final resultScrollForContrast = find.descendant(
          of: find.byType(ListView), matching: find.byType(Scrollable));
      for (final index in [0, 1]) {
        final resultBadge = find.byKey(ValueKey('dictation-result-sentence-$index'));
        await tester.scrollUntilVisible(resultBadge.hitTestable(), 120,
            scrollable: resultScrollForContrast);
        readableBox(resultBadge, 'result badge $index');
      }
      await tester.scrollUntilVisible(
          find.text('Kết quả lần kiểm tra đầu tiên').hitTestable(), -120,
          scrollable: resultScrollForContrast);

      // The review contains the originally wrong and unchecked sentences.
      // It begins at zero, and ending without a check is not a zero score.
      final review = find.textContaining('Luyện lại 2 câu cần ôn');
      final resultScroll = find.descendant(
          of: find.byType(ListView), matching: find.byType(Scrollable));
      await tester.scrollUntilVisible(review.hitTestable(), 120,
          scrollable: resultScroll);
      await tester.pumpAndSettle();
      expect(review.hitTestable(), findsOneWidget);
      final action = tester.widget<ElevatedButton>(find.ancestor(
          of: review, matching: find.byWidgetPredicate((w) => w is ElevatedButton)));
      final rendered = tester.widget<RichText>(find.descendant(
          of: review, matching: find.byType(RichText)).first);
      readable(rendered.text.style!.color!,
          action.style!.backgroundColor!.resolve({})!, 'review action');
      await tester.tap(review.hitTestable());
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.textContaining('(Luyện câu cần ôn)'), findsOneWidget);
      expect(progress().value, 0);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      await tap(find.text('Sau'));
      expect(progress().value, 0);
      await tap(find.text('Kết thúc'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('Chưa kiểm tra câu nào'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
      final reviewStatus = find.text('Lượt ôn không tạo điểm gốc mới.');
      await tester.scrollUntilVisible(reviewStatus.hitTestable(), 120,
          scrollable: resultScroll);
      expect(reviewStatus, findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      final originalBadge = find.text('Kết quả lần kiểm tra đầu tiên');
      await tester.scrollUntilVisible(originalBadge.hitTestable(), -120,
          scrollable: resultScroll);
      expect(originalBadge, findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      final afterReview = await tester.runAsync(
          () => DictationScoreRepository().readHistory());
      expect(afterReview!.map((score) => score.toJson()), [original]);
      expect(tester.takeException(), isNull);
    });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final action in ['launch', 'close', 'select']) {
        testWidgets(
            'Dictation voice settings callback is single-flight $width $brightness $action',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          UserScope.instance.selectForTesting('dictation-voice-settings-owner');
          addTearDown(() => UserScope.instance.selectForTesting(null));
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(
              const MethodChannel('flutter_tts'), (_) async => 1);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global'),
              (_) async => null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers.global/events'),
              (_) async => null);
          messenger.setMockMethodCallHandler(
              const MethodChannel('xyz.luan/audioplayers'), (call) async {
            if (call.method == 'create') {
              final id = (call.arguments as Map)['playerId'];
              messenger.setMockMethodCallHandler(
                  MethodChannel('xyz.luan/audioplayers/events/$id'),
                  (_) async => null);
            }
            return null;
          });
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          await tester.runAsync(() => service.fetchDictationExercises());
          final router = GoRouter(
            initialLocation: '/dictation',
            routes: [
              userRoutes.whereType<GoRoute>().singleWhere(
                    (route) => route.path == '/dictation',
                  ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();

          Future<void> tap(Finder target) async {
            await tester.ensureVisible(target);
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          // Actual Cloud catalogue route with injected test responses only.
          await tap(find.text('Higher band'));
          expect(find.byType(ListeningDictationScreen), findsOneWidget);
          final input = find.byType(TextField);
          await tester.ensureVisible(input);
          await tester.enterText(input, 'Draft');
          await tester.pumpAndSettle();

          final settings = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Cài đặt giọng đọc');
          await tester.ensureVisible(settings);
          await tester.pumpAndSettle();
          final launch = tester.widget<IconButton>(settings).onPressed!;
          if (action == 'launch') {
            // Both queued taps still point to the same displayed button.
            launch();
            launch();
            await tester.pumpAndSettle();
          } else {
            await tap(settings);
          }
          expect(find.text('Giọng đọc máy'), findsOneWidget);
          final close = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Đóng');
          expect(close.hitTestable(), findsOneWidget);
          if (action == 'select') {
            final option =
                find.widgetWithText(ListTile, 'Anh–Mỹ');
            expect(option.hitTestable(), findsOneWidget);
            final select = tester.widget<ListTile>(option).onTap!;
            select();
            select();
          } else if (action == 'close') {
            final dismiss = tester.widget<IconButton>(close).onPressed!;
            dismiss();
            dismiss();
          } else {
            await tester.tap(close);
          }
          await tester.pumpAndSettle();

          expect(find.text('Giọng đọc máy'), findsNothing,
              reason: 'one dismissal closes the one settings sheet');
          expect(find.byType(ListeningDictationScreen), findsOneWidget,
              reason: 'settings callbacks must never pop the lesson');
          expect(find.text('Câu 1/2'), findsOneWidget);
          expect(tester.widget<TextField>(input).controller!.text, 'Draft');
          expect(find.text(action == 'select'
                  ? 'Giọng đọc hệ thống · Anh–Mỹ'
                  : 'Giọng đọc hệ thống · Anh–Anh'),
              findsOneWidget);
          expect(await tester.runAsync(
                  () => DictationScoreRepository().readHistory()),
              isEmpty);

          // A fresh intentional open still works after the original route
          // dismisses; repeated callbacks must not lock the feature.
          await tap(settings);
          expect(find.text('Giọng đọc máy'), findsOneWidget);
          final selected = find.widgetWithText(
              ListTile, action == 'select' ? 'Anh–Mỹ' : 'Anh–Anh');
          expect(tester.widget<ListTile>(selected).trailing, isA<Icon>());
          await tap(find.byTooltip('Đóng'));
          expect(find.text('Giọng đọc máy'), findsNothing);
          expect(find.byType(ListeningDictationScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(find.byTooltip('Quay lại'));
          expect(find.byType(DictationLibraryScreen), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
