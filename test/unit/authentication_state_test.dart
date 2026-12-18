import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_summary_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/auth/login/screens/learner_setup_screen.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'dart:async';
import 'package:studydeck_ai/services/setup_error.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studydeck_ai/features/onboarding/application/onboarding_controller.dart';
import 'package:studydeck_ai/features/onboarding/screens/survey_question_screen.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/app_router.dart';
import 'package:studydeck_ai/models/learner_onboarding.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/services/auth_service.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/services/user_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const owner = '22222222-2222-4222-8222-222222222222';
const other = '33333333-3333-4333-8333-333333333333';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Backend backend;
  late SurveyService survey;
  LearnerSetup? setup;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = _Backend();
    survey = SurveyService.isolated();
  });
  tearDown(() async {
    setup?.dispose();
    setup = null;
    await backend.client.dispose();
  });
  Future<LearnerSetup> start(
      {bool expired = false, bool pressStart = true}) async {
    await backend.login(owner, expired: expired);
    setup = LearnerSetup(
        backend.client, survey, AuthService(client: backend.client));
    await setup!.refresh();
    // Most cases exercise the account flow after the Welcome Start action.
    if (pressStart) setup!.continueFromWelcome();
    return setup!;
  }

  for (final completed in [false, true]) {
    test('Restored session opens Welcome before Start (completed=$completed)',
        () async {
      backend.rows[owner] = _row(owner, completed: completed);
      final original = jsonEncode(backend.rows[owner]);
      final s = await start(pressStart: false);
      expect(s.hasValidSession, isTrue);
      expect(s.awaitingWelcomeContinue, isTrue);
      for (final path in ['/entry', '/', '/survey-goal', '/settings']) {
        expect(AppRouter.redirectFor(s, path), '/onboarding');
      }
      expect(AppRouter.redirectFor(s, '/onboarding'), isNull);
      s.continueFromWelcome();
      expect(s.awaitingWelcomeContinue, isFalse);
      expect(
          AppRouter.redirectFor(s, '/entry'), completed ? '/' : '/survey-goal');
      await s.refresh();
      expect(s.awaitingWelcomeContinue, isFalse);
      expect(
          AppRouter.redirectFor(s, '/entry'), completed ? '/' : '/survey-goal');
      s.dispose();
      setup = LearnerSetup(backend.client, SurveyService.isolated(),
          AuthService(client: backend.client));
      await setup!.refresh();
      expect(AppRouter.redirectFor(setup!, '/entry'), '/onboarding');
      expect(setup!.accountId, owner);
      expect(backend.saves, 0);
      expect(backend.consentWrites, 0);
      expect(jsonEncode(backend.rows[owner]), original);
    });
  }

  for (final cachedLogin in [false, true]) {
    test('Cold restart without a session shows Welcome (cached=$cachedLogin)',
        () async {
      if (cachedLogin) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('is_logged_in', true);
        await prefs.setString('user_name', 'Cached learner');
      }
      setup = LearnerSetup(
          backend.client, survey, AuthService(client: backend.client));
      await setup!.refresh();
      expect(setup!.status, SetupStatus.guest);
      expect(setup!.sessionExpired, isFalse);
      expect(AppRouter.redirectFor(setup!, '/entry'), '/onboarding');
      expect(AppRouter.redirectFor(setup!, '/onboarding'), isNull);
      setup!.dispose();
      setup = LearnerSetup(backend.client, SurveyService.isolated(),
          AuthService(client: backend.client));
      await setup!.refresh();
      expect(AppRouter.redirectFor(setup!, '/entry'), '/onboarding');
      expect(setup!.accountId, isNull);
      expect(backend.reads, 0);
      expect(backend.saves, 0);
      expect(backend.consentWrites, 0);
    });
  }

  testWidgets(
      'Rendered configuration and session errors use safe copy and correct CTA',
      (tester) async {
    backend.schemaMissing = true;
    final s = await start();
    await tester.pumpWidget(MaterialApp(home: LearnerSetupScreen(setup: s)));
    expect(find.text('Hệ thống chưa sẵn sàng'), findsOneWidget);
    expect(find.text('Hiện chưa thể tải hồ sơ học tập. Vui lòng thử lại sau.'),
        findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.textContaining('PRIVATE_SENTINEL'), findsNothing);
    s.failure = const SetupError(SetupErrorKind.session);
    s.error = s.failure.description;
    await tester.pumpWidget(
        MaterialApp(home: LearnerSetupScreen(key: UniqueKey(), setup: s)));
    expect(find.text('Phiên đăng nhập đã hết hạn'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    s.failure = const SetupError(SetupErrorKind.network);
    s.error = s.failure.description;
    await tester.pumpWidget(
        MaterialApp(home: LearnerSetupScreen(key: UniqueKey(), setup: s)));
    expect(find.text('Không thể kết nối'), findsOneWidget);
    expect(find.text('Vui lòng kiểm tra kết nối Internet và thử lại.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await backend.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  test(
      'User profile schema failure returns classification without cache success',
      () async {
    await start();
    backend.failUsers = true;
    final service = UserService(client: backend.client);
    final result = await service.getUserInfo();
    expect(result['success'], isFalse);
    expect(result['kind'], SetupErrorKind.configuration);
    expect((await service.cachedPresentation())['user_name'], isNull);
  });

  test('Session reauthentication closes old session before Google', () async {
    await backend.login(owner);
    backend.schemaMissing = true;
    final auth = _ReauthAuth(backend.client);
    setup = LearnerSetup(backend.client, survey, auth);
    await setup!.refresh();
    setup!.failure = const SetupError(SetupErrorKind.session);
    await setup!.reauthenticate();
    expect(auth.launches, 1);
    expect(auth.sessionAtLaunch, isNull);
  });

  test('Concurrent direct refresh and retry share one profile request',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    backend.delayedOwnerRead = Completer<http.Response>();
    final before = backend.reads;
    final first = s.refresh();
    final second = s.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await s.retry();
    expect(backend.reads, before + 1);
    backend.delayedOwnerRead!.complete(http.Response(
        jsonEncode([_row(owner, completed: true)]), 200,
        headers: {'content-type': 'application/json'}));
    await Future.wait([first, second]);
    expect(s.status, SetupStatus.ready);
  });

  test(
      'PGRST205 preserves session and blocks profile creation until manual recovery',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    backend.schemaMissing = true;
    final s = await start();
    expect(s.status, SetupStatus.error);
    expect(s.failure.kind, SetupErrorKind.configuration);
    expect(backend.client.auth.currentUser?.id, owner);
    expect(backend.saves, 0);
    expect(AppRouter.redirectFor(s, '/'), '/setup-error');
    backend.schemaMissing = false;
    await s.retry();
    expect(s.status, SetupStatus.ready);
  });

  test(
      'SDK account change and logout invalidate private leases and preserve owner data',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    backend.rows[other] = _row(other, completed: true);
    await start();
    final a = FlashcardProgressService();
    await a.toggleFavoriteWordId(42);
    await backend.login(other);
    expect(UserScope.instance.owner, other);
    final b = FlashcardProgressService();
    expect(await b.getFavoriteWordIds(), isEmpty);
    await expectLater(
        a.toggleFavoriteWordId(99), throwsA(isA<UserScopeException>()));
    await AuthService(client: backend.client).signOut();
    expect(UserScope.instance.owner, isNull);
    await expectLater(
        b.toggleFavoriteWordId(99), throwsA(isA<UserScopeException>()));
    await backend.login(owner);
    expect(await FlashcardProgressService().getFavoriteWordIds(), {42});
  });

  test('Expired SDK session fails closed before another learning write',
      () async {
    await backend.login(owner);
    UserScope.instance.attach(backend.client);
    final a = FlashcardProgressService();
    await a.toggleFavoriteWordId(42);
    await backend.login(owner, expired: true);
    expect(UserScope.instance.owner, isNull);
    await expectLater(
        a.toggleFavoriteWordId(99), throwsA(isA<UserScopeException>()));
  });

  test(
      'Verified legacy avatar copy is owner-specific, repeatable and retains source',
      () async {
    await start();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('avatar_$owner', 'YQ==');
    await prefs.setString('avatar_$other', 'Yg==');
    final service = UserService(client: backend.client);
    expect((await service.getUserInfo())['success'], isTrue);
    expect((await service.cachedPresentation())['user_avatar'], 'YQ==');
    expect((await service.getUserInfo())['success'], isTrue);
    expect(prefs.getString('avatar_$owner'), 'YQ==');
    await backend.login(other);
    final otherService = UserService(client: backend.client);
    expect((await otherService.cachedPresentation())['user_avatar'], isNull);
    expect((await otherService.getUserInfo())['success'], isTrue);
    expect((await otherService.cachedPresentation())['user_avatar'], 'Yg==');
    expect(prefs.getString('avatar_$other'), 'Yg==');
    await expectLater(
        service.cachedPresentation(), throwsA(isA<UserScopeException>()));
  });

  test(
      'Invalid legacy avatar stays preserved and is not imported into profile cache',
      () async {
    await start();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('avatar_$owner', 'invalid-avatar-encoding');
    final service = UserService(client: backend.client);
    expect((await service.getUserInfo())['success'], isTrue);
    expect((await service.cachedPresentation())['user_avatar'],
        isNot('invalid-avatar-encoding'));
    expect(prefs.getString('avatar_$owner'), 'invalid-avatar-encoding');
    expect(prefs.getString('user:$owner:private:v1'),
        contains('quarantined-invalid'));
  });

  test(
      'blocked ready scope permits reauthentication sheet without a redirect loop and denies private routes',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    UserScope.instance.blockForSignOut(backend.client);
    expect(AppRouter.redirectFor(s, '/profile'), '/reauth');
    expect(AppRouter.redirectFor(s, '/reauth'), isNull);
    expect(AppRouter.redirectFor(s, '/login'), isNull);
  });

  test('Restored session waits for server profile and ready guard is stable',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    expect(s.authenticationPhase, AuthenticationPhase.ready);
    expect(AppRouter.redirectFor(s, '/entry'), '/');
    expect(AppRouter.redirectFor(s, '/'), isNull);
    expect(backend.saves, 0);
  });
  test('Incomplete profile cannot bypass survey through private deep links',
      () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    expect(s.authenticationPhase, AuthenticationPhase.onboardingRequired);
    expect(AppRouter.redirectFor(s, '/settings'), '/survey-goal');
    expect(AppRouter.redirectFor(s, '/survey-goal'), isNull);
  });
  test('Missing consent does not become ready or write consent automatically',
      () async {
    final s = await start();
    expect(s.status, SetupStatus.consent);
    expect(AppRouter.redirectFor(s, '/'), '/onboarding');
    expect(AppRouter.redirectFor(s, '/onboarding'), isNull);
    expect(AppRouter.redirectFor(s, '/login'), isNull);
    expect(backend.consentWrites, 0);
  });
  test(
      'Temporary profile failure preserves session and recovers without onboarding reset',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    backend.failRead = true;
    final s = await start();
    expect(s.status, SetupStatus.error);
    expect(backend.client.auth.currentUser!.id, owner);
    expect(AppRouter.redirectFor(s, '/'), '/setup-error');
    expect(AppRouter.redirectFor(s, '/setup-error'), isNull);
    backend.failRead = false;
    await s.retry();
    expect(s.status, SetupStatus.ready);
    expect(backend.saves, 0);
  });
  test(
      'RPC acknowledgement without stored data cannot clear draft or open Home',
      () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    await _answers(survey);
    final draftId = survey.draft!.id;
    backend.persistSave = false;
    s.failure = const SetupError(SetupErrorKind.configuration);
    await s.submitSurvey();
    expect(s.status, SetupStatus.error);
    expect(s.failure.kind, SetupErrorKind.unknown);
    expect(s.error,
        'Chưa thể hoàn tất khảo sát. Câu trả lời của bạn vẫn được giữ trong phiên này.');
    expect(survey.draft!.id, draftId);
    expect(survey.draft!.status, DraftStatus.pendingSync);
    backend.persistSave = true;
    await s.retry();
    expect(s.status, SetupStatus.ready);
    expect(survey.draft, isNull);
    expect(backend.rows[owner]!['completed_draft_id'], draftId);
  });
  test(
      'Lost verification response after commit keeps draft and retry is idempotent',
      () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    await _answers(survey);
    final draftId = survey.draft!.id;
    backend.failReadAfterSave = true;
    await s.submitSurvey();
    expect(s.status, SetupStatus.error);
    expect(survey.draft!.id, draftId);
    expect(backend.rows[owner]!['completed_draft_id'], draftId);
    backend.failReadAfterSave = false;
    backend.failRead = false;
    await s.retry();
    expect(s.status, SetupStatus.ready);
    expect(survey.draft, isNull);
    expect(backend.rows.length, 1);
  });
  test(
      'Existing server answers with reused draft ID require explicit conflict resolution',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    await _answers(survey);
    backend.rows[owner]!['completed_draft_id'] = survey.draft!.id;
    await s.submitSurvey();
    expect(s.status, SetupStatus.conflict);
    expect(survey.draft, isNotNull);
    expect(backend.saves, 0);
    expect((backend.rows[owner]!['responses'] as Map)['goal'], 'Existing goal');
  });
  test(
      'Unfinished server profile resumes first missing step without Cloud writes',
      () async {
    backend.rows[owner] = {
      ..._row(owner),
      'responses': {
        'goal': 'Cơ hội nghề nghiệp & Thăng tiến',
        'level': 'Giao tiếp được câu đơn giản'
      }
    };
    final s = await start();
    expect(s.status, SetupStatus.survey);
    expect(survey.resumePath, SurveyStep.time.path);
    expect(survey.draft!.answers[SurveyStep.goal]!.title,
        'Cơ hội nghề nghiệp & Thăng tiến');
    expect(backend.saves, 0);
  });

  test(
      '60-minute unfinished draft blocks submit; completed 60-minute profile stays ready',
      () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    await _answers(survey);
    await survey.answer(SurveyStep.time, '60 phút/ngày', '');
    expect(
        AppRouter.redirectFor(s, SurveyStep.resultPath), SurveyStep.time.path);
    await s.submitSurvey();
    expect(s.status, SetupStatus.error);
    expect(backend.saves, 0);
    backend.rows[owner] = {
      ..._row(owner, completed: true),
      'study_minutes': 60
    };
    await s.refresh();
    expect(s.status, SetupStatus.ready);
    expect(survey.studyMinutes, 60);
    expect(backend.rows[owner]!['study_minutes'], 60);
    expect(backend.saves, 0);
  });

  test(
      'Returning completed account ignores pending guest intent and redirects remain stable',
      () async {
    await _answers(survey);
    await survey.prepareGoogle(fromSurvey: true);
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    expect(s.status, SetupStatus.ready);
    expect(survey.guestDraft, isNull);
    expect(survey.draft, isNull);
    for (final path in [
      '/entry',
      '/login',
      '/survey-summary',
      ...SurveyStep.values.map((e) => e.path)
    ]) {
      final next = AppRouter.redirectFor(s, path);
      expect(next, '/');
      expect(AppRouter.redirectFor(s, next!), isNull);
    }
    expect(backend.saves, 0);
  });

  test('A previous guest draft is never assigned to a Google account',
      () async {
    await survey.answer(SurveyStep.goal, 'Cơ hội nghề nghiệp & Thăng tiến', '');
    backend.rows[owner] = _row(owner);
    final s = await start();
    expect(s.status, SetupStatus.survey);
    expect(survey.guestDraft, isNull);
    expect(survey.draft, isNull);
    expect(survey.resumePath, SurveyStep.goal.path);
    expect(survey.studyMinutes, isNull);
    expect(backend.saves, 0);
  });

  test('Duplicate survey submission does not start duplicate writes', () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    await _answers(survey);
    await Future.wait([s.submitSurvey(), s.submitSurvey()]);
    expect(s.status, SetupStatus.ready);
    expect(backend.saves, 1);
  });

  testWidgets(
      'Authenticated summary saves once and Home is not blocked by a test invitation',
      (tester) async {
    backend.rows[owner] = _row(owner);
    final s = (await tester.runAsync(() async {
      final value = await start();
      await _answers(survey);
      return value;
    }))!;
    final router = GoRouter(
        initialLocation: SurveyStep.resultPath,
        refreshListenable: s,
        redirect: (_, state) => AppRouter.redirectFor(s, state.matchedLocation),
        routes: [
          GoRoute(
              path: '/entry-check',
              builder: (_, __) => EntryCheckScreen(setup: s)),
          GoRoute(
              path: SurveyStep.resultPath,
              builder: (_, __) => SurveySummaryScreen(setup: s)),
          GoRoute(
              path: '/setup-loading',
              builder: (_, __) => LearnerSetupScreen(setup: s)),
          GoRoute(
              path: '/setup-error',
              builder: (_, __) => LearnerSetupScreen(setup: s)),
          GoRoute(
              path: '/',
              builder: (_, __) => const Scaffold(body: Text('Verified Home'))),
        ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Hoàn tất khảo sát'), findsOneWidget);
    expect(find.text('Đăng nhập để lưu'), findsNothing);
    final submit =
        tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed!;
    await tester.runAsync(() async {
      final finished = Completer<void>();
      void observe() {
        if (!finished.isCompleted &&
            const {SetupStatus.ready, SetupStatus.error}.contains(s.status)) {
          finished.complete();
        }
      }

      s.addListener(observe);
      submit();
      submit();
      expect(find.text('Verified Home'), findsNothing);
      await finished.future.timeout(const Duration(seconds: 5), onTimeout: () {
        fail('Summary fixture timed out: status=${s.status}, '
            'saves=${backend.saves}, reads=${backend.reads}, '
            'draft=${survey.draft?.status}, valid=${survey.draft?.complete}');
      });
      s.removeListener(observe);
    });
    await tester.pumpAndSettle();
    expect(backend.saves, 1);
    expect(find.text('Verified Home'), findsOneWidget);
    expect(survey.draft, isNull);
    expect(survey.practicePriority, PracticePriority.vocabulary);
    await tester.pumpWidget(const SizedBox());
    await backend.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  }, timeout: const Timeout(Duration(seconds: 30)));

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Summary $size dark=$dark large text and keyboard keeps CTA reachable',
          (tester) async {
        backend.rows[owner] = _row(owner);
        final s = (await tester.runAsync(() async {
          final value = await start();
          await _answers(survey);
          return value;
        }))!;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2),
                    viewInsets: const EdgeInsets.only(bottom: 180)),
                child: child!),
            home: SurveySummaryScreen(setup: s)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(PrimaryButton));
        final rect = tester.getRect(find.byType(PrimaryButton));
        expect(rect.bottom, lessThanOrEqualTo(size.height - 180));
        expect(rect.right, lessThanOrEqualTo(size.width));
        await tester.ensureVisible(find.text('Ưu tiên luyện tập'));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await backend.client.auth.signOut(scope: SignOutScope.local);
        await tester.pump();
      });
    }
  }
  test(
      'Late profile read from A cannot replace B state and old presentation cache is cleared',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    backend.rows[other] = _row(other, completed: true);
    final s = await start();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', 'Private name A');
    await prefs.setString('profile_cache_user_id', owner);
    final delayed = Completer<http.Response>();
    backend.delayedOwnerRead = delayed;
    final oldRequest = s.refresh();
    await Future<void>.delayed(Duration.zero);
    await backend.login(other);
    await s.refresh();
    expect(s.status, SetupStatus.ready);
    expect(prefs.getString('user_name'), isNull);
    delayed.complete(http.Response(
        jsonEncode([_row(owner, completed: false)]), 200,
        headers: {'content-type': 'application/json'}));
    await oldRequest;
    expect(s.status, SetupStatus.ready);
    expect(backend.client.auth.currentUser!.id, other);
  });

  test('New setup invitation and defer persist separately across re-login',
      () async {
    backend.rows[owner] = _row(owner);
    final s = await start();
    await _answers(survey);
    await s.submitSurvey();
    expect(s.status, SetupStatus.ready);
    expect(s.needsEntryCheck, isTrue);
    expect(AppRouter.redirectFor(s, '/'), isNull);
    expect(s.entryCheck!.status, EntryCheckStatus.invited);
    await s.createEntryCheckService().defer();
    await s.reloadEntryCheck();
    expect(s.entryCheck!.score, isNull);
    expect(s.needsEntryCheck, isFalse);
    expect(backend.rows[owner]!['onboarding_completed_at'], isNotNull);
    await backend.client.auth.signOut(scope: SignOutScope.local);
    await backend.login(owner);
    await s.refresh();
    expect(s.status, SetupStatus.ready);
    expect(s.needsEntryCheck, isFalse);
    expect(s.entryCheck!.status, EntryCheckStatus.deferred);
    expect(AppRouter.redirectFor(s, '/entry'), '/');
  });

  test(
      'Sign-out starts a fresh guest survey and another account uses its server profile',
      () async {
    await _answers(survey);
    backend.rows[owner] = _row(owner, completed: true);
    backend.rows[other] = {
      ..._row(other, completed: true),
      'responses': {'goal': 'Other saved goal'},
    };
    final originalOwnerRow = jsonEncode(backend.rows[owner]);
    final s = await start();
    expect(s.status, SetupStatus.ready);
    expect(survey.guestDraft, isNull);
    await AuthService(client: backend.client).signOut();
    await s.refresh();
    expect(s.status, SetupStatus.guest);
    expect(survey.guestDraft, isNull);
    expect(survey.resumePath, SurveyStep.goal.path);
    expect(AppRouter.redirectFor(s, SurveyStep.resultPath), '/onboarding');
    await backend.login(other);
    await s.refresh();
    expect(s.status, SetupStatus.ready);
    expect(s.savedGoal, 'Other saved goal');
    expect(survey.draft, isNull);
    expect(backend.saves, 0);
    expect(jsonEncode(backend.rows[owner]), originalOwnerRow);
  });

  test('Logout reaches Welcome without waiting for profile cache cleanup',
      () async {
    await backend.login(owner);
    backend.rows[owner] = _row(owner, completed: true);
    final auth = _DelayedProfileCleanup(backend.client);
    setup = LearnerSetup(backend.client, survey, auth);
    await setup!.refresh();
    expect(setup!.status, SetupStatus.ready);
    final reads = backend.reads;
    final cleanup = Completer<void>();
    auth.cleanup = cleanup;
    try {
      await AuthService(client: backend.client).signOut();
      await Future<void>.delayed(Duration.zero);
      expect(setup!.status, SetupStatus.guest);
      expect(AppRouter.redirectFor(setup!, '/setup-loading'), '/onboarding');
      expect(backend.reads, reads);
      expect(backend.saves, 0);
      expect(backend.consentWrites, 0);
    } finally {
      cleanup.complete();
      await Future<void>.delayed(Duration.zero);
    }
  });

  test('Existing completed account without check record goes straight Home',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    expect(s.entryCheck, isNull);
    expect(s.needsEntryCheck, isFalse);
    expect(AppRouter.redirectFor(s, '/entry'), '/');
    expect(AppRouter.redirectFor(s, '/'), isNull);
  });
  test('Expired session is refreshed before profile can be ready', () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start(expired: true);
    expect(backend.refreshes, greaterThan(0));
    expect(backend.client.auth.currentSession!.isExpired, isFalse);
    expect(s.status, SetupStatus.ready);
  });
  test(
      'Revoked refresh token leads to reauthentication and clears survey session',
      () async {
    survey.selectAccount(owner);
    await _answers(survey);
    backend.refreshError = 'refresh_token_not_found';
    final s = await start(expired: true);
    await Future<void>.delayed(Duration.zero);
    await s.refresh();
    expect(backend.client.auth.currentSession, isNull);
    expect(s.authenticationPhase, AuthenticationPhase.sessionExpired);
    expect(AppRouter.redirectFor(s, '/settings'), '/reauth');
    final restored = SurveyService.isolated();
    await restored.loadSurveyData();
    restored.selectAccount(owner);
    expect(restored.draft, isNull);
    expect(survey.guestDraft, isNull);
  });
  test('Temporary refresh failure keeps session and never opens private Home',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    backend.refreshUnavailable = true;
    final s = await start(expired: true);
    expect(s.status, SetupStatus.error);
    expect(backend.client.auth.currentUser!.id, owner);
    expect(AppRouter.redirectFor(s, '/'), '/setup-error');
    backend.refreshUnavailable = false;
    await s.retry();
    expect(s.status, SetupStatus.ready);
  });
  test(
      'Background refresh failure after expiry cannot leave a ready private guard',
      () async {
    backend.rows[owner] = _row(owner, completed: true);
    final s = await start();
    backend.client.auth.currentSession!.expiresAt = 1;
    backend.refreshUnavailable = true;
    s.failure = const SetupError(SetupErrorKind.configuration);
    await expectLater(
        backend.client.auth.refreshSession(), throwsA(isA<AuthException>()));
    await Future<void>.delayed(Duration.zero);
    expect(s.status, SetupStatus.error);
    expect(s.failure.kind, SetupErrorKind.unavailable);
    expect(s.error, s.failure.description);
    expect(backend.client.auth.currentUser!.id, owner);
    expect(AppRouter.redirectFor(s, '/settings'), '/setup-error');
    backend.refreshUnavailable = false;
    await s.retry();
    expect(s.status, SetupStatus.ready);
  });
  test(
      'Guest guard protects private routes and draft summary needs complete answers',
      () async {
    setup = LearnerSetup(
        backend.client, survey, AuthService(client: backend.client));
    await setup!.refresh();
    expect(AppRouter.redirectFor(setup!, '/documents'), '/onboarding');
    expect(AppRouter.redirectFor(setup!, '/survey-summary'), '/onboarding');
    expect(AppRouter.redirectFor(setup!, '/onboarding'), isNull);
    await survey.answer(SurveyStep.goal, 'Luyện thi chứng chỉ quốc tế', '');
    for (final retired in [
      '/survey-target',
      '/survey-skills',
      '/survey-preferences'
    ]) {
      expect(AppRouter.redirectFor(setup!, retired), '/onboarding');
    }
  });
  test(
      'Profile synchronization failure is reported and retry uses a session-derived RPC',
      () async {
    await backend.login(owner);
    final service = UserService(client: backend.client);
    backend.failProfileSync = true;
    final failed =
        await service.updateUserInfo(firstname: 'New', lastname: 'Name');
    expect(failed['success'], isFalse);
    expect(failed['kind'], SetupErrorKind.configuration);
    expect(
        (await UserService(client: backend.client)
            .cachedPresentation())['user_name'],
        isNull);
    expect(failed['message'].toString(), isNot(contains('PRIVATE_SENTINEL')));
    backend.failProfileSync = false;
    final saved =
        await service.updateUserInfo(firstname: 'New', lastname: 'Name');
    expect(saved['success'], isTrue);
    expect(backend.profileSyncs, 2);
    expect(jsonDecode(backend.profileSyncBody!), isNull);
  });
  group('Optional account onboarding contract', () {
    testWidgets(
        'switching account renders its own server choice instead of the previous owner',
        (tester) async {
      backend.rows[owner] = _row(owner);
      backend.rows[other] = {
        ..._row(other),
        'survey_draft_id': 'other-draft',
        'survey_draft_responses': {'goal': 'Du lịch & Định cư nước ngoài'},
        'onboarding_status': 'in_progress'
      };
      final s = (await tester.runAsync(start))!;
      await tester.pumpWidget(ProviderScope(
          overrides: [
            onboardingSurveyProvider.overrideWithValue(survey),
            onboardingSetupProvider.overrideWithValue(s),
          ],
          child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SurveyQuestionScreen(step: SurveyStep.goal))));
      await tester.runAsync(() async {
        await ProviderScope.containerOf(
                tester.element(find.byType(SurveyQuestionScreen)))
            .read(onboardingControllerProvider.notifier)
            .load();
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('survey-choice-0')));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
              .selectedIndex,
          0);
      await tester.runAsync(() async {
        await backend.login(other);
        await s.refresh();
      });
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
              .selectedIndex,
          2);
      expect(survey.draft!.responses, {'goal': 'Du lịch & Định cư nước ngoài'});
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
          () => backend.client.auth.signOut(scope: SignOutScope.local));
      await tester.pump();
    });
    for (var mask = 0; mask < 16; mask++) {
      test('new account saves answer/skip mask $mask without invented fields',
          () async {
        backend.rows[owner] = _row(owner);
        final s = await start();
        for (final step in SurveyStep.values) {
          if ((mask & (1 << step.index)) != 0) {
            await survey.answer(
                step, OnboardingQuestion.forStep(step).options.first, '');
          } else {
            await survey.skipQuestion(step);
          }
          expect(await s.saveSurveyProgress(), isTrue);
          expect(s.status, SetupStatus.survey);
          expect(backend.rows[owner]!['onboarding_completed_at'], isNull);
        }
        await s.submitSurvey();
        expect(s.status, SetupStatus.ready);
        expect(AppRouter.redirectFor(s, '/'), isNull);
        expect(backend.rows[owner]!['onboarding_status'],
            mask == 0 ? 'skipped' : 'completed');
        final responses = backend.rows[owner]!['responses'] as Map;
        expect(
            responses.length +
                (backend.rows[owner]!['survey_skipped_questions'] as List)
                    .length,
            4);
        expect(responses.containsKey('time'), (mask & 4) != 0);
        expect(survey.studyMinutes, (mask & 4) != 0 ? 5 : null);
        expect(survey.draft, isNull);
      });
    }
    for (final step in SurveyStep.values) {
      test('skip survey from ${step.name} is saved and opens Home', () async {
        backend.rows[owner] = _row(owner);
        final s = await start();
        for (final previous in SurveyStep.values.take(step.index)) {
          await survey.answer(
              previous, OnboardingQuestion.forStep(previous).options.first, '');
          expect(await s.saveSurveyProgress(), isTrue);
        }
        await s.skipSurvey();
        expect(s.status, SetupStatus.ready);
        expect(backend.rows[owner]!['onboarding_status'], 'skipped');
        expect(backend.rows[owner]!['responses'], isEmpty);
        expect(survey.studyMinutes, isNull);
      });
    }
    test(
        'server draft resumes the first unhandled question after logout and switching accounts',
        () async {
      backend.rows[owner] = _row(owner);
      backend.rows[other] = _row(other);
      final s = await start();
      await survey.answer(SurveyStep.goal,
          OnboardingQuestion.forStep(SurveyStep.goal).options.first, '');
      await survey.skipQuestion(SurveyStep.level);
      expect(await s.saveSurveyProgress(), isTrue);
      final saved = survey.draft!.id;
      await backend.client.auth.signOut(scope: SignOutScope.local);
      await s.refresh();
      expect(survey.draft, isNull);
      await backend.login(other);
      await s.refresh();
      expect(survey.draft, isNull);
      expect(survey.resumePath, SurveyStep.goal.path);
      await backend.client.auth.signOut(scope: SignOutScope.local);
      await s.refresh();
      await backend.login(owner);
      await s.refresh();
      expect(survey.draft!.id, saved);
      expect(survey.resumePath, SurveyStep.time.path);
      expect(survey.draft!.skippedSteps, {SurveyStep.level});
      expect(backend.rows[other]!['responses'], isNull);
    });
    test(
        'verified server learning activity bypasses missing onboarding flags without invented settings',
        () async {
      backend.rows[owner] = {
        ..._row(owner),
        'verified_learning_progress': true
      };
      final s = await start();
      expect(s.status, SetupStatus.ready);
      expect(survey.studyMinutes, isNull);
      expect(s.savedGoal, isNull);
      expect(backend.saves, 0);
      expect(AppRouter.redirectFor(s, '/entry'), '/');
    });
    test('unconfirmed draft save keeps answers and retries before navigation',
        () async {
      backend.rows[owner] = _row(owner);
      final s = await start();
      await survey.skipQuestion(SurveyStep.goal);
      final id = survey.draft!.id;
      backend.persistSave = false;
      expect(await s.saveSurveyProgress(), isFalse);
      expect(s.status, SetupStatus.survey);
      expect(survey.draft!.id, id);
      expect(backend.rows[owner]!['onboarding_completed_at'], isNull);
      backend.persistSave = true;
      expect(await s.saveSurveyProgress(), isTrue);
      expect(s.status, SetupStatus.survey);
      expect((s.surveySaveError != null), isFalse);
    });
    test(
        'lost draft read-back retries the same operation without duplicate revision',
        () async {
      backend.rows[owner] = _row(owner);
      final s = await start();
      await survey.skipQuestion(SurveyStep.goal);
      backend.failReadAfterSave = true;
      expect(await s.saveSurveyProgress(), isFalse);
      final id = survey.draft!.id;
      await survey.skipQuestion(SurveyStep.goal);
      expect(survey.draft!.id, id);
      backend.failReadAfterSave = false;
      backend.failRead = false;
      expect(await s.saveSurveyProgress(), isTrue);
      expect(backend.rows[owner]!['survey_revision'], 1);
      expect(s.status, SetupStatus.survey);
    });
    test('a started entry check retains its answers and never guards Home',
        () async {
      backend.rows[owner] = _row(owner, completed: true);
      final s = await start();
      final store = s.createEntryCheckService();
      await store.start('entry_check_10_v1');
      await store.answer('q1', 'a');
      await s.reloadEntryCheck(synchronize: false);
      expect(s.entryCheck!.answers, {'q1': 'a'});
      expect(AppRouter.redirectFor(s, '/'), isNull);
      expect(AppRouter.redirectFor(s, '/entry'), '/');
      expect((await store.load())!.answers, {'q1': 'a'});
    });
  });
  test('Supabase UUID profile ID parses without numeric coercion', () {
    expect(
        UserProfileModel.fromJson({'id': owner, 'email': 'two@example.test'})
            .id,
        owner);
    expect(
        AuthService.mapAuthError(
            'PRIVATE_SENTINEL access_token=PRIVATE_SENTINEL'),
        isNot(contains('PRIVATE_SENTINEL')));
  });
  test('Onboarding record rejects a response for another owner', () {
    expect(() => LearnerOnboarding(_row(other), expectedUserId: owner),
        throwsFormatException);
  });
}

Future<void> _answers(SurveyService survey) async {
  for (final step in SurveyStep.values) {
    await survey.answer(
        step,
        step == SurveyStep.time
            ? '15 phút/ngày'
            : OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS')
                .options
                .first,
        'x');
  }
}

Map<String, dynamic> _row(String id, {bool completed = false}) => {
      'user_id': id,
      'terms_version': 1,
      'privacy_policy_version': 1,
      'terms_accepted_at': '2026-12-12T00:00:00Z',
      'privacy_accepted_at': '2026-12-12T00:00:00Z',
      'age_declaration': LearnerSetup.ageDeclaration,
      'age_declaration_at': '2026-12-12T00:00:00Z',
      'onboarding_completed_at': completed ? '2026-12-12T00:00:00Z' : null,
      'completed_draft_id': completed ? 'existing-draft' : null,
      'study_minutes': completed ? 15 : null,
      'responses': completed
          ? {
              'goal': 'Existing goal',
              'level': 'Self assessed',
              'time': '15 phút/ngày',
              'referral': 'Friend'
            }
          : null,
    };

class _ReauthAuth extends AuthService {
  _ReauthAuth(SupabaseClient client) : super(client: client);
  int launches = 0;
  Session? sessionAtLaunch;
  @override
  Future<Map<String, dynamic>> signInWithGoogle() async {
    launches++;
    sessionAtLaunch = currentSession;
    return {'success': false, 'message': 'Cancelled'};
  }
}

class _Backend {
  _Backend() {
    client = SupabaseClient('http://localhost:54321', 'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(_request));
  }
  late final SupabaseClient client;
  final rows = <String, Map<String, dynamic>>{};
  int reads = 0;
  int draftSaves = 0;
  bool failUsers = false;
  bool schemaMissing = false;
  bool failRead = false,
      persistSave = true,
      failReadAfterSave = false,
      failProfileSync = false;
  String? refreshError;
  bool refreshUnavailable = false;
  int saves = 0, consentWrites = 0, refreshes = 0, profileSyncs = 0;
  String? profileSyncBody;
  String activeId = owner;
  Completer<http.Response>? delayedOwnerRead;
  Map<String, dynamic> user(String id) => {
        'id': id,
        'email': id == owner ? 'two@example.test' : 'three@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
        'user_metadata': {'full_name': 'Test learner'}
      };
  Map<String, dynamic> session(String id, {bool expired = false}) {
    final exp = DateTime.now()
            .add(Duration(hours: expired ? -1 : 1))
            .millisecondsSinceEpoch ~/
        1000;
    String part(Object data) =>
        base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
    return {
      'access_token': '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({
            'sub': id,
            'exp': exp
          })}.signature',
      'refresh_token': 'test-refresh-$id',
      'token_type': 'bearer',
      'expires_at': exp,
      'expires_in': expired ? -3600 : 3600,
      'user': user(id)
    };
  }

  Future<void> login(String id, {bool expired = false}) async {
    activeId = id;
    await client.auth
        .setInitialSession(jsonEncode(session(id, expired: expired)));
  }

  Future<http.Response> _request(http.Request request) async {
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status,
            request: request, headers: {'content-type': 'application/json'});
    switch (request.url.path) {
      case '/rest/v1/users':
        return failUsers
            ? json({'message': 'PRIVATE_SENTINEL', 'code': 'PGRST205'}, 404)
            : json([]);
      case '/auth/v1/token':
        refreshes++;
        if (refreshUnavailable) {
          return json(
              {'code': 'unexpected_failure', 'msg': 'Temporarily unavailable'},
              503);
        }
        if (refreshError != null) {
          return json({'code': refreshError, 'msg': 'Refresh denied'}, 400);
        }
        return json(session(activeId));
      case '/auth/v1/user':
        return json(user(activeId));
      case '/auth/v1/logout':
        return http.Response('', 204, request: request);
      case '/rest/v1/rpc/get_learner_setup':
        reads++;
        final id =
            (jsonDecode(request.body) as Map)['p_expected_user_id'] as String;
        if (id == owner && delayedOwnerRead != null) {
          final response = await delayedOwnerRead!.future;
          final decoded = jsonDecode(response.body);
          return json(
              decoded is List
                  ? (decoded.isEmpty ? {'user_id': id} : decoded.first)
                  : decoded,
              response.statusCode);
        }
        if (schemaMissing) {
          return json({'message': 'PRIVATE_SENTINEL', 'code': 'PGRST202'}, 404);
        }
        if (failRead) {
          return json({'message': 'PRIVATE_SENTINEL', 'code': 'network'}, 503);
        }
        return json({'user_id': id, ...?rows[id]});
      case '/rest/v1/rpc/save_learner_setup':
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        final action = args['p_action'] as String;
        if (action == 'draft') {
          draftSaves++;
        } else {
          saves++;
        }
        final id = args['p_expected_user_id'] as String;
        final row = rows.putIfAbsent(id, () => _row(id));
        final responses = Map<String, dynamic>.from(args['p_responses'] as Map);
        final skipped = List<String>.from(args['p_skipped_questions'] as List);
        final operation = "${args['p_draft_id']}:$action";
        if (persistSave && row['survey_operation_id'] != operation) {
          if ((row['survey_revision'] ?? 0) != args['p_expected_revision']) {
            return json({'message': 'stale revision', 'code': '40001'}, 409);
          }
          row.addAll({
            'survey_draft_id': args['p_draft_id'],
            'survey_draft_responses': responses,
            'survey_skipped_questions': skipped,
            'survey_revision': (row['survey_revision'] as int? ?? 0) + 1,
            'survey_operation_id': operation,
            'survey_last_action': action,
            'onboarding_status': action == 'draft'
                ? 'in_progress'
                : action == 'skip'
                    ? 'skipped'
                    : 'completed',
          });
          if (action != 'draft') {
            row.addAll({
              'completed_draft_id': args['p_draft_id'],
              'responses': responses,
              'preferred_skills': !responses.containsKey('practice_priority')
                  ? null
                  : responses['practice_priority'] == 'no_preference'
                      ? []
                      : [responses['practice_priority']],
              'study_minutes': responses['time'] is String
                  ? int.parse((responses['time'] as String).split(' ').first)
                  : null,
              'onboarding_completed_at': '2026-12-18T00:00:00Z',
            });
          }
        }
        if (failReadAfterSave) failRead = true;
        return http.Response('', 204, request: request);
      case '/rest/v1/rpc/accept_learner_consent':
        consentWrites++;
        final id =
            (jsonDecode(request.body) as Map)['p_expected_user_id'] as String;
        rows.putIfAbsent(id, () => _row(id)).addAll({
          'terms_version': 1,
          'privacy_policy_version': 1,
          'terms_accepted_at': '2026-12-18T00:00:00Z',
          'privacy_accepted_at': '2026-12-18T00:00:00Z',
          'age_declaration': LearnerSetup.ageDeclaration,
          'age_declaration_at': '2026-12-18T00:00:00Z',
        });
        return http.Response('', 204, request: request);
      case '/rest/v1/rpc/sync_learner_profile':
        profileSyncs++;
        profileSyncBody = request.body;
        return failProfileSync
            ? json({'message': 'PRIVATE_SENTINEL', 'code': 'PGRST202'}, 404)
            : http.Response('', 204, request: request);
      default:
        return json([]);
    }
  }
}

class _DelayedProfileCleanup extends AuthService {
  _DelayedProfileCleanup(SupabaseClient client) : super(client: client);
  Completer<void>? cleanup;
  @override
  Future<void> clearProfilePresentation() =>
      cleanup?.future ?? super.clearProfilePresentation();
}
