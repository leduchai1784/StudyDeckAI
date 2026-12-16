import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('roadmap-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  testWidgets('Profile entry opens real roadmap route and returns to Profile',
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
                    history: const []),
              )))),
      userRoutes
          .whereType<GoRoute>()
          .singleWhere((route) => route.path == '/profile/roadmap'),
    ]);
    await tester.pumpWidget(
        MaterialApp.router(routerConfig: router, theme: AppTheme.lightTheme));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lộ trình & học liệu'));
    await tester.tap(find.text('Lộ trình & học liệu'));
    await tester.pumpAndSettle();
    expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileFoundation), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  testWidgets('Saved counts are real and cleared when account changes',
      (tester) async {
    final service = FlashcardProgressService();
    await service.toggleFavoriteWordId(7);
    await service.toggleFavoriteWordId(8);
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'fixture', totalCards: 5, status: DeckStatus.completed));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const MaterialRoadmapScreen()));
    await tester.pumpAndSettle();
    expect(find.text('2 từ đã lưu'), findsOneWidget);
    expect(
        find.text('1 bộ thẻ đã hoàn tất trên thiết bị này.'), findsOneWidget);
    UserScope.instance.selectForTesting('roadmap-b');
    await tester.pumpAndSettle();
    expect(find.text('2 từ đã lưu'), findsNothing);
    expect(find.text('1 bộ thẻ đã hoàn tất trên thiết bị này.'), findsNothing);
  });

  testWidgets(
      'Material link opens destination and refreshes saved counts on Back',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const MaterialRoadmapScreen()),
      GoRoute(
          path: '/learning/vocabulary',
          builder: (_, __) => const Scaffold(body: Text('CEFR destination'))),
    ]);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khám phá từ vựng CEFR'));
    await tester.pumpAndSettle();
    expect(find.text('CEFR destination'), findsOneWidget);
    await FlashcardProgressService().toggleFavoriteWordId(9);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('1 từ đã lưu'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets('Full page fits 320dp and 2x text dark=$dark', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (_, child) => MediaQuery(
              data: const MediaQueryData(
                  size: Size(320, 640), textScaler: TextScaler.linear(2)),
              child: child!),
          home: const MaterialRoadmapScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Speaking'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('0 từ đã lưu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
