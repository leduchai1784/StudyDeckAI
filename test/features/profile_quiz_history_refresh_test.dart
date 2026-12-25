import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveAttempt(
      String deck, String id, int correct, DateTime date) async {
    await FlashcardProgressService().recordQuizResult(QuizSession(
      id: id,
      deckId: deck,
      totalQuestions: 10,
      correctAnswers: correct,
      score: correct * 10.0,
      completedAt: date,
    ));
  }

  Future<GoRouter> openHistory(
      WidgetTester tester, double width, String location) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: location, routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(width == 320 ? 2 : 1)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Quiz history refreshes saved results at $width',
        (tester) async {
      final owner = 'history-refresh-$width';
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting(owner);
      await tester.runAsync(() async {
        await saveAttempt('HISTORY_A', 'first', 8, DateTime.utc(2026, 1, 1));
      });
      final router = await openHistory(tester, width, '/profile/history');
      expect(find.text('Quiz HISTORY_A'), findsOneWidget);
      expect(find.text('Quiz HISTORY_B'), findsNothing);

      // A new record appears while the detail route is in front of the list.
      await tap(tester, find.text('Quiz HISTORY_A'));
      expect(find.text('8/10 câu đúng'), findsOneWidget);
      await tester.runAsync(() async {
        await saveAttempt('HISTORY_B', 'second', 9, DateTime.utc(2026, 1, 2));
      });
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/history');
      expect(find.text('Quiz HISTORY_B'), findsOneWidget);

      // Desktop refresh is available without a pull gesture.
      await tester.runAsync(() async {
        await saveAttempt('HISTORY_C', 'third', 7, DateTime.utc(2026, 1, 3));
      });
      await tap(tester, find.byTooltip('Tải lại lịch sử Quiz'));
      expect(find.text('Quiz HISTORY_C'), findsOneWidget);
      expect(
        (await FlashcardProgressService().getAllQuizSessions()).length,
        3,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      UserScope.instance.selectForTesting(null);
      await tester.pump();
    });

    testWidgets('Quiz history distinguishes stale account and empty at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('history-owner-a-$width');
      await tester.runAsync(() async {
        await saveAttempt('PRIVATE_A', 'old', 8, DateTime.utc(2026, 1, 1));
      });
      final router = await openHistory(tester, width, '/profile/history');
      await tap(tester, find.text('Quiz PRIVATE_A'));
      expect(find.text('Điểm Quiz đã lưu: 80.0/100'), findsOneWidget);

      UserScope.instance.selectForTesting('history-owner-b-$width');
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Quiz PRIVATE_A', skipOffstage: false), findsNothing);
      expect(find.text('Điểm Quiz đã lưu: 80.0/100'), findsNothing);
      expect(find.text('Không tìm thấy kết quả'), findsNothing);
      expect(find.byTooltip('Tải lại lịch sử Quiz'), findsNothing);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Chưa có kết quả Quiz'), findsNothing);
      expect(find.text('Mở thư viện từ vựng'), findsNothing);
      expect(find.text('Quiz PRIVATE_A'), findsNothing);

      // Reopening the route under the new owner can show a genuine empty list.
      await tester.pumpWidget(const SizedBox.shrink());
      await openHistory(tester, width, '/profile/history');
      expect(find.text('Chưa có kết quả Quiz'), findsOneWidget);
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsNothing);
      expect(find.text('Quiz PRIVATE_A'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      UserScope.instance.selectForTesting(null);
      await tester.pump();
    });
  }

  testWidgets('Guest direct Quiz history is not an empty learner history',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    await openHistory(tester, 390, '/profile/history');
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(find.text('Chưa có kết quả Quiz'), findsNothing);
    expect(find.text('Mở thư viện từ vựng'), findsNothing);
    expect(find.byTooltip('Tải lại lịch sử Quiz'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
