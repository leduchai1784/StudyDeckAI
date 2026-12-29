import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';

const _fixture = ListeningTest(
  id: 'public-listening-fixture',
  title: 'Cambridge fixture',
  subtitle: 'Part 1',
  bookSeries: 10,
  bandTarget: '',
  durationMinutes: 30,
  sections: [
    ListeningSection(
      partNumber: 1,
      sectionTitle: 'Booking',
      sectionInstruction: 'Write one word.',
      fullTranscript: '',
      questions: [
        ListeningQuestion(
          questionNumber: 1,
          type: QuestionType.gapFill,
          questionText: 'Customer Name: [1]',
          correctAnswer: '',
          explanation: '',
          audioTimestampSeconds: 0,
          transcriptEvidence: '',
        ),
      ],
    ),
  ],
);

void main() {
  late String events;
  final calls = <String>[];
  Future<void> emit(String event, [Object value = true]) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      events,
      const StandardMethodCodec().encodeSuccessEnvelope({
        'event': event,
        'value': value,
      }),
      null,
    );
  }

  setUp(() {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (_) async => 1,
    );
    for (final name in [
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        calls.add(call.method);
        if (call.method == 'setSourceUrl') await emit('audio.onPrepared');
        if (call.method == 'seek') await emit('audio.onSeekComplete');
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          events = 'xyz.luan/audioplayers/events/$id';
          messenger.setMockMethodCallHandler(
            MethodChannel(events),
            (_) async => null,
          );
        }
        return null;
      },
    );
  });

  // Keep the plugin's global initialization in one fake async scope.
  testWidgets('replay starts from zero after completion at 320 and 390 dp',
      (tester) async {
    for (final width in [320.0, 390.0]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final test = _fixture.copyWithSections([
        ListeningSection(
          partNumber: 1,
          sectionTitle: 'Practice',
          sectionInstruction: '',
          fullTranscript: '',
          audioUrl: 'https://example.invalid/test.mp3',
          questions: _fixture.sections.single.questions,
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: CambridgeTestsListScreen(volume: 10, tests: [test]),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Luyện nghe'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await emit('audio.onDuration', 20000);
      // Position polling while genuinely playing schedules frames; drive a
      // bounded frame, then deliver the platform completion event.
      await tester.pump(const Duration(milliseconds: 100));
      await emit('audio.onComplete');
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(calls, contains('resume'));
      expect(calls, isNot(contains('seek')));
      expect(find.text('Chỉ xem'), findsOneWidget);
      await emit('audio.onComplete');
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(find.byTooltip('Lùi 5s'));
      await tester.pumpAndSettle();
      expect(calls, contains('seek'));
      calls.clear();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(calls, contains('resume'));
      expect(calls, isNot(contains('setSourceUrl')));
      calls.clear();
      await tester.pumpWidget(const SizedBox.shrink());
      // Disposal stops the native player immediately; allow the bounded
      // asynchronous plugin release timeout to finish in the fake clock.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(calls, contains('stop'));
      expect(tester.takeException(), isNull);
    }
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('public Cambridge practice at $width has no timed exam', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CambridgeTestsListScreen(volume: 10, tests: [_fixture]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thi thật (30p)'), findsNothing);
      final practice = find.text('Luyện nghe');
      await tester.ensureVisible(practice);
      await tester.tap(practice);
      await tester.pumpAndSettle();
      expect(find.text('Customer Name:'), findsOneWidget);
      expect(find.text('Chỉ xem'), findsOneWidget);
      expect(find.byTooltip('Cài đặt âm thanh'), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(find.textContaining('chưa có audio'), findsOneWidget);
      expect(calls, isNot(contains('resume')));
      final field = find.byType(TextField).first;
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Miller');
      await tester.pumpAndSettle();
      expect(find.text('Đã làm: 1/1'), findsOneWidget);
      expect(find.text('Nộp bài'), findsNothing);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Rời bài nghe?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Rời bài'));
      await tester.pumpAndSettle();
      expect(find.byType(CambridgeTestsListScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an old exam link cannot show a frozen timer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ListeningTestScreen(test: _fixture, isRealTest: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
    expect(find.text('30:00'), findsNothing);
    expect(find.text('Chỉ xem'), findsOneWidget);
    expect(find.text('Nộp bài'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
