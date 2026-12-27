import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  // The player caches platform initialization; keep viewport variants in one
  // zone. The actual native resume is held until after the answer is saved.
  testWidgets('Saving a Speaking answer cannot leave old audio playing',
      (tester) async {
    final temporary =
        Directory.systemTemp.createTempSync('speaking-transition-');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final selected = File('${temporary.path}/answer.m4a')
      ..writeAsBytesSync([1, 2, 3]);
    UserScope.instance.selectForTesting('speaking-transition-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final messenger = tester.binding.defaultBinaryMessenger;
    void handle(String name, Future<dynamic> Function(MethodCall) callback) {
      messenger.setMockMethodCallHandler(MethodChannel(name), callback);
      addTearDown(
          () => messenger.setMockMethodCallHandler(MethodChannel(name), null));
    }

    Completer<void>? resumeGate;
    int resumes = 0;
    int stops = 0;
    bool platformPlaying = false;
    bool prepareFails = false;
    int prepareFailures = 0;
    handle('flutter_tts', (_) async => 1);
    handle('plugins.flutter.io/path_provider', (_) async => temporary.path);
    handle('xyz.luan/audioplayers.global', (_) async => null);
    handle('xyz.luan/audioplayers.global/events', (_) async => null);
    handle('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        final id = call.arguments['playerId'];
        handle('xyz.luan/audioplayers/events/$id', (_) async => null);
      }
      if (call.method == 'setSourceUrl') {
        if (prepareFails) {
          prepareFailures++;
          throw PlatformException(code: 'decoder_fixture');
        }
        final id = call.arguments['playerId'];
        await messenger.handlePlatformMessage(
            'xyz.luan/audioplayers/events/$id',
            const StandardMethodCodec().encodeSuccessEnvelope(
                {'event': 'audio.onPrepared', 'value': true}),
            null);
      }
      if (call.method == 'resume') {
        resumes++;
        final gate = resumeGate;
        if (gate != null) await gate.future;
        platformPlaying = true;
      }
      if (call.method == 'stop' || call.method == 'pause') {
        stops++;
        platformPlaying = false;
      }
      return null;
    });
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
      await SpeakingForecastRepository.ensureLoaded();
    });
    final topic = SpeakingForecastRepository.getAllTopics()
        .firstWhere((t) => t.partNumber == 1 && t.questions.length >= 2);
    final end = topic.questions.length - 1;
    final lateResults = <String>[];
    for (final width in [320.0, 390.0]) {
      for (final dark in [false, true]) {
        for (final transition in ['next', 'summary', 'reopen']) {
          final finalQuestion = transition != 'next';
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Builder(
                builder: (context) => Scaffold(
                    body: TextButton(
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => SpeakingPracticeScreen(
                                topic: topic,
                                initialQuestionIndex:
                                    finalQuestion ? end : end - 1,
                                audioPicker: () async =>
                                    (path: selected.path, name: 'answer.m4a'),
                              ),
                            )),
                        child: const Text('Open session')))),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          Future<void> tap(Finder finder) async {
            await tester.ensureVisible(finder);
            await tester.tap(finder);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
          }

          await tap(find.text('Open session'));
          final retryUnprepared = width == 320 && !dark && transition == 'next';
          final saveTypedWithUnprepared = width == 390 && dark && transition == 'summary';
          prepareFails = retryUnprepared || saveTypedWithUnprepared;
          final failuresBefore = prepareFailures;
          await tap(find.text('Chọn tệp âm thanh'));
          for (var i = 0;
              i < 50 && find.text('answer.m4a').evaluate().isEmpty;
              i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 20)));
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.pumpAndSettle();
          expect(find.text('answer.m4a'), findsOneWidget);
          final saveButton = find.byKey(const ValueKey('speaking-save-answer'));
          if (prepareFails) {
            final error = find.textContaining('chưa phát được');
            for (var i = 0; i < 50 && error.evaluate().isEmpty; i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
              await tester.pump(const Duration(milliseconds: 250));
            }
            expect(prepareFailures, greaterThan(failuresBefore));
            expect(error, findsWidgets, reason: 'Decoder failure must finish before retry: '
                '${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList()}');
            expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
          }
          prepareFails = false;
          if (retryUnprepared) {
            await tap(find.byIcon(Icons.play_arrow_rounded));
            for (var i = 0; i < 50 && tester.widget<FilledButton>(saveButton).onPressed == null; i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
              await tester.pump(const Duration(milliseconds: 250));
            }
            expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
            await tap(find.byIcon(Icons.pause_rounded));
          }
          const answer = 'Answer kept for original question.';
          await tester.ensureVisible(find.byType(TextField));
          await tester.enterText(find.byType(TextField), answer);
          tester.testTextInput.hide();
          await tester.pumpAndSettle();
          if (retryUnprepared) {
            final storage = UserScopedStorage();
            await tester.runAsync(() => storage.run(() async =>
                (await storage.open()).setString(SpeakingCompletionStore.storageKey, 'bad-fixture')));
            await tap(saveButton);
            await tester.pumpAndSettle();
            expect(find.textContaining('Chưa lưu được tiến độ trên thiết bị'), findsOneWidget);
            expect(find.text(answer), findsOneWidget);
            expect(find.text('answer.m4a'), findsOneWidget);
            expect(find.text('Tiếp tục chỉ trong phiên'), findsOneWidget);
            await tester.runAsync(() => storage.run(() async =>
                (await storage.open()).remove(SpeakingCompletionStore.storageKey)));
          }
          final gate = Completer<void>();
          resumeGate = gate;
          final resumeBefore = resumes;
          await tester.ensureVisible(find.byIcon(Icons.play_arrow_rounded));
          await tester.tap(find.byIcon(Icons.play_arrow_rounded));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(resumes, resumeBefore + 1);
          // The previous platform command is still outstanding, but the
          // learner is free to save and move on without waiting for the audio.
          await tap(find.byKey(const ValueKey('speaking-save-answer')));
          if (finalQuestion) {
            expect(find.text('Đã hoàn thành 1/1 câu'), findsOneWidget);
            expect(find.text('Tiến độ đã lưu trên thiết bị: 1/1 câu xác nhận.'), findsOneWidget);
            if (saveTypedWithUnprepared) {
              expect(find.text('0 câu có âm thanh · 1 câu có văn bản'), findsOneWidget);
              expect(find.textContaining('1 tệp chưa phát được lúc xác nhận'), findsOneWidget);
            }
            if (transition == 'reopen') {
              // Reopening *the same* saved path before the old resume returns
              // must not make the previous playback command current again.
              await tap(find.text(topic.questions[end].questionText));
              expect(find.text(answer), findsOneWidget);
              expect(find.text('answer.m4a'), findsOneWidget);
            }
          } else {
            expect(
                find.text(topic.questions[end].questionText), findsOneWidget);
            expect(find.text(answer), findsNothing);
          }
          final stopsAfterSave = stops;
          gate.complete();
          resumeGate = null;
          // A stale native player can keep scheduling frames. Give its
          // pending completion a finite window before inspecting its state.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          final stopped = !platformPlaying && stops > stopsAfterSave;
          if (!stopped) {
            lateResults.add(
                '$width/$dark/$transition active=$platformPlaying lateStops=${stops - stopsAfterSave}');
          }
          if (!finalQuestion) {
            await tester.ensureVisible(find.byType(TextField));
            await tester.enterText(find.byType(TextField), 'Next answer.');
            tester.testTextInput.hide();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            await tap(find.byKey(const ValueKey('speaking-save-answer')));
            expect(find.text('Đã hoàn thành 2/2 câu'), findsOneWidget);
            expect(find.text('Tiến độ đã lưu trên thiết bị: 2/2 câu xác nhận.'), findsOneWidget);
          }
          final firstIndex = finalQuestion ? end : end - 1;
          if (transition != 'reopen') {
            await tap(find.text(topic.questions[firstIndex].questionText));
          }
          expect(find.text(answer), findsOneWidget);
          expect(find.text('answer.m4a'), findsOneWidget);
          if (stopped) {
            // After stale completion drains, a deliberate new replay still works.
            final beforeReplay = resumes;
            await tap(find.byIcon(Icons.play_arrow_rounded));
            expect(resumes, beforeReplay + 1);
            expect(platformPlaying, isTrue);
            await tap(find.byIcon(Icons.pause_rounded));
            expect(platformPlaying, isFalse);
          }
          await tap(find.text('Về tổng kết'));
          await tap(find.text('Về danh sách chủ đề'));
          expect(find.text('Open session'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      }
    }
    final receiptCount = await tester.runAsync(() =>
        SpeakingCompletionStore().readCompletedPromptCount());
    expect(receiptCount, 2);
    expect(lateResults, isEmpty,
        reason: 'Old native playback resumed after saving its answer');
  });
}
