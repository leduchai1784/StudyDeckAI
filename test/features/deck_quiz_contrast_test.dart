import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

import 'catalog_fixture.dart';

const _meanings = {
  'Contrast alpha': 'Nghĩa alpha tổng hợp',
  'Contrast beta': 'Nghĩa beta tổng hợp',
};

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

/// The nearest option InkWell contains its own actual painted card.
void _checkOption(WidgetTester tester, String answer, Color background) {
  final label = find.text(answer);
  final ink = find.ancestor(of: label, matching: find.byType(InkWell)).first;
  final box = tester.widget<Container>(find.descendant(
      of: ink,
      matching: find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).border != null)));
  final fill = (box.decoration! as BoxDecoration).color!;
  final foreground = tester.widget<Text>(label).style!.color!;
  expect(fill, background);
  expect(_contrast(foreground, fill), greaterThanOrEqualTo(4.5));
}

void main() {
  useCatalogFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('quiz-contrast-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  for (final dark in [false, true]) {
    testWidgets('personal deck quiz readable options and result dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(dark ? 320 : 390, 844);
      addTearDown(tester.view.reset);
      // Launch a real owner-scoped private deck, not an arbitrary legacy
      // deck ID that can bypass the catalog resolver.
      final deck = await FlashcardProgressService().createCustomDeck(
          name: 'Contrast fixture');
      final lease = UserScope.instance.capture();
      final storage = UserScopedStorage();
      await storage.run(() async {
        await (await storage.open()).setString('studydeck_custom_flashcards_v1',
          jsonEncode([
            for (final (index, item) in _meanings.entries.indexed)
              {'id': 991101 + index, 'level': 'PERSONAL',
               'custom_deck_id': deck.id, 'title': item.key, 'viword': item.value},
          ]));
      });
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      final route = userRoutes.whereType<GoRoute>()
          .singleWhere((route) => route.path == '/deck-quiz');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (context, _) => Scaffold(
          body: FilledButton(
            onPressed: () => context.push('/deck-quiz', extra: {
              'deckId': deck.id, 'deckTitle': deck.name,
              'personalLease': lease,
            }),
            child: const Text('Open quiz'),
          ),
        )),
        route,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: theme, routerConfig: router));
      await tester.runAsync(() async {
        await tester.tap(find.text('Open quiz'));
        await tester.pump();
      });
      // JSON/catalog hydration can outlast a fixed real-time delay on a
      // busy CI runner. Give both the platform and widget zones a bounded
      // chance to complete; still require the real question to appear.
      for (var i = 0; i < 100 &&
          find.text('Câu 1 / 2').evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Câu 1 / 2'), findsOneWidget);
      await tester.pumpAndSettle();
      String currentWord() => _meanings.keys.singleWhere(
          (word) => find.text(word).evaluate().isNotEmpty);
      final first = currentWord();
      final correct = _meanings[first]!;
      // The private quiz has precisely these two currently saved meanings;
      // assert the other one is actually rendered, independent of ordering.
      final wrong = _meanings.values.singleWhere((value) => value != correct);
      expect(find.text(wrong), findsOneWidget);
      _checkOption(tester, correct, theme.colorScheme.surface);
      await tester.ensureVisible(find.text(wrong));
      await tester.tap(find.text(wrong));
      await tester.pump();
      final context = tester.element(find.text(correct));
      _checkOption(tester, correct, LearningArea.vocabulary.backgroundFor(context));
      _checkOption(tester, wrong, theme.colorScheme.errorContainer);
      // Private quiz uses its fixed FilledButton rather than the obsolete
      // public quiz ElevatedButton. Read the actual rendered Material and
      // inherited button-label foreground after its state transition.
      await tester.pumpAndSettle();
      final next = find.widgetWithText(FilledButton, 'Câu tiếp theo');
      final nextLabel = tester.element(find.text('Câu tiếp theo'));
      final fill = tester.widget<Material>(find.descendant(
          of: next, matching: find.byType(Material)).first).color!;
      final foreground = DefaultTextStyle.of(nextLabel).style.color!;
      expect(_contrast(foreground, fill), greaterThanOrEqualTo(4.5));
      await tester.tap(next);
      await tester.pump();
      expect(find.text('Câu 2 / 2'), findsOneWidget);
      final last = _meanings[currentWord()]!;
      await tester.ensureVisible(find.text(last));
      await tester.tap(find.text(last));
      await tester.pump();
      await tester.tap(find.text('Xem kết quả kiểm tra'));
      await tester.pumpAndSettle();
      expect(find.text('Điểm số / 100'), findsOneWidget);
      for (final metric in [
        ('personal-quiz-score', '50'),
        ('personal-quiz-correct', '1 / 2'),
        ('personal-quiz-wrong', '1'),
      ]) {
        final label = find.descendant(
            of: find.byKey(ValueKey(metric.$1)), matching: find.text(metric.$2));
        expect(label, findsOneWidget);
        final text = tester.widget<Text>(label);
        expect(_contrast(text.style!.color!, theme.colorScheme.surface),
            greaterThanOrEqualTo(4.5));
      }
      final results = await FlashcardProgressService().getQuizSessions(deck.id);
      expect(results, hasLength(1));
      expect(results.single.deckId, deck.id);
      expect(results.single.correctAnswers, 1);
      expect(results.single.totalQuestions, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
