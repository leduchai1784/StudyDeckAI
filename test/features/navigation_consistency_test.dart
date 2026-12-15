import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/app_back_button.dart';
import 'package:studydeck_ai/shared/widgets/app_icon_badge.dart';
import 'package:studydeck_ai/shared/widgets/selection_card.dart';

void main() {
  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('navigation and badges $dark scale $scale', (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var presses = 0;
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppBackButton(onPressed: () => presses++),
                              AppBackButton(
                                  enabled: false,
                                  onPressed: () => presses += 10),
                              const AppIconBadge(icon: Icons.school_outlined),
                              SelectionCard(
                                  title:
                                      'Một lựa chọn có nội dung dài để kiểm tra xuống dòng',
                                  icon: Icons.menu_book_outlined,
                                  iconLabel: '8.0',
                                  selected: true,
                                  onPressed: () {}),
                            ]))))));
        await tester.pumpAndSettle();
        final buttons = find.byType(AppBackButton);
        final backIcon = find.descendant(
            of: buttons.first, matching: find.byIcon(AppIcons.back));
        expect(tester.widget<Icon>(backIcon).size, 28);
        expect(tester.getSize(buttons.first).shortestSide,
            greaterThanOrEqualTo(48));
        await tester.tap(buttons.first);
        await tester.pumpAndSettle();
        expect(presses, 1);
        await tester.tap(buttons.last);
        expect(presses, 1);
        expect(find.byType(AppIconBadge), findsNWidgets(2));
        for (final badge in find.byType(AppIconBadge).evaluate()) {
          expect(
              tester.getSize(find.byWidget(badge.widget)), const Size(48, 48));
        }
        final container = tester.widget<Container>(find.descendant(
            of: find.byType(AppIconBadge).first,
            matching: find.byType(Container)));
        expect((container.decoration! as BoxDecoration).color,
            theme.colorScheme.primaryContainer);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('default back callback pops its current page', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                const Scaffold(body: AppBackButton()))),
                    child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppBackButton));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.byType(AppBackButton), findsNothing);
  });
}
