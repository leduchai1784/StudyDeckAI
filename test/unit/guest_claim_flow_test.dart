import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/app_router.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_summary_screen.dart';
import 'package:studydeck_ai/services/auth_service.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/shared/widgets/app_back_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _a = '22222222-2222-4222-8222-222222222222';
const _b = '33333333-3333-4333-8333-333333333333';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Fixture f;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    f = _Fixture();
    await f.setup.refresh();
    await _answers(f.survey);
  });
  tearDown(() async {
    f.setup.dispose();
    f.survey.dispose();
    await f.client.dispose();
  });

  Future<void> waitForSetup(SetupStatus status) async {
    if (f.setup.status == status) return;
    final reached = Completer<void>();
    void listener() {
      if (reached.isCompleted) return;
      if (f.setup.status == status) reached.complete();
      if (f.setup.status == SetupStatus.error) {
        reached.completeError(TestFailure('Unexpected setup error'));
      }
    }

    f.setup.addListener(listener);
    try {
      listener();
      await reached.future;
    } finally {
      f.setup.removeListener(listener);
    }
  }

  GoRouter summaryRouter({String initial = '/setup-conflict'}) => GoRouter(
        initialLocation: initial,
        refreshListenable: f.setup,
        redirect: (context, state) => AppRouter.redirectFor(
          f.setup,
          state.matchedLocation,
          editing: state.uri.queryParameters['edit'] == 'true',
        ),
        routes: [
          GoRoute(
            path: SurveyStep.resultPath,
            builder: (_, __) => SurveySummaryScreen(setup: f.setup),
          ),
          for (final path in [
            '/setup-conflict',
            '/setup-loading',
            '/setup-error',
            '/consent',
            '/onboarding',
            '/entry-check',
            '/',
            ...SurveyStep.values.map((step) => step.path),
          ])
            GoRoute(
              path: path,
              builder: (_, state) => Scaffold(
                body: Text(
                  'route:$path${state.uri.queryParameters['edit'] == 'true' ? '?edit=true' : ''}',
                ),
              ),
            ),
        ],
      );

  // The Google-first contract intentionally does not import or show guest
  // answers. Exercise legacy claim separately in SurveyService, and exercise
  // the real Summary routing with an authenticated account draft.
  Future<OnboardingDraft> openAccountDraft({bool partial = false}) async {
    await f.login(_a, consent: true);
    await _answers(f.survey);
    if (partial) await f.survey.setAnswer(SurveyStep.priority, '', '');
    return f.survey.draft!;
  }

  Future<void> closeRouter(WidgetTester tester, GoRouter router) async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await tester.runAsync(
      () => f.client.auth.signOut(scope: SignOutScope.local),
    );
    await tester.pump();
  }

  testWidgets('Google account never sees a previously prepared guest summary', (
    tester,
  ) async {
    final guest = f.survey.guestDraft!;
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    expect(f.setup.status, SetupStatus.survey);
    expect(
      AppRouter.redirectFor(f.setup, SurveyStep.resultPath),
      SurveyStep.goal.path,
    );
    final router = summaryRouter(initial: SurveyStep.resultPath);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.byType(SurveySummaryScreen), findsNothing);
    expect(find.text('route:${SurveyStep.goal.path}'), findsOneWidget);
    expect(find.text(guest.displayAnswer(SurveyStep.goal)!), findsNothing);
    expect(f.survey.draft, isNull);
    expect(f.saves, isEmpty);
    await closeRouter(tester, router);
  });

  testWidgets('account summary edit does not save until explicit completion', (
    tester,
  ) async {
    final draft = (await tester.runAsync(openAccountDraft))!;
    final router = summaryRouter(initial: SurveyStep.resultPath);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mục tiêu học tập'));
    await tester.pumpAndSettle();
    expect(f.survey.draft?.id, draft.id);
    expect(
      find.text('route:${SurveyStep.goal.path}?edit=true'),
      findsOneWidget,
    );
    expect(f.saves, isEmpty);
    router.go(SurveyStep.resultPath);
    await tester.pumpAndSettle();
    final complete = find.text('Hoàn tất khảo sát');
    await tester.ensureVisible(complete);
    await tester.runAsync(() async {
      await tester.tap(complete);
      await waitForSetup(SetupStatus.ready);
    });
    await tester.pumpAndSettle();
    expect(f.saves, hasLength(1));
    expect(f.saves.single['p_draft_id'], draft.id);
    expect(f.saves.single['p_expected_user_id'], _a);
    await closeRouter(tester, router);
  });

  testWidgets(
    'account draft survives a delayed profile refresh with stale answers',
    (tester) async {
      final draft = (await tester.runAsync(openAccountDraft))!;
      final router = summaryRouter(initial: SurveyStep.resultPath);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      late Future<void> refresh;
      await tester.runAsync(() async {
        f.rows[_a]!['responses'] = {'goal': 'Older server answer'};
        f.readGate = Completer<void>();
        f.readEntered = Completer<void>();
        refresh = f.setup.refresh();
        await Future.any([f.readEntered!.future, refresh]);
        expect(f.readEntered!.isCompleted, isTrue);
      });
      await tester.pumpAndSettle();
      expect(find.text('route:/setup-loading'), findsOneWidget);
      await tester.runAsync(() async {
        f.readGate!.complete();
        await refresh;
      });
      await tester.pumpAndSettle();
      expect(find.byType(SurveySummaryScreen), findsOneWidget);
      expect(f.survey.draft?.id, draft.id);
      expect(f.survey.draft?.responses, draft.responses);
      expect(f.saves, isEmpty);
      await closeRouter(tester, router);
    },
  );

  testWidgets('partial account resume survives a delayed profile read', (
    tester,
  ) async {
    final draft = (await tester.runAsync(
      () => openAccountDraft(partial: true),
    ))!;
    final router = summaryRouter(initial: SurveyStep.resultPath);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('route:${SurveyStep.priority.path}'), findsOneWidget);
    late Future<void> refresh;
    await tester.runAsync(() async {
      f.readGate = Completer<void>();
      f.readEntered = Completer<void>();
      refresh = f.setup.refresh();
      await Future.any([f.readEntered!.future, refresh]);
      expect(f.readEntered!.isCompleted, isTrue);
    });
    await tester.pumpAndSettle();
    expect(find.text('route:/setup-loading'), findsOneWidget);
    await tester.runAsync(() async {
      f.readGate!.complete();
      await refresh;
    });
    await tester.pumpAndSettle();
    expect(find.text('route:${SurveyStep.priority.path}'), findsOneWidget);
    expect(f.survey.draft?.id, draft.id);
    expect(f.saves, isEmpty);
    await closeRouter(tester, router);
  });

  testWidgets(
    'account summary CTA saves only the explicit confirmed account draft',
    (tester) async {
      final guest = f.survey.guestDraft!;
      final draft = (await tester.runAsync(() async {
        await openAccountDraft();
        await f.survey.answer(
          SurveyStep.time,
          OnboardingQuestion.forStep(SurveyStep.time).options.last,
          '',
        );
        return f.survey.draft!;
      }))!;
      final router = summaryRouter(initial: SurveyStep.resultPath);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(f.saves, isEmpty);
      final complete = find.text('Hoàn tất khảo sát');
      await tester.ensureVisible(complete);
      await tester.runAsync(() async {
        await tester.tap(complete);
        await waitForSetup(SetupStatus.ready);
      });
      await tester.pumpAndSettle();
      expect(f.saves, hasLength(1));
      expect(f.saves.single['p_draft_id'], draft.id);
      expect(f.saves.single['p_draft_id'], isNot(guest.id));
      expect(f.saves.single['p_responses'], draft.responses);
      expect(f.survey.guestDraft, isNull);
      expect(router.routeInformationProvider.value.uri.path, '/');
      await closeRouter(tester, router);
    },
  );

  test(
    'explicit same-session claim moves the exact guest snapshot once locally',
    () async {
      await f.survey.prepareGoogle(fromSurvey: true);
      final guest = f.survey.guestDraft!;
      expect(f.survey.draft?.id, guest.id);
      expect(f.client.auth.currentUser, isNull);
      expect(f.saves, isEmpty);
      // Service-level legacy operation, not an implicit sign-in/route action.
      f.survey.selectAccount(_a);
      for (var i = 0; i < 2; i++) {
        await f.survey.claimGuestDraft(
          _a,
          expectedDraft: guest,
          isCurrent: () => f.survey.selectedAccountId == _a,
        );
      }
      expect(f.survey.draft?.id, guest.id);
      expect(f.survey.draft?.responses, guest.responses);
      expect(f.survey.draft?.status, DraftStatus.pendingSync);
      expect(f.survey.guestDraft, isNull);
      expect(f.saves, isEmpty);
    },
  );

  test(
    'explicit partial guest claim resumes the missing step locally',
    () async {
      await f.survey.setAnswer(SurveyStep.priority, '', '');
      final guest = f.survey.guestDraft!;
      expect(guest.complete, isFalse);
      f.survey.selectAccount(_a);
      await f.survey.claimGuestDraft(_a);
      expect(f.survey.draft?.id, guest.id);
      expect(f.survey.draft?.responses, guest.responses);
      expect(f.survey.resumePath, SurveyStep.priority.path);
      expect(f.survey.guestDraft, isNull);
      expect(f.saves, isEmpty);
    },
  );

  testWidgets('summary back keeps the account draft and does not submit', (
    tester,
  ) async {
    final draft = (await tester.runAsync(openAccountDraft))!;
    final router = summaryRouter(initial: SurveyStep.resultPath);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppBackButton));
    await tester.pumpAndSettle();
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft?.id, draft.id);
    expect(f.survey.draft?.responses, draft.responses);
    expect(f.saves, isEmpty);
    expect(
      router.routeInformationProvider.value.uri.path,
      SurveyStep.priority.path,
    );
    expect(find.byType(SurveySummaryScreen), findsNothing);
    await closeRouter(tester, router);
  });

  testWidgets(
    'existing account draft recovers its answers without guest overwrite',
    (tester) async {
      late OnboardingDraft account;
      late OnboardingDraft guest;
      await tester.runAsync(() async {
        guest = f.survey.guestDraft!;
        final saved = SurveyService.isolated()..selectAccount(_a);
        await _answers(saved);
        await saved.answer(
          SurveyStep.time,
          OnboardingQuestion.forStep(SurveyStep.time).options.last,
          '',
        );
        account = saved.draft!;
        f.seedServerDraft(account);
        await f.survey.prepareGoogle(fromSurvey: true);
        await f.login(_a, consent: true);
        saved.dispose();
      });
      final router = summaryRouter(initial: SurveyStep.resultPath);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(f.setup.status, SetupStatus.survey);
      expect(f.survey.draft?.id, account.id);
      expect(f.survey.draft?.responses, account.responses);
      expect(f.survey.draft?.id, isNot(guest.id));
      expect(
        find.text(account.displayAnswer(SurveyStep.time)!),
        findsOneWidget,
      );
      expect(f.saves, isEmpty);
      await closeRouter(tester, router);
    },
  );

  test(
    'live Google records consent before explicit account survey submission',
    () async {
      final guest = f.survey.guestDraft!;
      await f.begin();
      await f.login(_a);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.consentWrites, 1);
      expect(f.saves, isEmpty);
      expect(f.survey.draft, isNull);
      await _answers(f.survey);
      final draft = f.survey.draft!;
      await f.setup.submitSurvey();
      expect(f.setup.status, SetupStatus.ready);
      expect(f.saves.single['p_draft_id'], draft.id);
      expect(draft.id, isNot(guest.id));
      expect(f.saves.single['p_responses'], draft.responses);
      expect(f.saves.single['p_expected_user_id'], _a);
      expect(f.saves.single['p_replace'], false);
      expect(f.events.indexOf('consent'), lessThan(f.events.indexOf('save')));
      await Future.wait([f.setup.refresh(), f.setup.refresh()]);
      expect(f.saves, hasLength(1));
    },
  );

  test(
    'queued guest edit invalidates exact draft claim inside mutation',
    () async {
      await f.survey.prepareGoogle(fromSurvey: true);
      final expected = f.survey.guestDraft!;
      final edit = f.survey.answer(
        SurveyStep.time,
        OnboardingQuestion.forStep(SurveyStep.time).options.last,
        '',
      );
      final claim = f.survey.claimGuestDraft(
        _a,
        expectedDraft: expected,
        isCurrent: () => true,
      );
      await Future.wait([edit, claim]);
      expect(f.survey.guestDraft!.id, isNot(expected.id));
      f.survey.selectAccount(_a);
      expect(f.survey.draft, isNull);
    },
  );

  test('queued claim checks current owner at mutation execution', () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    final expected = f.survey.guestDraft!;
    var current = true;
    final claim = f.survey.claimGuestDraft(
      _a,
      expectedDraft: expected,
      isCurrent: () => current,
    );
    current = false;
    await claim;
    expect(f.survey.guestDraft?.id, expected.id);
    f.survey.selectAccount(_a);
    expect(f.survey.draft, isNull);
  });

  test('explicit claim cannot replace an existing same-owner draft', () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    final guest = f.survey.guestDraft!;
    f.survey.selectAccount(_a);
    await f.survey.answer(
      SurveyStep.goal,
      OnboardingQuestion.forStep(SurveyStep.goal).options.last,
      '',
    );
    final account = f.survey.draft!;
    await f.survey.claimGuestDraft(
      _a,
      expectedDraft: guest,
      isCurrent: () => f.survey.selectedAccountId == _a,
    );
    expect(f.survey.draft?.id, account.id);
    expect(f.survey.draft?.responses, account.responses);
    expect(f.survey.guestDraft?.id, guest.id);
    expect(f.saves, isEmpty);
  });

  test(
    'existing unfinished server answers remain authoritative after Google',
    () async {
      final goal = OnboardingQuestion.forStep(SurveyStep.goal).options.last;
      f.rows[_a] = _row(_a, consent: true)
        ..addAll({
          'survey_draft_id': 'existing',
          'survey_draft_responses': {'goal': goal},
          'onboarding_status': 'in_progress',
          'survey_revision': 3,
        });
      final before = jsonEncode(f.rows[_a]);
      await f.begin();
      await f.login(_a);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.survey.draft?.id, 'existing');
      expect(f.survey.draft?.responses, {'goal': goal});
      expect(f.survey.resumePath, SurveyStep.level.path);
      expect(f.saves, isEmpty);
      expect(jsonEncode(f.rows[_a]), before);
    },
  );

  test('a new process cannot recover a pending guest draft', () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    expect(f.survey.guestDraft?.status, DraftStatus.pendingAuthentication);
    f.replaceSurvey(SurveyService.isolated());
    await f.setup.refresh();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft, isNull);
    expect(f.survey.draft, isNull);
  });

  test('welcome login does not authorize completed guest adoption', () async {
    await f.setup.beginGoogle(AuthEntryPoint.welcomeLogin);
    expect(f.survey.guestDraft?.complete, isTrue);
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.setup.awaitingWelcomeContinue, isTrue);
    expect(f.saves, isEmpty);
    expect(f.survey.draft, isNull);
  });

  test(
    'cancelled attempt preserves guest until callback but cannot import it',
    () async {
      final id = f.survey.guestDraft!.id;
      await f.begin();
      f.setup.returnedWithoutAuthentication();
      expect(f.survey.guestDraft?.id, id);
      await f.login(_a, consent: true);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.survey.draft, isNull);
      expect(f.saves, isEmpty);
    },
  );

  test(
    'late Google callback after cancellation cannot accept consent',
    () async {
      await f.begin();
      f.setup.returnedWithoutAuthentication();
      await f.login(_a);
      expect(f.setup.status, SetupStatus.consent);
      expect(f.consentWrites, 0);
      expect(f.saves, isEmpty);
      expect(f.survey.draft, isNull);
    },
  );

  test(
    'cancellation during draft preparation cannot recreate live intent',
    () async {
      final gated = _PreparingSurvey();
      f.replaceSurvey(gated);
      await f.setup.refresh();
      await _answers(gated);
      final launch = f.begin();
      await Future.any([gated.entered.future, launch]);
      expect(gated.entered.isCompleted, isTrue);
      f.setup.returnedWithoutAuthentication();
      gated.release.complete();
      await launch;
      expect(f.auth.launches, 0);
      expect(gated.guestDraft?.complete, isTrue);
      await f.login(_a, consent: true);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.survey.draft, isNull);
      expect(f.saves, isEmpty);
    },
  );

  test(
    'failed launcher invalidates intent but preserves answers until login',
    () async {
      f.auth.success = false;
      final id = f.survey.guestDraft!.id;
      await f.begin();
      expect(f.survey.guestDraft?.id, id);
      expect(f.setup.oauthBusy, isFalse);
      await f.login(_a, consent: true);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.saves, isEmpty);
      expect(f.survey.draft, isNull);
    },
  );

  test('different complete draft during OAuth is not imported', () async {
    await f.begin();
    final id = f.survey.guestDraft!.id;
    await f.survey.answer(
      SurveyStep.time,
      OnboardingQuestion.forStep(SurveyStep.time).options.last,
      '',
    );
    await f.survey.prepareGoogle(fromSurvey: true);
    expect(f.survey.guestDraft!.id, isNot(id));
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft, isNull);
    expect(f.saves, isEmpty);
  });

  test(
    'incomplete guest draft cannot gain automatic claim authority',
    () async {
      await f.survey.setAnswer(SurveyStep.priority, '', '');
      await f.begin();
      expect(f.survey.guestDraft?.complete, false);
      await f.login(_a, consent: true);
      expect(f.setup.status, SetupStatus.survey);
      expect(f.saves, isEmpty);
      expect(f.survey.draft, isNull);
    },
  );

  test(
    'completed account keeps its server profile and is not overwritten',
    () async {
      f.rows[_a] = _row(_a, consent: true)
        ..addAll({
          'onboarding_completed_at': '2026-01-01T00:00:00Z',
          'completed_draft_id': 'established',
          'responses': {'goal': 'existing'},
        });
      final before = jsonEncode(f.rows[_a]);
      await f.begin();
      await f.login(_a);
      expect(f.setup.status, SetupStatus.ready);
      expect(f.saves, isEmpty);
      expect(jsonEncode(f.rows[_a]), before);
      expect(f.survey.draft, isNull);
    },
  );

  test('server-verified prior learning never auto overwrites setup', () async {
    f.rows[_a] = _row(_a, consent: true)..['verified_learning_progress'] = true;
    final before = jsonEncode(f.rows[_a]);
    await f.begin();
    await f.login(_a);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, isEmpty);
    expect(jsonEncode(f.rows[_a]), before);
    expect(f.survey.draft, isNull);
  });

  test(
    'established same-account draft takes precedence without guest overwrite',
    () async {
      final goal = OnboardingQuestion.forStep(SurveyStep.goal).options.last;
      await f.login(_a, consent: true);
      await _answers(f.survey);
      await f.survey.answer(SurveyStep.goal, goal, '');
      final existing = f.survey.draft!;
      f.rows[_a]!['responses'] = {'goal': 'Stale and different'};
      await f.setup.refresh();
      expect(f.setup.status, SetupStatus.survey);
      expect(f.survey.draft?.id, existing.id);
      expect(f.survey.draft?.responses, existing.responses);
      expect(f.saves, isEmpty);
    },
  );

  test('unconfirmed consent acknowledgement cannot claim or save', () async {
    f.persistConsent = false;
    await f.begin();
    await f.login(_a);
    expect(f.saves, isEmpty);
    expect(f.consentWrites, 1);
    expect(f.survey.guestDraft, isNotNull);
    expect(f.survey.draft, isNull);
    expect(f.setup.status, SetupStatus.consent);
  });

  test(
      'failed save retries the same-owner account draft without creating a second draft',
      () async {
    final guest = f.survey.guestDraft!.id;
    await f.begin();
    await f.login(_a, consent: true);
    await _answers(f.survey);
    final draft = f.survey.draft!.id;
    expect(draft, isNot(guest));
    f.failSave = true;
    await f.setup.submitSurvey();
    expect(f.setup.status, SetupStatus.error);
    expect(f.survey.draft?.id, draft);
    expect(f.survey.draft?.status, DraftStatus.pendingSync);
    expect(f.rows[_a]!['onboarding_completed_at'], isNull);
    final failedAttempts = f.saves.length;
    f.failSave = false;
    await f.setup.retry();
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, hasLength(failedAttempts + 1));
    expect(f.saves.map((args) => args['p_draft_id']).toSet(), {draft});
    expect(f.saves.map((args) => args['p_expected_user_id']).toSet(), {_a});
    expect(f.rows[_a]!['survey_revision'], 1);
  });

  test('account switch while A profile pending cannot claim for B', () async {
    await f.begin();
    f.rows[_a] = _row(_a, consent: true);
    f.rows[_b] = _row(_b, consent: true);
    final beforeA = Map.of(f.rows[_a]!);
    final beforeB = Map.of(f.rows[_b]!);
    final gate = f.readGate = Completer<void>();
    final entered = f.readEntered = Completer<void>();
    final a = f.login(_a);
    try {
      // If the route changes or fails before making the expected RPC, fail
      // here instead of waiting for an uncompleted mock gate until timeout.
      await Future.any([entered.future, a]);
      expect(entered.isCompleted, isTrue);
      await f.login(_b);
      expect(f.setup.accountId, _b);
      expect(f.setup.status, SetupStatus.survey);
    } finally {
      gate.complete();
      await a;
    }
    expect(f.setup.accountId, _b);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.saves, isEmpty);
    expect(f.survey.draft, isNull);
    expect(f.survey.guestDraft, isNull);
    expect(f.rows[_a], beforeA);
    expect(f.rows[_b], beforeB);
  });
}

Future<void> _answers(SurveyService survey) async {
  for (final step in SurveyStep.values) {
    await survey.answer(
      step,
      OnboardingQuestion.forStep(
        step,
        goal: OnboardingQuestion.forStep(SurveyStep.goal).options.first,
      ).options.first,
      '',
    );
  }
  expect(survey.draft!.complete, true);
}

Map<String, dynamic> _row(String id, {bool consent = false}) => {
      'user_id': id,
      if (consent) ...{
        'terms_version': 1,
        'privacy_policy_version': 1,
        'terms_accepted_at': '2026-01-01T00:00:00Z',
        'privacy_accepted_at': '2026-01-01T00:00:00Z',
        'age_declaration': LearnerSetup.ageDeclaration,
        'age_declaration_at': '2026-01-01T00:00:00Z',
      },
    };

class _PreparingSurvey extends SurveyService {
  _PreparingSurvey() : super.isolated();
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> prepareGoogle({required bool fromSurvey}) async {
    await super.prepareGoogle(fromSurvey: fromSurvey);
    if (fromSurvey) {
      entered.complete();
      await release.future;
    }
  }
}

class _LaunchAuth extends AuthService {
  _LaunchAuth(SupabaseClient client) : super(client: client);
  bool success = true;
  int launches = 0;
  @override
  Future<Map<String, dynamic>> signInWithGoogle() async {
    launches++;
    return {'success': success, 'message': 'Cancelled'};
  }
}

class _Fixture {
  _Fixture() {
    client = SupabaseClient(
      'http://localhost:54321',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(_request),
    );
    auth = _LaunchAuth(client);
    setup = LearnerSetup(client, survey, auth);
  }
  late final SupabaseClient client;
  late final _LaunchAuth auth;
  SurveyService survey = SurveyService.isolated();
  late LearnerSetup setup;
  final rows = <String, Map<String, dynamic>>{};
  final saves = <Map<String, dynamic>>[];
  final events = <String>[];
  int consentWrites = 0;
  bool persistConsent = true, failSave = false;
  Completer<void>? readGate, readEntered;

  void replaceSurvey(SurveyService next) {
    setup.dispose();
    survey.dispose();
    survey = next;
    setup = LearnerSetup(client, survey, auth);
  }

  void seedServerDraft(OnboardingDraft draft) {
    rows[_a] = _row(_a, consent: true)
      ..addAll({
        'survey_draft_id': draft.id,
        'survey_draft_responses': draft.responses,
        'onboarding_status': 'in_progress',
        'survey_revision': 1,
      });
  }

  Future<void> begin() => setup.beginGoogle(
        AuthEntryPoint.onboardingCompleted,
        acceptedConsent: true,
      );

  Future<void> login(String id, {bool consent = false}) async {
    rows.putIfAbsent(id, () => _row(id, consent: consent));
    final exp =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    await client.auth.setInitialSession(
      jsonEncode({
        'access_token': '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({
              'sub': id,
              'exp': exp
            })}.signature',
        'refresh_token': 'test-refresh-$id',
        'token_type': 'bearer',
        'expires_at': exp,
        'expires_in': 3600,
        'user': {
          'id': id,
          'email': 'learner@example.test',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {'provider': 'google'},
          'user_metadata': {},
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);
    await setup.refresh();
  }

  Future<http.Response> _request(http.Request request) async {
    http.Response json(Object value, [int status = 200]) => http.Response(
          jsonEncode(value),
          status,
          headers: {'content-type': 'application/json'},
          request: request,
        );
    switch (request.url.path) {
      case '/rest/v1/rpc/get_learner_setup':
        expect(request.method, 'POST');
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        final id = args['p_expected_user_id'] as String;
        expect(args.keys, ['p_expected_user_id']);
        expect(id, client.auth.currentUser?.id);
        final snapshot = {'user_id': id, ...?rows[id]};
        if (id == _a && readGate != null) {
          if (!readEntered!.isCompleted) readEntered!.complete();
          await readGate!.future;
        }
        return json(snapshot);
      case '/rest/v1/rpc/accept_learner_consent':
        consentWrites++;
        events.add('consent');
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        final id = args['p_expected_user_id'] as String;
        expect(request.method, 'POST');
        expect(id, client.auth.currentUser?.id);
        expect(args, {
          'p_expected_user_id': id,
          'p_terms_version': LearnerSetup.termsVersion,
          'p_privacy_version': LearnerSetup.privacyVersion,
          'p_age_declaration': LearnerSetup.ageDeclaration,
        });
        if (persistConsent) {
          rows[id] = {...?rows[id], ..._row(id, consent: true)};
        }
        return http.Response('', 204, request: request);
      case '/rest/v1/rpc/save_learner_setup':
        expect(request.method, 'POST');
        events.add('save');
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        final id = args['p_expected_user_id'] as String;
        expect(id, client.auth.currentUser?.id);
        saves.add(args);
        if (failSave) {
          return json({'message': 'unavailable', 'code': '503'}, 503);
        }
        final row = rows[id]!;
        final action = args['p_action'] as String;
        final draftId = args['p_draft_id'] as String;
        final operation = '$draftId:$action';
        if (row['survey_operation_id'] == operation) {
          return http.Response('', 204, request: request);
        }
        if ((row['survey_revision'] ?? 0) != args['p_expected_revision']) {
          return json({'message': 'stale revision', 'code': '40001'}, 409);
        }
        final responses = args['p_responses'] as Map<String, dynamic>;
        final priority = responses['practice_priority'];
        final time = responses['time'] as String?;
        row.addAll({
          'survey_draft_id': draftId,
          'survey_draft_responses': responses,
          'survey_skipped_questions': args['p_skipped_questions'],
          'survey_revision': (row['survey_revision'] as int? ?? 0) + 1,
          'survey_operation_id': operation,
          'survey_last_action': action,
          'onboarding_status': action == 'draft'
              ? 'in_progress'
              : action == 'skip'
                  ? 'skipped'
                  : 'completed',
          if (action != 'draft') ...{
            'completed_draft_id': draftId,
            'responses': responses,
            'study_minutes':
                time == null ? null : int.parse(time.split(' ').first),
            'preferred_skills': priority == null
                ? null
                : priority == 'no_preference'
                    ? []
                    : [priority],
            'onboarding_completed_at': '2026-01-01T00:00:00Z',
          },
        });
        return http.Response('', 204, request: request);
      case '/auth/v1/logout':
        return http.Response('', 204, request: request);
      default:
        return json({
          'message': 'Unmocked test endpoint',
          'code': 'PGRST202',
        }, 404);
    }
  }
}
