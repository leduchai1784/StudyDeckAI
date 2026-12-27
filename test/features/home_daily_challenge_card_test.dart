import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/widgets/home_daily_challenge_card.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Home challenge opens actual Reading and keeps the score local at $width',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final scope = UserScope.forTesting()..selectForTesting('challenge-a');
        addTearDown(scope.dispose);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: HomeDailyChallengeCard(scope: scope),
            ),
          ),
          builder: (_, child) => MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1),
            ),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();

        Future<void> tap(Finder finder) async {
          await tester.tap(finder.hitTestable());
          await tester.pumpAndSettle();
        }

        Future<void> tapInList(Finder finder) async {
          await tester.scrollUntilVisible(
            finder,
            160,
            scrollable: find
                .descendant(
                    of: find.byType(ListView), matching: find.byType(Scrollable))
                .first,
          );
          await tester.pumpAndSettle();
          await tap(finder);
        }

        expect(find.text('Thử thách hôm nay'), findsOneWidget);
        expect(find.text('Đọc · 6 câu'), findsOneWidget);
        expect(find.textContaining('Đã hoàn thành'), findsNothing);
        // The live Web exposed a nested inert button and its real child. The
        // production card must expose one labelled, tappable control only.
        final buttons = <SemanticsData>[];
        void collect(SemanticsNode node) {
          final data = node.getSemanticsData();
          if (data.flagsCollection.isButton) buttons.add(data);
          node.visitChildren((child) {
            collect(child);
            return true;
          });
        }
        collect(tester.binding.renderViews.single.owner!.semanticsOwner!
            .rootSemanticsNode!);
        expect(buttons, hasLength(1));
        expect(buttons.single.label, 'Bắt đầu');
        expect(buttons.single.hasAction(ui.SemanticsAction.tap), isTrue);
        await tester.tap(find.text('Bắt đầu'));
        await tester.tap(find.text('Bắt đầu'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(ReadingOriginalPracticeScreen), findsOneWidget);
        expect(find.text('A library for bicycles'), findsOneWidget);
        await tap(find.byKey(const ValueKey('reading-original-questions')));
        await tapInList(find.byKey(const ValueKey('reading-original-answer-0-1')));
        await tap(find.text('Câu tiếp'));
        await tapInList(find.byKey(const ValueKey('reading-original-answer-1-0')));
        for (var i = 0; i < 4; i++) {
          await tap(find.text('Câu tiếp'));
        }
        await tap(find.text('Nộp bài'));
        expect(find.text('Còn 4 câu bỏ trống.'), findsOneWidget);
        await tap(find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
        expect(find.text('Tổng kết bài đọc'), findsOneWidget);
        expect(find.text('Đúng 1/6 câu'), findsOneWidget);
        expect(find.text('Sai 1 • Bỏ trống 4'), findsOneWidget);
        expect(find.textContaining('không quy đổi điểm IELTS'), findsOneWidget);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
        if (width == 320) {
          // No cross-account draft or result survives a retained route.
          scope.selectForTesting('challenge-b');
          await tester.pumpAndSettle();
          expect(find.text('Đúng 1/6 câu'), findsNothing);
          expect(find.text('Luyện lại'), findsNothing);
          expect(find.textContaining('Tài khoản đã thay đổi'), findsOneWidget);
          scope.selectForTesting('challenge-a');
          await tester.pumpAndSettle();
          expect(find.textContaining('Tài khoản đã thay đổi'), findsOneWidget);
          await tap(find.byTooltip('Quay lại'));
        } else {
          await tapInList(find.text('Về Trang chủ'));
        }
        expect(find.text('Thử thách hôm nay'), findsOneWidget);
        expect(find.text('Bắt đầu'), findsOneWidget);
        expect(find.textContaining('Đã hoàn thành'), findsNothing);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        semantics.dispose();
      }
    });
  }
}
