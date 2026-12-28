import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'cloud_reading_screen_test.dart' show FixtureReadingService;

void main() {
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  for (final width in [320, 390]) {
    testWidgets('Learning → Reading keeps rapid navigation in range at $width',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width.toDouble(), width == 320 ? 640 : 844);
      addTearDown(t.view.reset);
      final service = FixtureReadingService();
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, state) => const LearningOverview()),
        GoRoute(
            path: '/reading',
            builder: (_, state) => CloudReadingScreen(archivedFixtureSizes: const {6, 15, 40}, service: service)),
      ]);
      addTearDown(router.dispose);
      await t.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!)));
      await t.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await Scrollable.ensureVisible(t.element(finder), alignment: 0.5);
        await t.pumpAndSettle();
        await t.tap(finder.hitTestable());
        await t.pumpAndSettle();
      }

      await t.enterText(find.byType(TextField), 'Reading');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await tap(find.text('Đọc hiểu'));
      await tap(find.byKey(const ValueKey('reading-original-entry')));
      expect(find.textContaining('Không phải đề IELTS'), findsOneWidget);
      await tap(find.byKey(const ValueKey('reading-original-questions')));
      final next = find.text('Câu tiếp');
      for (var i = 0; i < 4; i++) {
        await tap(next);
      }
      expect(find.textContaining('Câu 5/6'), findsOneWidget);
      Future<void> twice(Finder button) async {
        final point = t.getCenter(button.hitTestable());
        await t.tapAt(point);
        await t.tapAt(point);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await twice(next);
      expect(find.textContaining('Câu 6/6'), findsOneWidget);
      final previous = find.text('Câu trước');
      for (var i = 5; i > 0; i--) {
        await twice(previous);
        expect(find.textContaining('Câu $i/6'), findsOneWidget);
      }
      for (var i = 2; i <= 6; i++) {
        await twice(next);
        expect(find.textContaining('Câu $i/6'), findsOneWidget);
      }
      await twice(find.text('Nộp bài'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Còn 6 câu bỏ trống.'), findsOneWidget);
      await tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
      expect(find.text('Tổng kết bài đọc'), findsOneWidget);
      expect(find.text('Đúng 0/6 câu'), findsOneWidget);
      expect(find.textContaining('không quy đổi điểm IELTS'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('reading-original-entry')), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  }
}
