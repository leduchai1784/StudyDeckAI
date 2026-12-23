import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_profile.dart';

void main() {
  final snapshot = ProfileSnapshot(
      user: UserProfileModel(
          name: 'Người học có tên dài để kiểm tra bố cục',
          email: 'long.learner.email@example.invalid'),
      targetBand: 6.5,
      streak: 0,
      favoriteCount: 0,
      activityDays: 0,
      completedDecks: 0,
      history: [
        QuizSession(
            id: 'fixture',
            deckId: 'A1',
            totalQuestions: 12,
            correctAnswers: 7,
            score: 100 * 7 / 12,
            completedAt: DateTime(2026, 12, 14)),
      ]);

  for (final width in [320.0, 390.0, 412.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('compact profile fits $width at text scale $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: Scaffold(
              body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ProfileFoundation(data: snapshot),
          )),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('0'), findsNWidgets(5));
        expect(find.text('7/12'), findsOneWidget);
        expect(find.text('Đăng xuất'), findsNothing);
        expect(find.text('Trình độ thực tế: chưa có đánh giá được xác minh.'),
            findsOneWidget);
      });
    }
  }
  testWidgets(
      'goal picker only changes target after selecting a different value',
      (tester) async {
    double? selected;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
          body: SingleChildScrollView(
        child: ProfileFoundation(
            data: snapshot, onTargetChanged: (value) => selected = value),
      )),
    ));
    await tester.tap(find.byTooltip('Chỉnh sửa mục tiêu'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.textContaining('không phải điểm đánh giá'), findsOneWidget);
    await tester.tap(find.text('Band 5.5'));
    await tester.pumpAndSettle();
    expect(selected, 5.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unset target displays honestly at 320dp with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!),
      home: Scaffold(
          body: SingleChildScrollView(
        child: ProfileFoundation(
          data: snapshot.withTarget(null),
          onTargetChanged: (_) {},
        ),
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
    expect(find.text('Band 6.5'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
