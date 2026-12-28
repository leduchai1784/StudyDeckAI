import '../support/open_profile_more.dart';
import 'package:studydeck_ai/features/flashcard/screens/personal_decks_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/features/profile/screens/favorite_words_screen.dart';
import 'package:studydeck_ai/features/profile/screens/quiz_history_screen.dart';
import 'package:studydeck_ai/features/profile/screens/audio_settings_screen.dart';
import 'package:studydeck_ai/features/profile/screens/help_screen.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/documents/screens/document_list_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

final word = EduWord(
    id: 7,
    title: 'Fixture word',
    viword: 'Nghĩa thử nghiệm',
    description: '',
    videscription: '',
    transcription: '',
    example: '',
    level: 'A1');
void main() {
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'https://navigation.invalid',
        publishableKey: 'fixture',
        httpClient: MockClient((_) async => http.Response('[]', 200)));
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('navigation-a');
  });
  Future<void> mount(WidgetTester tester, Widget screen) async {
    await tester
        .pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: screen));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Favorite words opens saved data, removes only explicit selection and clears on switch',
      (tester) async {
    final progress = FlashcardProgressService();
    await progress.toggleFavoriteWordId(7);
    await progress.toggleFavoriteWordId(8);
    await progress.toggleFavoriteWordId(99);
    await mount(
        tester,
        FavoriteWordsScreen(
            loadCatalog: () async => [
                  {
                    'id': 'approved-fixture',
                    'words': [
                      {...word.toJson(), 'review_status': 'approved'},
                    ],
                  },
                  {
                    // A pending sibling in one topic now locks that topic.
                    // Keep this fixture's independently approved word in
                    // a separate topic to exercise the explicit unstar flow.
                    'id': 'pending-fixture',
                    'words': [
                      {
                        ...word.toJson(),
                        'id': 8,
                        'title': 'Pending fixture word',
                        'review_status': 'pending_review'
                      },
                    ],
                  }
                ]));
    expect(find.text('Fixture word'), findsOneWidget);
    expect(find.text('Pending fixture word'), findsNothing);
    expect(find.textContaining('2 từ đã lưu chưa xác nhận'), findsOneWidget);
    await tester.tap(find.byTooltip('Bỏ yêu thích Fixture word'));
    await tester.pumpAndSettle();
    expect(await progress.getFavoriteWordIds(), {8, 99});
    expect(find.text('Fixture word'), findsNothing);
  });
  testWidgets('Removing the last favorite while searching restores the library link',
      (tester) async {
    await FlashcardProgressService().toggleFavoriteWordId(word.id);
    await mount(
        tester,
        FavoriteWordsScreen(
            loadCatalog: () async => [
                  {
                    'words': [word.toJson()]
                  }
                ]));
    await tester.enterText(find.byType(TextField), 'Fixture');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Bỏ yêu thích Fixture word'));
    await tester.tap(find.byTooltip('Bỏ yêu thích Fixture word'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Không tìm thấy từ'), findsNothing);
    expect(find.text('Mở thư viện từ vựng'), findsOneWidget);
  });
  testWidgets('Late favorite catalog reply cannot display A data after B login',
      (tester) async {
    await FlashcardProgressService().toggleFavoriteWordId(7);
    final gate = Completer<List<Map<String, dynamic>>>();
    await tester.pumpWidget(
        MaterialApp(home: FavoriteWordsScreen(loadCatalog: () => gate.future)));
    await tester.pump();
    UserScope.instance.selectForTesting('navigation-b');
    gate.complete([
      {
        'words': [word.toJson()]
      }
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Fixture word'), findsNothing);
  });
  testWidgets(
      'Quiz detail refetches actual account record and rejects missing or other-owner identity',
      (tester) async {
    await FlashcardProgressService().recordQuizResult(QuizSession(
        id: 's',
        deckId: 'B2',
        totalQuestions: 10,
        correctAnswers: 7,
        score: 70,
        completedAt: DateTime.utc(2026, 12, 15)));
    await mount(tester, const QuizHistoryScreen(deckId: 'B2', sessionId: 's'));
    expect(find.text('7/10 câu đúng'), findsOneWidget);
    expect(find.textContaining('Chưa có bản lưu từng câu'), findsOneWidget);
    UserScope.instance.selectForTesting('navigation-b');
    await tester.pumpAndSettle();
    expect(find.text('7/10 câu đúng'), findsNothing);
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(find.text('Không tìm thấy kết quả'), findsNothing);
  });
  testWidgets(
      'Profile favorite and history rows and settings audio/help have real destinations',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
              body: SingleChildScrollView(
                  child: ProfileFoundation(
                      data: ProfileSnapshot(
                          user: UserProfileModel(name: 'Fixture'),
                          targetBand: 6.5,
                          streak: 0,
                          favoriteCount: 0,
                          activityDays: 0,
                          completedDecks: 0,
                          history: const []))))),
      GoRoute(
          path: '/personal-decks',
          builder: (_, __) => const PersonalDecksScreen()),
      GoRoute(
          path: '/profile/favorites',
          builder: (_, __) => const FavoriteWordsScreen()),
      GoRoute(
          path: '/profile/history',
          builder: (_, __) => const QuizHistoryScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(
          path: '/settings/audio',
          builder: (_, __) => const AudioSettingsScreen()),
      GoRoute(path: '/settings/help', builder: (_, __) => const HelpScreen()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
            theme: AppTheme.lightTheme, routerConfig: router)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bộ thẻ cá nhân'));
    await tester.tap(find.text('Bộ thẻ cá nhân'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/personal-decks');
    final legacy = find.byKey(const ValueKey('personal-decks-legacy-saved'));
    await tester.ensureVisible(legacy);
    await tester.tap(legacy);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/profile/favorites');
    expect(find.byType(FavoriteWordsScreen), findsOneWidget);
    expect(find.text('0 từ đã lưu'), findsOneWidget);
    expect(find.text('Trên thiết bị này'), findsOneWidget);
    expect(find.text('Mở thư viện từ vựng'), findsOneWidget);
    router.go('/');
    await tester.pumpAndSettle();
    await openProfileMore(tester);
    await tester.ensureVisible(find.text('Xem tất cả kết quả Quiz'));
    await tester.tap(find.text('Xem tất cả kết quả Quiz'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có kết quả Quiz'), findsOneWidget);
    router.go('/settings');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Âm thanh học tập'));
    await tester.tap(find.text('Âm thanh học tập'));
    await tester.pumpAndSettle();
    expect(find.text('Giọng đọc của bạn'), findsOneWidget);
    router.go('/settings');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Trợ giúp & góp ý'));
    await tester.tap(find.text('Trợ giúp & góp ý'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn cần hỗ trợ gì?'), findsOneWidget);
  });
  testWidgets('Speaking AI tile opens existing honest capability screen',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SpeakingHubScreen()),
      GoRoute(
          path: '/ai/tools/speaking',
          builder: (_, __) => const AiToolDetailScreen(tool: AiTool.speaking)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chấm Speaking AI'));
    await tester.tap(find.text('Chấm Speaking AI'));
    await tester.pumpAndSettle();
    expect(find.text('Luyện tập hiện có'), findsOneWidget);
    expect(
        find.textContaining(
            'Chấm điểm và phản hồi bài nói bằng AI chưa khả dụng'),
        findsOneWidget);
  });
  testWidgets('Audio choices use existing shared preference settings',
      (tester) async {
    await mount(tester, const AudioSettingsScreen());
    await tester.tap(find.widgetWithText(ChoiceChip, 'Giọng Anh (UK)'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('studydeck_tts_voice_v1'), 'uk');
    final before = tester.widget<Switch>(find.byType(Switch)).value;
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(prefs.getBool('studydeck_tts_autoplay_v1'), !before);
  });

  for (final dark in [false, true]) {
    for (final entry in <String, Widget>{
      'favorites': FavoriteWordsScreen(loadCatalog: () async => []),
      'history': const QuizHistoryScreen(),
      'help': const HelpScreen(),
      'audio': const AudioSettingsScreen(),
      'documents': const DocumentListScreen()
    }.entries) {
      testWidgets('${entry.key} fits 320dp 2x dark=$dark', (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!),
            home: entry.value));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
