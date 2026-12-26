import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void _expectFields(WidgetTester tester, Finder fields, Color outside) {
  final widgets = tester.widgetList<TextField>(fields).toList();
  expect(widgets, isNotEmpty);
  for (final widget in widgets) {
    final decoration = widget.decoration!;
    final fill = decoration.fillColor!;
    for (final inputBorder in [decoration.enabledBorder, decoration.focusedBorder]) {
      final border = inputBorder!.borderSide.color;
      final actual = Color.alphaBlend(border, fill);
      expect(_ratio(actual, fill), greaterThanOrEqualTo(3));
      expect(_ratio(actual, outside), greaterThanOrEqualTo(3));
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('form-contrast-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('deck and add-word input boundary contrast dark=$dark width=$width',
          (tester) async {
        final service = FlashcardProgressService();
        await service.saveCustomDecks([
          UserCustomDeck(id: 'fixture', name: 'Form fixture',
              createdAt: DateTime.utc(2026)),
        ]);
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final router = GoRouter(
            initialLocation: '/personal-decks',
            routes: userRoutes.whereType<GoRoute>()
                .where((r) => ['/personal-decks', '/create-flashcard'].contains(r.path))
                .toList());
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: theme, routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final menu = find.byType(PopupMenuButton<String>).first;
        await tester.ensureVisible(menu);
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đổi tên & mô tả'));
        await tester.pumpAndSettle();
        final sheetFields = find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(TextField));
        expect(sheetFields, findsNWidgets(2));
        _expectFields(tester, sheetFields, theme.colorScheme.surface);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        final add = find.text('Thêm từ vựng');
        await tester.ensureVisible(add);
        await tester.tap(add);
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        _expectFields(tester, fields, theme.scaffoldBackgroundColor);
        final selectDeck = tester.widget<Container>(find.byWidgetPredicate((widget) =>
            widget is Container && widget.child is DropdownButtonHideUnderline));
        final box = selectDeck.decoration! as BoxDecoration;
        final border = (box.border! as Border).top.color;
        expect(_ratio(border, box.color!), greaterThanOrEqualTo(3));
        expect(_ratio(border, theme.scaffoldBackgroundColor), greaterThanOrEqualTo(3));

        final quickCreate = find.text('+ Tạo Deck mới');
        await tester.ensureVisible(quickCreate);
        await tester.tap(quickCreate);
        await tester.pumpAndSettle();
        final dialog = find.byType(AlertDialog);
        expect(dialog, findsOneWidget);
        final dialogFields = find.descendant(
            of: dialog, matching: find.byType(TextField));
        expect(dialogFields, findsOneWidget);
        _expectFields(tester, dialogFields, theme.colorScheme.surface);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect((await service.getCustomDecks()).single.name, 'Form fixture');
        expect(await service.getCustomWords(), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
