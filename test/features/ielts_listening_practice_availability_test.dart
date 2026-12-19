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
  setUp(() {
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
      final practice = find.text('Luyện tập');
      await tester.ensureVisible(practice);
      await tester.tap(practice);
      await tester.pumpAndSettle();
      expect(find.text('Customer Name: [1]'), findsOneWidget);
      expect(find.text('Chỉ xem'), findsOneWidget);
      expect(find.byTooltip('Tốc độ phát'), findsOneWidget);
      final field = find.byType(TextField).first;
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Miller');
      await tester.pumpAndSettle();
      expect(find.text('Đã làm: 1/1'), findsOneWidget);
      expect(find.text('Nộp bài'), findsNothing);
      await tester.tap(find.byTooltip('Đóng'));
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
