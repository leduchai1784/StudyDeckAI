import '../support/open_profile_more.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/profile/screens/study_history_screen.dart';
import 'package:studydeck_ai/features/profile/widgets/study_calendar.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://activity-days-fixture.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-fixture-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {},
        'user_metadata': {},
      },
    }));
    expect(UserScope.instance.owner, owner);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Home, Profile and history agree on measured study days at $width',
        (tester) async {
      final current = DateTime.now();
      String day(int offset) => StudyCalendarDates.key(
          DateTime(current.year, current.month, current.day + offset));
      await tester.runAsync(() async {
        await signIn('activity-days-$width');
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('user_name', 'Fixture learner');
          // An existing completion/review day remains valid and is deduplicated.
          await prefs.setStringList('studydeck_active_dates_v1',
              [day(-2), day(-2), '2026-02-30', day(1)]);
          // Only positive integer duration on an actual non-future day counts.
          await prefs.setInt('studydeck_active_study_ms_v1_${day(-3)}', 0);
          await prefs.setInt('studydeck_active_study_ms_v1_${day(-4)}', -5000);
          await prefs.setString('studydeck_active_study_ms_v1_${day(-5)}', '1000');
          await prefs.setInt('studydeck_active_study_ms_v1_2026-02-30', 1000);
        });
        await StudyTimeLedger().add({
          day(0): const Duration(minutes: 30).inMilliseconds,
          day(-1): const Duration(seconds: 1).inMilliseconds,
          day(-2): 23,
          day(1): 1000,
        });
        await RoadmapPreferencesService().save(minutes: 30, skills: {});
        // A valid resumable checkpoint keeps unrelated recommendation lookup
        // out of this test. It is not a completion or a reviewed card.
        await FlashcardProgressService().saveDeckProgress(UserDeckProgress(
            deckId: 'A1', totalCards: 2, status: DeckStatus.inProgress,
            lastStudiedAt: current, contentWordIds: [1001, 1002]));
      });
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5)),
              child: child!)));
      await tester.pumpAndSettle();
      HomeSnapshot home() =>
          tester.widget<HomeFoundation>(find.byType(HomeFoundation)).data;
      expect(home().roadmap.studyTime.label, '30/30 phút');
      expect(home().roadmap.completedLessons, 0);
      expect(home().streak, 3);
      final prefs = await SharedPreferences.getInstance();
      final scopeKey = UserScopedStorage().namespace!;
      final original = prefs.getString(scopeKey);

      router.go('/learning');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/learning');
      router.go('/profile');
      await tester.pumpAndSettle();
      final profile =
          tester.widget<ProfileFoundation>(find.byType(ProfileFoundation)).data;
      expect(profile.studyTime.label, '30/30 phút');
      expect(profile.streak, 3);
      expect(profile.activityDays, 3);
      expect(profile.studyDates, {day(0), day(-1), day(-2)});

      await openProfileMore(tester);
      final entry = find.widgetWithText(ListTile, 'Lịch sử ngày học');
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/study-history');
      expect(find.byType(StudyHistoryScreen), findsOneWidget);
      expect(find.text('3 ngày đã lưu'), findsOneWidget);
      for (final offset in [0, -1, -2]) {
        expect(find.byKey(ValueKey('study-history-${day(offset)}')), findsOneWidget);
      }
      for (final offset in [1, -3, -4, -5]) {
        expect(find.byKey(ValueKey('study-history-${day(offset)}')), findsNothing);
      }
      router.pop();
      await tester.pumpAndSettle();
      router.go('/');
      await tester.pumpAndSettle();
      expect(home().streak, 3);
      expect(home().roadmap.studyTime.label, '30/30 phút');
      expect(prefs.getString(scopeKey), original);
      expect(tester.takeException(), isNull);
    });
  }
}
