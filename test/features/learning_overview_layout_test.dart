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
          final ielts = tester.getRect(find.text('IELTS'));
          final vocabulary = tester.getRect(find.text('Từ vựng'));
          final grammar = tester.getRect(find.text('Ngữ pháp'));
          expect(ielts.bottom, lessThan(vocabulary.top));
          expect(ielts.bottom, lessThan(grammar.top));
          if (width == 390 && scale == 1) {
            expect(vocabulary.top, grammar.top);
          }
          if (width == 320 && scale == 2) {
            expect(grammar.top, greaterThan(vocabulary.bottom));
          }
        });
      }
    }
  }
}
