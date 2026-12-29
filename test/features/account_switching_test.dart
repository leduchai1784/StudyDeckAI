import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/app.dart';
import 'package:studydeck_ai/features/notifications/screens/study_reminder_screen.dart';
import 'package:studydeck_ai/features/notifications/services/study_reminder_service.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_test_model.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_result_model.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_study_reminder_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase supabase;
  var owner = 'a';
  Completer<void>? holdB, enteredB;
  Map<String, dynamic> user() => {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': '$owner@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
        'user_metadata': {'full_name': 'Learner $owner'},
      };
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'test-key',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false),
        httpClient: MockClient((request) async {
          Object body = [];
          if (request.url.path == '/auth/v1/user') body = user();
          if (request.url.path == '/auth/v1/logout') {
            return http.Response('', 204, request: request);
          }
          if (request.url.path == '/rest/v1/rpc/get_learner_setup') {
            expect(request.method, 'POST');
            final args = jsonDecode(request.body) as Map<String, dynamic>;
            final requested = args['p_expected_user_id'] as String;
            expect(args.keys, ['p_expected_user_id']);
            expect(requested, owner);
            if (requested == 'b' && holdB != null) {
              if (!enteredB!.isCompleted) enteredB!.complete();
              await holdB!.future;
            }
            body = {
              'user_id': requested,
              'terms_version': 1,
              'privacy_policy_version': 1,
              'terms_accepted_at': '2026-01-01T00:00:00Z',
              'privacy_accepted_at': '2026-01-01T00:00:00Z',
              'age_declaration': LearnerSetup.ageDeclaration,
              'age_declaration_at': '2026-01-01T00:00:00Z',
              'verified_learning_progress': true,
            };
          }
          return http.Response(jsonEncode(body), 200,
              request: request, headers: {'content-type': 'application/json'});
        }));
  });
  tearDownAll(() => supabase.dispose());
  testWidgets(
      'account change removes private route extras and branch state while B profile loads',
      (tester) async {
    // This test observes route ownership, not Home's background catalog work.
    // Give route animations their frames without waiting on unrelated spinners.
    Future<void> pumpNavigation() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    Future<void> login(String next) async {
      owner = next;
      final payload = base64Url.encode(utf8.encode(jsonEncode({
        'sub': next,
        'exp': DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      })));
      await supabase.client.auth.setInitialSession(jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
        'user': user(),
      }));
    }

    await tester.runAsync(() async {
      await login('a');
      await LearnerSetup.instance.refresh();
    });
    await tester.pumpWidget(const StudyDeckApp());
    await pumpNavigation();
    expect(LearnerSetup.instance.status, SetupStatus.ready);
    expect(LearnerSetup.instance.awaitingWelcomeContinue, isTrue);
    await tester.ensureVisible(find.text('Bắt đầu ngay'));
    await tester.tap(find.text('Bắt đầu ngay'));
    await pumpNavigation();
    final oldRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    Future<void> tab(String label) async {
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text(label)));
      await pumpNavigation();
    }

    await tab('Học tập');

    await tester.enterText(find.byType(TextField), 'Reading');
    await pumpNavigation();
    await tab('Trang chủ');
    await tab('Học tập');

    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Reading');
    await tab('AI');

    expect(find.text('AI Tutor'), findsOneWidget);
    expect(find.text('Theo thời gian học mỗi ngày'), findsOneWidget);
    expect(find.text('Theo mục tiêu và tiến độ học'), findsOneWidget);
    await tab('Trang chủ');
    // Push/pop keeps the authenticated shell mounted during this test.
    // Navigating away with go() would test shell disposal, not account switch.
    unawaited(oldRouter.push('/reading/result'));
    await pumpNavigation();
    expect(oldRouter.routerDelegate.currentConfiguration.last.matchedLocation,
        '/reading');
    expect(tester.takeException(), isNull);
    oldRouter.pop();
    await pumpNavigation();
    unawaited(oldRouter.push('/reading/result', extra: {
      'test': const ReadingTest(
          id: 'private-attempt',
          title: 'PRIVATE_A_CARD',
          bookSeries: 'Fixture',
          bandTarget: 'Fixture',
          totalQuestions: 1,
          durationMinutes: 1,
          passages: []),
      'result': ReadingTestResult(
          testId: 'private-attempt',
          testTitle: 'PRIVATE_A_CARD',
          completedAt: DateTime(2026),
          durationSeconds: 1,
          correctCount: 0,
          totalQuestions: 1,
          bandScore: 0,
          userAnswers: {1: 'A private answer'}),
    }));
    await pumpNavigation();
    // Client-built scores/results are rejected even for the current owner.
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(find.byType(CloudReadingScreen), findsOneWidget);
    await tester.runAsync(() async {
      holdB = Completer<void>();
      enteredB = Completer<void>();
      await login('b');
      final refresh = LearnerSetup.instance.refresh();
      await Future.any([enteredB!.future, refresh]);
      expect(enteredB!.isCompleted, isTrue);
    });

    await tester.pump();
    await tester.pump();
    expect(LearnerSetup.instance.status, SetupStatus.loading);
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(find.textContaining('Learner a'), findsNothing);
    final newRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    expect(identical(oldRouter, newRouter), isFalse);
    expect(newRouter.canPop(), isFalse);
    await tester.runAsync(() async {
      holdB!.complete();
      await LearnerSetup.instance.refresh();
    });
    await pumpNavigation();
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(tester.takeException(), isNull);
    holdB = null;

    await tester.runAsync(() async {
      await login('a');
      await LearnerSetup.instance.refresh();
    });
    await pumpNavigation();
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    await tab('Học tập');

    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    await tab('Cá nhân');

    final ownedProfile = find.text('Learner a');
    // Profile still reads SDK/user metadata asynchronously. Yield to its
    // mock transport as well as the widget clock, and wait for the evidence
    // this test needs rather than for every animation in the shell to stop.
    for (var frame = 0;
        frame < 30 && ownedProfile.evaluate().isEmpty;
        frame++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    expect(ownedProfile, findsOneWidget);
    final profileRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    unawaited(profileRouter.push('/settings'));
    await pumpNavigation();
    expect(find.byType(Switch), findsNothing);
    final reminder = find.text('Nhắc nhở học tập');
    expect(reminder, findsOneWidget);
    final reminderRow = find
        .ancestor(of: reminder, matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(reminderRow).onTap, isNotNull);

    // The replaced placeholder must open the real route. Model a stale
    // device-local opt-in from the previous owner in the native channel
    // fixture; reconciliation for the current owner clears it passively.
    String ownerToken(String id) =>
        sha256.convert(utf8.encode('StudyDeck/local-reminder/v1:$id')).toString();
    expect(UserScope.instance.owner, 'a');
    final reminderPlatform = FakeStudyReminderPlatform()
      ..owner = ownerToken('b')
      ..permission = true
      ..minuteOfDay = 19 * 60
      ..install();
    addTearDown(reminderPlatform.uninstall);
    final reminderService = StudyReminderService.instance..start();
    addTearDown(reminderService.dispose);
    await tester.ensureVisible(reminder);
    await tester.tap(reminder);
    await pumpNavigation();
    expect(profileRouter.routerDelegate.currentConfiguration.last.matchedLocation,
        '/settings/reminders');
    expect(find.byType(StudyReminderScreen), findsOneWidget);
    for (var frame = 0;
        frame < 10 && find.text('Đang tắt').evaluate().isEmpty;
        frame++) {
      await tester.pump();
    }
    expect(find.text('Đang tắt'), findsOneWidget);
    expect(find.text('Đã đặt · 19:00'), findsNothing);
    expect(reminderPlatform.owner, ownerToken('a'));
    expect(reminderPlatform.minuteOfDay, isNull);
    expect(reminderPlatform.count('requestPermission'), 0);
    expect(reminderPlatform.count('enable'), 0);
    final reminderBack = find.descendant(
        of: find.byType(StudyReminderScreen),
        matching: find.byTooltip('Quay lại')).hitTestable();
    expect(reminderBack, findsOneWidget);
    await tester.tap(reminderBack);
    await pumpNavigation();
    expect(profileRouter.routerDelegate.currentConfiguration.last.matchedLocation,
        '/settings');
    // The router updates its matched location before the outgoing page's
    // reverse animation finishes. Wait for this specific retained route,
    // not unrelated Home/Profile background spinners.
    for (var frame = 0;
        frame < 20 && find.byType(StudyReminderScreen).evaluate().isNotEmpty;
        frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(StudyReminderScreen), findsNothing);
    expect(find.text('Nhắc nhở học tập'), findsOneWidget);
    await tester.ensureVisible(find.text('Trợ giúp & góp ý'));
    final help = find
        .ancestor(
            of: find.text('Trợ giúp & góp ý'), matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(help).onTap, isNotNull);
    expect(find.textContaining('1900'), findsNothing);
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await pumpNavigation();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng Xuất'));

    await pumpNavigation();
    expect(find.byType(NavigationBar), findsNothing);
    expect(UserScope.instance.owner, isNull);
    expect(find.text('Bắt đầu ngay'), findsOneWidget);
    // Logout also reconciles the native reminder owner, without asking for
    // notification permission or transferring an older schedule.
    for (var frame = 0; frame < 10 && reminderPlatform.owner != null; frame++) {
      await tester.pump();
    }
    expect(reminderPlatform.owner, isNull);
    expect(reminderPlatform.minuteOfDay, isNull);
    expect(reminderPlatform.count('requestPermission'), 0);
    expect(reminderPlatform.count('enable'), 0);
    reminderService.dispose();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    LearnerSetup.instance.dispose();
    UserScope.instance.dispose();
    await tester.pump();
  });
}
