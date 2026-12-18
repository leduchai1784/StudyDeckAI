import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';

void main() {
  testWidgets('multiword Vietnamese search accepts accents and clears',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const LearningOverview()));
    for (final query in ['trinh do', 'TRÌNH ĐỘ', 'tu vung', 'từ vựng']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      expect(find.text('Từ vựng'), findsOneWidget);
      expect(find.text('Speaking'), findsNothing);
    }
    await tester.tap(find.byTooltip('Xóa tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.text('Speaking'), findsOneWidget);
    expect(find.text('IELTS'), findsOneWidget);
  });

  const routes = {
    'Từ vựng': '/learning/vocabulary',
    'Ngữ pháp': '/learning/grammar',
    'Chép chính tả': '/dictation',
    'Phân biệt âm IPA': '/listening/ipa',
    'Listening': '/listening',
    'Reading': '/reading',
    'Writing': '/writing',
    'Speaking': '/speaking',
    'Bộ thẻ cá nhân': '/personal-decks',
    'IELTS': '/learning/ielts',
  };
  for (final entry in routes.entries) {
    testWidgets('${entry.key} keeps its existing destination', (tester) async {
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const LearningOverview()),
        GoRoute(
            path: entry.value,
            builder: (_, __) => const Scaffold(body: Text('Destination'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      await tester.ensureVisible(find.text(entry.key));
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text('Destination'), findsOneWidget);
    });
  }

  const skills = ['Listening', 'Reading', 'Writing', 'Speaking'];
  for (final width in [320.0, 390.0]) {
    testWidgets('skill grid taps at $width', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const LearningOverview()),
        for (final name in skills)
          GoRoute(
              path: routes[name]!,
              builder: (_, __) => Scaffold(body: Text(routes[name]!))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      for (final name in skills) {
        await tester.ensureVisible(find.text(name));
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        expect(find.text(routes[name]!), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
      }
    });
  }
  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 800.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('layout $width scale $scale dark $dark', (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: const LearningOverview(),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Bộ thẻ cá nhân'));
          expect(tester.takeException(), isNull);
          final boxes = [
            for (final name in skills)
              tester.getRect(find.widgetWithText(InkWell, name))
          ];
          for (final i in [0, 2]) {
            expect(boxes[i].top, boxes[i + 1].top);
            expect(boxes[i].size, boxes[i + 1].size);
            expect(boxes[i].right, lessThan(boxes[i + 1].left));
            expect(boxes[i].height, greaterThanOrEqualTo(48));
          }
          expect(boxes[0].bottom, lessThan(boxes[2].top));
          expect(boxes[0].left, boxes[2].left);
          final ielts = tester.getRect(find.text('IELTS'));
          final vocabulary = tester.getRect(find.text('Từ vựng'));
          final grammar = tester.getRect(find.text('Ngữ pháp'));
          expect(ielts.bottom, lessThan(vocabulary.top));
          expect(ielts.bottom, lessThan(grammar.top));
          expect(grammar.top, greaterThan(vocabulary.bottom));
          expect(grammar.left, vocabulary.left);
        });
      }
    }
  }
}
