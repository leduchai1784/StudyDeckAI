import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

final words = <EduWord>[
  EduWord.fromJson({
    'id': 417,
    'title': 'fixture one',
    'viword': 'nghĩa một',
    'level': 'A1'
  }),
  EduWord.fromJson(
      {'id': 418, 'title': 'fixture two', 'viword': 'nghĩa hai', 'level': 'A1'})
];
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    UserScope.instance.selectForTesting('study-a');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  Future<void> open(WidgetTester tester, {int start = 0}) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: FlashcardReviewScreen(
            key: ValueKey(start),
            level: 'A1',
            customWords: words,
            startIndex: start)));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'selected topic studies and resumes without any catalog/client initialization',
      (tester) async {
    await open(tester);
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(
        (await FlashcardProgressService().getDeckProgress('A1'))!.isCompleted,
        isTrue);
    await tester.pumpWidget(const SizedBox());
    await open(tester, start: 1);
    expect(find.text('2/2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'failed local write retains current card and does not report completion',
      (tester) async {
    await open(tester);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user:study-a:private:v1', 'corrupt original');
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('Chưa lưu được tiến độ trên thiết bị. Hãy thử lại.'),
        findsOneWidget);
    expect(prefs.getString('user:study-a:private:v1'), 'corrupt original');
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('owner switch blocks late response instead of storing it under B',
      (tester) async {
    await open(tester);
    UserScope.instance.selectForTesting('study-b');
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(await FlashcardProgressService().getDeckProgress('A1'), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
