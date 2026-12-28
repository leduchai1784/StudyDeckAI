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
import 'package:studydeck_ai/features/profile/screens/quiz_history_screen.dart';
import 'package:studydeck_ai/features/profile/screens/activity_history_screen.dart';
import 'package:studydeck_ai/features/profile/screens/study_history_screen.dart';
import 'package:studydeck_ai/features/profile/widgets/study_calendar.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _datesKey = 'studydeck_active_dates_v1';
const _deck = 'STUDY_HISTORY_FIXTURE';

DateTime _day(int offset) {
  final today = DateTime.now();
  return DateTime(today.year, today.month, today.day + offset);
}

String _key(int offset) => StudyCalendarDates.key(_day(offset));
Finder _row(String day) => find.byKey(ValueKey('study-history-$day'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile-history-fixture.invalid',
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

  Future<void> signIn(String owner, {bool seedName = true}) async {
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
    if (seedName) {
      final storage = UserScopedStorage();
      await storage.run(() async {
        await (await storage.open()).setString('user_name', 'Fixture learner');
      });
    }
  }

  Future<void> dates(List<String> values) {
    final storage = UserScopedStorage();
    return storage.run(() async {
      await (await storage.open()).setStringList(_datesKey, values);
    });
  }

  Future<GoRouter> mount(WidgetTester tester, double width, String initial,
      {bool settle = true, bool dark = false, List<RouteBase>? routes}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: initial, routes: routes ?? userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    if (settle) await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
    testWidgets('Profile study-day history keeps exact evidence at $width, dark=$dark',
        (tester) async {
      final reviewed = _key(-1);
      final recorded = _key(-3);
      final browsingOnly = _key(0);
      final future = _key(2);
      await tester.runAsync(() async {
        await signIn('study-days-$width-$dark');
        final progress = FlashcardProgressService();
        // Both checkpoints browse a deck today. Only A1 has a real review
        // timestamp, and it is on a different saved day.
        await progress.saveDeckCheckpoint('A1', wordIds: [101, 102], index: 0);
        await progress.saveCardStats('A1', {
          101: CardLearningStat(
              wordId: 101, deckId: 'A1', correctCount: 1,
              lastReviewedAt: _day(-1)),
        });
        await progress.saveDeckCheckpoint('B1', wordIds: [201], index: 0);
        await dates([recorded, recorded, 'not-a-date', '2026-02-30', future]);
        // A separate real-shaped Quiz fixture should stay on its own route.
        final storage = UserScopedStorage();
        await storage.run(() async {
          await (await storage.open()).setString(
            'studydeck_quiz_results_v1_$_deck',
            jsonEncode([
              QuizSession(
                id: 'fixture-quiz',
                deckId: _deck,
                totalQuestions: 5,
                correctAnswers: 3,
                score: 60,
                completedAt: _day(-3),
              ).toJson(),
            ]),
          );
        });
      });
      final router = await mount(tester, width, '/profile', dark: dark);
      expect(find.text('Mục tiêu học tập'), findsOneWidget);
      expect(find.text('Thời gian học hôm nay'), findsOneWidget);
      expect(find.text('Tuần này'), findsOneWidget);
      expect(find.text('Tiến độ học tập'), findsOneWidget);
      expect(find.text('Lịch sử bài làm'), findsOneWidget);
      expect(find.text('Bộ thẻ cá nhân'), findsOneWidget);
      expect(find.text('Chuỗi ngày học'), findsNothing);
      expect(find.text('Ngày hoạt động'), findsNothing);
      expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);
      expect(find.text('Quiz $_deck'), findsNothing);
      expect(find.byTooltip('Xem lịch học'), findsOneWidget);
      expect(find.text('Xem thêm'), findsNothing);
      final storage = UserScopedStorage();
      final prefs = await SharedPreferences.getInstance();
      final original = prefs.getString(storage.namespace!);
      final before = requests;

      await openProfileStudyDays(tester);
      expect(router.state.uri.path, '/profile/study-history');
      expect(find.byType(StudyHistoryScreen), findsOneWidget);
      expect(find.byType(QuizHistoryScreen), findsNothing);
      expect(find.text('2 ngày đã lưu'), findsOneWidget);
      expect(_row(reviewed), findsOneWidget);
      final flame = tester.widget<Icon>(find.descendant(of: _row(reviewed),
          matching: find.byIcon(Icons.local_fire_department_outlined)));
      final scheme = (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme;
      expect(_contrast(flame.color!, scheme.surface), greaterThanOrEqualTo(3));
      expect(_row(recorded), findsOneWidget);
      expect(_row(browsingOnly), findsNothing);
      expect(_row(future), findsNothing);
      expect(_row('2026-02-30'), findsNothing);
      expect(_row('not-a-date'), findsNothing);
      expect(tester.getTopLeft(_row(reviewed)).dy,
          lessThan(tester.getTopLeft(_row(recorded)).dy));
      expect(find.text('Quiz $_deck'), findsNothing);
      expect(find.text('Đã ghi nhận hoạt động học'), findsNWidgets(2));
      expect(prefs.getString(storage.namespace!), original);
      expect(requests, before);

      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(find.byType(StudyHistoryScreen), findsNothing);
      await openProfileStudyDays(tester);
      expect(_row(reviewed), findsOneWidget);
      await tap(tester, find.byTooltip('Quay lại'));
      expect(router.state.uri.path, '/profile');

      // Calendar and Quiz remain separate, real destinations.
      await tap(tester, find.byTooltip('Xem lịch học'));
      expect(find.byType(StudyCalendarSheet), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(StudyCalendarSheet), findsNothing);
      expect(router.state.uri.path, '/profile');
      await tapProfileDestination(tester, 'Lịch sử bài làm');
      expect(router.state.uri.path, '/profile/activity-history');
      expect(find.byType(ActivityHistoryScreen), findsOneWidget);
      expect(find.text('Quiz $_deck'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(find.text('Quiz $_deck'), findsNothing);
      expect(prefs.getString(storage.namespace!), original);
      expect(tester.takeException(), isNull);
    });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Compact Profile opens consolidated history and preserved saved deck access at $width dark=$dark',
          (tester) async {
        final owner = 'compact-history-$width-$dark';
        await tester.runAsync(() async {
          await signIn(owner);
          await FlashcardProgressService().recordQuizResult(QuizSession(
            id: 'compact-attempt',
            deckId: _deck,
            totalQuestions: 5,
            correctAnswers: 3,
            score: 60,
            completedAt: _day(-3),
          ));
        });
        final router = await mount(tester, width, '/profile', dark: dark);
        expect(find.text('Lịch sử bài làm'), findsOneWidget);
        expect(find.text('Từ vựng yêu thích'), findsNothing);
        expect(find.text('Xem thêm'), findsNothing);
        expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);

        await tap(tester, find.text('Lịch sử bài làm'));
        expect(router.state.uri.path, '/profile/activity-history');
        final screen =
            tester.widget<ActivityHistoryScreen>(find.byType(ActivityHistoryScreen));
        expect(screen.launchLease?.owner, owner);
        expect(screen.launchLease?.isCurrent, isTrue);
        expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);
        await tapProfileDestination(tester, 'Theo kỹ năng');
        expect(find.text('Điểm luyện tập theo kỹ năng'), findsOneWidget);
        expect(find.text('3/5 câu đúng'), findsOneWidget);
        expect(find.text('Quiz $_deck'), findsNothing);
        await tapProfileDestination(tester, 'Theo ngày');
        expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);
        await tap(tester, find.text('Quiz $_deck'));
        expect(router.state.uri.path,
            '/profile/history/$_deck/compact-attempt');
        expect(find.text('3/5 câu đúng'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile/activity-history');
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');

        await tap(tester, find.text('Bộ thẻ cá nhân'));
        expect(router.state.uri.path, '/personal-decks');
        await tap(tester,
            find.byKey(const ValueKey('personal-decks-legacy-saved')));
        expect(router.state.uri.path, '/profile/favorites');
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/personal-decks');
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile');

        await tap(tester, find.text('Lịch sử bài làm'));
        expect(find.text('Quiz $_deck'), findsOneWidget);
        await tester.runAsync(() async {
          await signIn('$owner-b', seedName: false);
          await signIn(owner, seedName: false);
        });
        await tester.pumpAndSettle();
        expect(find.text('Quiz $_deck'), findsNothing);
        expect(
            tester.widget<LearningStatePanel>(find.byType(LearningStatePanel))
                .kind,
            LearningStateKind.sessionExpired);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final roundTrip in [false, true]) {
    testWidgets('Calendar history launch cannot adopt replacement owner roundTrip=$roundTrip',
        (tester) async {
      final oldDay = _key(-1);
      final newDay = _key(-6);
      await tester.runAsync(() async {
        await signIn('history-entry-b');
        await dates([newDay]);
        await signIn('history-entry-a');
        await dates([oldDay]);
      });
      final lease = UserScope.instance.capture();
      final entered = Completer<void>();
      final release = Completer<void>();
      final routes = userRoutes.map<RouteBase>((route) {
        if (route is GoRoute && route.path == '/profile/study-history') {
          // Interpose only a test-only asynchronous redirect before the
          // original route builder. The real source action and its route
          // arguments are untouched; no destination State can mount yet.
          return GoRoute(
            path: route.path,
            builder: route.builder,
            redirect: (_, __) async {
              if (!entered.isCompleted) entered.complete();
              await release.future;
              return null;
            },
          );
        }
        return route;
      }).toList();
      final router = await mount(tester, roundTrip ? 390 : 320, '/profile',
          dark: roundTrip, routes: routes);
      try {
        await tap(tester, find.byTooltip('Xem lịch học'));
        final launch = find.text('Danh sách ngày học');
        await tester.ensureVisible(launch);
        await tester.pumpAndSettle();
        await tester.tap(launch);
        for (var i = 0; i < 60 && !entered.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)));
        }
        expect(entered.isCompleted, isTrue);
        expect(find.byType(StudyHistoryScreen), findsNothing);
        await tester.runAsync(() async {
          await signIn('history-entry-b', seedName: false);
          if (roundTrip) await signIn('history-entry-a', seedName: false);
        });
        expect(lease.isCurrent, isFalse);
      } finally {
        release.complete();
      }
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/study-history');
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(_row(oldDay), findsNothing);
      expect(_row(newDay), findsNothing);
      expect(find.byTooltip('Tải lại lịch sử ngày học'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('History distinguishes a read failure from an empty ledger',
      (tester) async {
    final day = _key(-2);
    await tester.runAsync(() async {
      await signIn('study-days-read-retry');
      final storage = UserScopedStorage();
      await storage.run(() async {
        await (await storage.open()).setString(_datesKey, 'wrong type');
      });
    });
    await mount(tester, 390, '/profile/study-history');
    expect(find.text('Chưa đọc được lịch sử ngày học'), findsOneWidget);
    expect(find.text('Chưa có ngày học đã lưu'), findsNothing);

    await dates([]);
    final storage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final emptyBytes = prefs.getString(storage.namespace!);
    await tap(tester, find.text('Thử lại'));
    expect(find.text('Chưa có ngày học đã lưu'), findsOneWidget);
    expect(find.text('Chưa đọc được lịch sử ngày học'), findsNothing);
    expect(prefs.getString(storage.namespace!), emptyBytes);

    await dates([day]);
    final repairedBytes = prefs.getString(storage.namespace!);
    await tap(tester, find.byTooltip('Tải lại lịch sử ngày học'));
    expect(_row(day), findsOneWidget);
    expect(find.text('1 ngày đã lưu'), findsOneWidget);
    expect(prefs.getString(storage.namespace!), repairedBytes);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pending A→B→A and visible account switch expire the view',
      (tester) async {
    final day = _key(-1);
    await tester.runAsync(() async {
      await signIn('day-owner-a');
      await dates([day]);
    });
    final storage = UserScopedStorage();
    final entered = Completer<void>();
    final release = Completer<void>();
    final held = storage.run(() async {
      entered.complete();
      await release.future;
    });
    final rejected = expectLater(held, throwsA(isA<UserScopeException>()));
    await entered.future;
    try {
      await mount(tester, 320, '/profile/study-history', settle: false);
      expect(tester.widget<LearningStatePanel>(
          find.byType(LearningStatePanel)).kind, LearningStateKind.loading);
      expect(_row(day), findsNothing);
      await tester.runAsync(() async {
        await signIn('day-owner-b', seedName: false);
        await signIn('day-owner-a', seedName: false);
      });
    } finally {
      release.complete();
      await rejected;
    }
    await tester.pumpAndSettle();
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(_row(day), findsNothing);
    expect(find.byTooltip('Tải lại lịch sử ngày học'), findsNothing);

    // A new route obtains a fresh lease and reads only the current account.
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester, 320, '/profile/study-history');
    expect(_row(day), findsOneWidget);
    await tester.runAsync(() => signIn('day-owner-b', seedName: false));
    await tester.pumpAndSettle();
    expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
    expect(_row(day), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester, 390, '/profile/study-history');
    expect(find.text('Chưa có ngày học đã lưu'), findsOneWidget);
    expect(_row(day), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Guest direct entry does not read or show another owner days',
      (tester) async {
    await tester.runAsync(() async {
      await signIn('prior-day-owner');
      await dates([_key(-1)]);
    });
    UserScope.instance.blockForSignOut(Supabase.instance.client);
    await tester.pump();
    final before = requests;
    await mount(tester, 390, '/profile/study-history');
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(find.text('Chưa có ngày học đã lưu'), findsNothing);
    expect(find.byTooltip('Tải lại lịch sử ngày học'), findsNothing);
    expect(_row(_key(-1)), findsNothing);
    expect(requests, before);
    expect(tester.takeException(), isNull);
  });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}
