import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('catalog-study-fixture');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'getEngines') return ['com.google.android.tts'];
      if (call.method == 'getDefaultEngine') return 'com.google.android.tts';
      return 1;
    });
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final deck in ['A1', 'IELTS_ENVIRONMENT']) {
    testWidgets(
        '$deck opens existing flip cards with selected words and resumes',
        (tester) async {
      await tester.runAsync(() => FlashcardProgressService().saveDeckProgress(
          UserDeckProgress(
              deckId: deck,
              totalCards: 2,
              completedCards: 1,
              status: DeckStatus.inProgress,
              lastStudiedIndex: 1)));
      final topic = <String, dynamic>{
        'id': deck,
        'title': deck == 'A1' ? 'CEFR A1' : 'Environment',
        'catalog_preview': false,
        'catalog_owner_approved': true,
        'words': [
          for (var i = 0; i < 2; i++)
            {
              'id': 100 + i,
              'title': 'fixture-card-$i',
              'viword': 'nghĩa thẻ $i',
              'description': 'Definition $i',
              'part_of_speech': 'noun',
              'transcription': '/test/',
              'example': 'Example $i',
              'review_status': 'approved',
              'level': deck,
            }
        ],
      };
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => IeltsTopicScreen(topic: topic)),
        userRoutes
            .whereType<GoRoute>()
            .singleWhere((route) => route.path == '/flashcard-review'),
      ]);
      await tester.pumpWidget(
          MaterialApp.router(routerConfig: router, theme: AppTheme.lightTheme));
      await tester.pumpAndSettle();
      expect(find.text('Học bộ thẻ'), findsOneWidget);
      await tester.tap(find.text('Học bộ thẻ'));
      await tester.pumpAndSettle();
      final screen = tester
          .widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
      expect(screen.level, deck);
      expect(find.byTooltip(topic['title'] as String), findsOneWidget);
      expect(find.textContaining('Từ vựng - '), findsNothing);
      expect(screen.customWords!.map((w) => w.id), [100, 101]);
      expect(screen.startIndex, 1);
      expect(find.byType(FlashcardStudyCard), findsOneWidget);
      expect(find.text('fixture-card-1'), findsOneWidget);
      await tester.tap(find.byType(FlashcardStudyCard));
      await tester.pumpAndSettle();
      expect(find.text('nghĩa thẻ 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Học bộ thẻ'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      router.dispose();
    });
  }
}
