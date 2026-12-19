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
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> open(WidgetTester tester, {List<EduWord>? selected}) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: FlashcardReviewScreen(
            level: 'A1', levelTitle: 'A1', customWords: selected ?? words)));
    await tester.pumpAndSettle();
  }

  void expectProgress({required int position, required int reviewed}) {
    expect(find.text('Đang xem $position/2'), findsOneWidget);
    expect(find.text('$reviewed/2 từ đã học'), findsOneWidget);
    expect(find.text(words[position - 1].title), findsOneWidget);
  }

  testWidgets(
      'selected topic studies and resumes without any catalog/client initialization',
      (tester) async {
    await open(tester);
    expectProgress(position: 1, reviewed: 0);
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expectProgress(position: 2, reviewed: 1);
    final progress = await FlashcardProgressService().getDeckProgress('A1');
    expect(progress?.lastViewedWordId, words.last.id);
    expect(progress?.isCompleted, isFalse);

    // Remount without passing an index: restore the persisted card ID.
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expectProgress(position: 2, reviewed: 1);
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã hoàn thành bộ thẻ A1'), findsOneWidget);
    expect(
        (await FlashcardProgressService().getDeckProgress('A1'))!.isCompleted,
        isTrue);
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
    expectProgress(position: 1, reviewed: 0);
    expect(find.text('Chưa lưu được tiến độ trên thiết bị. Hãy thử lại.'),
        findsOneWidget);
    expect(prefs.getString('user:study-a:private:v1'), 'corrupt original');
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('owner switch blocks late response instead of storing it under B',
      (tester) async {
    await open(tester);
    expectProgress(position: 1, reviewed: 0);
    final response = tester
        .widget<InkWell>(find
            .ancestor(of: find.text('Chưa nhớ'), matching: find.byType(InkWell))
            .first)
        .onTap!;

    UserScope.instance.selectForTesting('study-b');
    // A queued interaction from A must not write progress for B.
    response();
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text(words.first.title), findsNothing);
    expect(await FlashcardProgressService().getDeckProgress('A1'), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('empty selected deck shows no cards and does not write progress',
      (tester) async {
    await open(tester, selected: const []);
    expect(find.text('Không có thẻ cần học hoặc ôn'), findsOneWidget);
    expect(find.text('Chưa nhớ'), findsNothing);
    expect(await FlashcardProgressService().getDeckProgress('A1'), isNull);
    expect(tester.takeException(), isNull);
  });
}
