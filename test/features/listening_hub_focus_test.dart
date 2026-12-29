import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _Catalog extends ListeningService {
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async =>
      const [
        ListeningTest(
          id: 'cam17_test1', title: 'Cambridge 17 Test 1', subtitle: '',
          bookSeries: 17, bandTarget: '', durationMinutes: 30,
          declaredTotalQuestions: 40, sections: [],
        ),
        ListeningTest(
          id: 'cam15_test1', title: 'Cambridge 15 Test 1', subtitle: '',
          bookSeries: 15, bandTarget: '', durationMinutes: 30,
          declaredTotalQuestions: 40, sections: [],
        ),
      ];

  @override
  Future<Map<String, List<int>>> fetchCatalogParts(List<String> ids) async =>
      {for (final id in ids) id: [1, 2, 3, 4]};
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Listening book keeps query without restoring IME $width/$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        ListeningService.overrideForTesting = _Catalog();
        addTearDown(() => ListeningService.overrideForTesting = null);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const ListeningHubScreen(),
        ));
        await tester.pumpAndSettle();
        final search = find.byKey(const ValueKey('listening-book-search'));
        await tester.enterText(search, 'Cam 17');
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        final focus = tester.widget<EditableText>(find.byType(EditableText))
            .focusNode;
        expect(focus.hasFocus, isTrue);
        expect(find.text('Cambridge IELTS 15'), findsNothing);
        final tile = find.byKey(const ValueKey('listening-book-17'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(CambridgeTestsListScreen), findsOneWidget);
        expect(find.text('Test 1'), findsOneWidget);
        expect(focus.hasFocus, isFalse);
        expect(focus.canRequestFocus, isFalse,
            reason: 'covered search must not reclaim the platform IME');
        expect(tester.testTextInput.isVisible, isFalse);

        // Platform Back just as on Android; never hide test keyboard manually.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ListeningHubScreen), findsOneWidget);
        expect(tester.widget<TextField>(search).controller!.text, 'Cam 17');
        expect(find.text('Cambridge IELTS 15'), findsNothing);
        expect(focus.canRequestFocus, isTrue);
        expect(focus.hasFocus, isFalse);
        expect(tester.testTextInput.isVisible, isFalse);

        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
