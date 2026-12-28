import '../support/open_profile_more.dart';
import 'dart:async';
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
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((_) async {
        requests++;
        return http.Response('{}', 503);
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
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
      }),
    );
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString(
          'user_name', 'Người học có tên hiển thị dài để kiểm tra bố cục');
    });
  }

  const deck = 'IELTS_VOCABULARY_EDUCATION_REVIEW';
  const key = 'studydeck_quiz_results_v1_$deck';
  const warning = 'Chưa đọc được lịch sử Quiz. Mở lịch sử để thử lại.';
  for (final width in [320.0, 390.0]) {
    testWidgets('Profile reflects recovered Quiz history at $width', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await signIn('learner-$width');
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString(key, 'invalid');
        });
      });
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/ai', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(width == 320 ? 2 : 1)),
            child: child!,
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.byIcon(Icons.person_outline));
      await openProfileMore(tester);
      expect(find.text(warning), findsOneWidget);
      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Thử lại'), findsOneWidget);
      // Simulate a transient read failure resolving before the next attempt.
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setString(key, '[]');
      });
      await FlashcardProgressService().recordQuizResult(
        QuizSession(
          id: 'attempt',
          deckId: deck,
          totalQuestions: 10,
          correctAnswers: 8,
          score: 80,
          completedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await tap(find.text('Thử lại'));
      await tap(find.text('Quiz $deck'));
      expect(find.text('8/10 câu đúng'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      await tap(find.byTooltip('Quay lại'));
      expect(router.state.uri.path, '/profile');
      await openProfileMore(tester);
      expect(find.text(warning), findsNothing);
      expect(find.text('8/10'), findsOneWidget);

      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Quiz $deck'), findsOneWidget);
      await tester.runAsync(() => signIn('new-$width'));
      await tester.pumpAndSettle();
      expect(find.text('Quiz $deck'), findsNothing);
      // Remount the authenticated shell, as on a new login.
      await tester.pumpWidget(const SizedBox.shrink());
      final fresh = GoRouter(initialLocation: '/ai', routes: userRoutes);
      addTearDown(fresh.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: fresh));
      await tap(find.byIcon(Icons.person_outline));
      await openProfileMore(tester);
      expect(find.text('Chưa có kết quả luyện Quiz.'), findsOneWidget);
      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Chưa có kết quả Quiz'), findsOneWidget);
      expect(find.text('Quiz $deck'), findsNothing);
      await tap(find.byTooltip('Quay lại'));
      expect(fresh.state.uri.path, '/profile');
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile refreshes exact completed deck count on return at $width',
        (tester) async {
      await tester.runAsync(() async {
        await signIn('profile-personal-$width');
        final progress = FlashcardProgressService();
        await progress.recordDeckCompletion('A1', 10);
        await progress.saveCustomDecks([
          for (final id in ['personal-a', 'personal-b'])
            UserCustomDeck(id: id, name: id, createdAt: DateTime.utc(2026))
        ]);
        final storage = UserScopedStorage();
        await storage.run(() async {
          await (await storage.open()).setString(
            'studydeck_custom_flashcards_v1',
            jsonEncode([
              for (final (deck, id) in [
                ('personal-a', 101),
                ('personal-b', 201),
              ])
                {
                  'id': id,
                  'custom_deck_id': deck,
                  'level': 'PERSONAL',
                  'title': 'Card $id',
                  'viword': 'fixture',
                },
            ]),
          );
        });
      });
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      int? count() =>
          tester.widget<ProfileFoundation>(find.byType(ProfileFoundation))
              .data.completedDecks;
      Future<void> openDecks() async {
        final link = find.text('Bộ thẻ cá nhân');
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/personal-decks');
      }
      Future<void> back() async {
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');
      }

      expect(count(), 1);
      await openDecks();
      final progress = FlashcardProgressService();
      // Use the real answer persistence path while the child route is open.
      for (final deck in ['personal-a', 'personal-b']) {
        final word = (await progress.getWordsForCustomDeck(deck)).single;
        await progress.recordStudyResponse(
            word: word,
            deckId: 'PERSONAL',
            totalCards: 1,
            cardIndex: 0,
            isMastered: true,
            studyMode: true,
            personalWordIds: {word.id},
            completesSession: true);
      }
      await back();
      expect(count(), 3);
      await openDecks();
      await progress.deleteCustomDeck('personal-b');
      await back();
      expect(count(), 2);
    });
  }

  testWidgets('Unset IELTS target is not an automatic 6.5; set, dismiss, '
      'clear and switch accounts', (tester) async {
    await tester.runAsync(() => signIn('target-owner-a'));
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final service = FlashcardProgressService();
    final edit = find.byTooltip('Chỉnh sửa mục tiêu');
    expect(await service.getSavedTargetBand(), isNull);
    expect(await service.getTargetBand(), 6.5); // Legacy consumer unchanged.
    expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
    expect(find.text('Band 6.5'), findsNothing);

    await tap(edit);
    await tap(find.widgetWithText(ChoiceChip, '15 phút'));
    await tap(find.widgetWithText(FilterChip, 'Ngữ pháp'));
    await tap(find.widgetWithText(FilterChip, 'Đọc'));
    await tap(find.widgetWithText(ChoiceChip, 'Band 5.5'));
    // Selection is only a draft until explicit save.
    expect(await service.getSavedTargetBand(), isNull);
    await tap(find.text('Lưu mục tiêu'));
    expect(await service.getSavedTargetBand(), 5.5);
    expect(find.text('Band 5.5'), findsOneWidget);
    expect(find.text('15 phút/ngày'), findsOneWidget);
    final saved = await RoadmapPreferencesService().load();
    expect(saved.minutes, 15);
    expect(saved.savedSkills, {'grammar', 'reading'});

    await tap(edit);
    await tap(find.widgetWithText(ChoiceChip, '30 phút'));
    await tap(find.widgetWithText(ChoiceChip, 'Band 6.0'));
    // Dismissing an edited draft is not a save or a clear command.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bỏ mục tiêu IELTS'), findsNothing);
    expect(await service.getSavedTargetBand(), 5.5);
    expect((await RoadmapPreferencesService().load()).minutes, 15);

    await tap(edit);
    await tap(find.text('Bỏ mục tiêu IELTS'));
    await tap(find.text('Lưu mục tiêu'));
    expect(await service.getSavedTargetBand(), isNull);
    expect(await service.getTargetBand(), 6.5);
    expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
    expect(find.text('15 phút/ngày'), findsOneWidget);

    await tap(edit);
    await tap(find.widgetWithText(ChoiceChip, 'Band 7.0'));
    await tap(find.text('Lưu mục tiêu'));
    expect(await service.getSavedTargetBand(), 7.0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => signIn('target-owner-b'));
    final other = GoRouter(initialLocation: '/profile', routes: userRoutes);
    addTearDown(other.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: other));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
    expect(find.text('Band 7.0'), findsNothing);
    expect(await FlashcardProgressService().getSavedTargetBand(), isNull);
    await expectLater(service.getSavedTargetBand(),
        throwsA(isA<UserScopeException>()));
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile hides stale account data and open sheet at $width',
        (tester) async {
      const oldName = 'Riêng tư A';
      const oldEmail = 'private-a@example.invalid';
      final now = DateTime.now();
      final previous = DateTime(now.year, now.month - 1, 11);
      final oldDate = previous.toIso8601String().split('T').first;
      const privateDeck = 'PRIVATE_DECK_A';
      await tester.runAsync(() async {
        await signIn('profile-scope-a-$width');
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('user_name', oldName);
          await prefs.setString('user_email', oldEmail);
        });
        final service = FlashcardProgressService();
        await service.setTargetBand(7.0);
        await service.recordQuizResult(QuizSession(
          id: 'private-attempt',
          deckId: privateDeck,
          totalQuestions: 10,
          correctAnswers: 8,
          score: 80,
          completedAt: DateTime.utc(2026, 11, 11),
        ));
        await storage.run(() async {
          await (await storage.open()).setStringList(
              'studydeck_active_dates_v1', [oldDate]);
        });
      });

      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text(oldName), findsOneWidget);
      expect(find.text(oldEmail), findsOneWidget);
      expect(find.text('Band 7.0'), findsOneWidget);
      await openProfileMore(tester);
      final privateSummary = find.text('Quiz $privateDeck');
      expect(privateSummary, findsOneWidget);

      // Leave a modal from the previous profile open across an account change.
      final trigger = width == 320
          ? find.byTooltip('Chỉnh sửa mục tiêu')
          : find.byTooltip('Xem lịch học');
      await tester.ensureVisible(trigger);
      await tester.pumpAndSettle();
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      if (width == 390) {
        await tester.tap(find.byTooltip('Tháng trước'));
        await tester.pumpAndSettle();
      }
      final privateSheetData = find.descendant(
        of: find.byType(BottomSheet),
        matching:
            width == 320
                ? find.text('Bỏ mục tiêu IELTS')
                : find.descendant(
                    of: find.byKey(ValueKey('study-day-$oldDate')),
                    matching: find.byIcon(Icons.local_fire_department_outlined),
                  ),
      );
      expect(privateSheetData, findsOneWidget);

      await tester.runAsync(() => signIn('profile-scope-b-$width'));
      await tester.pumpAndSettle();
      if (width == 320) {
        // Shared goal sheet closes itself on stale lease.
        expect(find.byType(BottomSheet), findsNothing);
      } else {
        expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
      }
      expect(privateSheetData, findsNothing);
      expect(find.byType(ProfileFoundation, skipOffstage: false), findsNothing);
      expect(find.text(oldEmail, skipOffstage: false), findsNothing);
      expect(find.text(oldDate, skipOffstage: false), findsNothing);
      expect(find.text('Quiz $privateDeck', skipOffstage: false), findsNothing);

      if (width == 390) {
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();
      }
      expect(router.state.uri.path, '/profile');
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Band 7.0'), findsNothing);
      expect(find.text(oldName), findsNothing);
      expect(await FlashcardProgressService().getSavedTargetBand(), isNull);
      expect(tester.takeException(), isNull);

      // Re-entering the authenticated shell loads the new owner's own profile.
      await tester.pumpWidget(const SizedBox.shrink());
      final fresh = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(fresh.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: fresh));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileFoundation), findsOneWidget);
      expect(find.text('Chưa đặt mục tiêu'), findsOneWidget);
      expect(find.text(oldEmail), findsNothing);
      expect(find.text('Quiz $privateDeck'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile verifies deck count and retries only tile at $width',
        (tester) async {
      const progressKey = 'studydeck_deck_progress_v1_A1';
      const scoreDeck = 'IELTS_VOCABULARY_EDUCATION_REVIEW';
      await tester.runAsync(() async {
        await signIn('verified-decks-$width');
        await FlashcardProgressService().setTargetBand(7.0);
        await FlashcardProgressService().recordQuizResult(QuizSession(
          id: 'verified-deck-quiz',
          deckId: scoreDeck,
          totalQuestions: 10,
          correctAnswers: 8,
          score: 80,
          completedAt: DateTime.utc(2026),
        ));
      });
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 2 : 1.25)),
                child: child!,
              )));
      await tester.pumpAndSettle();

      await openProfileMore(tester);
      Finder tileText(String value) => find.descendant(
          of: find.ancestor(
              of: find.text('Bộ thẻ hoàn tất'), matching: find.byType(Card)).first,
          matching: find.text(value));
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      void verifyOtherStats() {
        expect(find.byType(ProfileFoundation), findsOneWidget);
        expect(find.text('Bộ thẻ cá nhân'), findsOneWidget);
        expect(find.text('Tuần này'), findsOneWidget);
        expect(find.text('Band 7.0'), findsOneWidget);
        expect(find.text('Quiz $scoreDeck'), findsOneWidget);
      }

      expect(tileText('0'), findsOneWidget);
      expect(tileText('Thử lại'), findsNothing);
      verifyOtherStats();
      final service = FlashcardProgressService();
      final storage = UserScopedStorage();

      Future<void> openDecks() async {
        await tap(find.text('Bộ thẻ cá nhân'));
        expect(router.state.uri.path, '/personal-decks');
      }
      Future<void> back() async {
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');
        await openProfileMore(tester);
      }

      await openDecks();
      await service.recordDeckCompletion('A1', 2);
      await service.recordDeckCompletion('B1', 3);
      final raw = await storage.run(() async =>
          (await storage.open()).getString(progressKey)!);
      await back();
      expect(tileText('2'), findsOneWidget);

      Future<void> corrupt() async {
        await storage.run(() async {
          final prefs = await storage.open();
          if (width == 320) {
            await prefs.setString(progressKey, 'broken');
          } else {
            await prefs.remove(progressKey);
          }
        });
      }

      Future<void> repair() => storage.run(() async {
            await (await storage.open()).setString(progressKey, raw);
          });

      await openDecks();
      await corrupt();
      await back();
      expect(tileText('Chưa đọc được'), findsOneWidget);
      expect(tileText('0'), findsNothing);
      expect(tileText('1'), findsNothing);
      expect(tileText('2'), findsNothing);
      verifyOtherStats();

      // Retrying this tile alone re-reads the exact local source. It should not
      // refresh the profile, history, or issue more account network requests.
      await repair();
      final beforeRetry = requests;
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(storage.namespace!);
      await tap(tileText('Thử lại'));
      expect(tileText('2'), findsOneWidget);
      expect(tileText('Chưa đọc được'), findsNothing);
      expect(requests, beforeRetry);
      expect(prefs.getString(storage.namespace!), saved);
      verifyOtherStats();

      await openDecks();
      await corrupt();
      await back();
      expect(tileText('Chưa đọc được'), findsOneWidget);
      await repair();

      // Block the real scoped read so the retry is still pending when the
      // owner changes. Keep other verified profile fields visible until then.
      final entered = Completer<void>();
      final gate = Completer<void>();
      final pending = storage.run(() async {
        entered.complete();
        await gate.future;
      });
      final rejected = expectLater(pending, throwsA(isA<UserScopeException>()));
      await entered.future;
      try {
        await tester.ensureVisible(tileText('Thử lại'));
        await tester.pumpAndSettle();
        await tester.tap(tileText('Thử lại'));
        await tester.pump();
        expect(tileText('Đang kiểm tra'), findsOneWidget);
        expect(tileText('Thử lại'), findsNothing);
        verifyOtherStats();
        await tester.runAsync(() => signIn('verified-decks-new-$width'));
      } finally {
        gate.complete();
        await rejected;
      }
      await tester.pumpAndSettle();
      expect(find.byType(ProfileFoundation, skipOffstage: false), findsNothing);
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Band 7.0'), findsNothing);
      expect(find.text('Quiz $scoreDeck'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Guest Profile asks for sign-in, not deck retry', (tester) async {
    await tester.runAsync(() => signIn('prior-deck-owner'));
    UserScope.instance.blockForSignOut(Supabase.instance.client);
    await tester.pump();
    final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
    addTearDown(router.dispose);
    final before = requests;
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.text('Bộ thẻ hoàn tất'), findsNothing);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.byType(ProfileFoundation), findsNothing);
    expect(requests, before);
    expect(tester.takeException(), isNull);
  });
}
