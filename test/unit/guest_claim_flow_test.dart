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
    await f.client.dispose();
  });

  Future<void> settleSetup(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 2000 && f.setup.status == SetupStatus.loading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    });
    await tester.pumpAndSettle();
    expect(f.setup.status, isNot(SetupStatus.loading));
  }

  GoRouter summaryRouter() => GoRouter(
        initialLocation: '/setup-conflict',
        refreshListenable: f.setup,
        redirect: (context, state) => AppRouter.redirectFor(
            f.setup, state.matchedLocation,
            editing: state.uri.queryParameters['edit'] == 'true'),
        routes: [
          GoRoute(
              path: SurveyStep.resultPath,
              builder: (_, __) => SurveySummaryScreen(setup: f.setup)),
          for (final path in [
            '/setup-conflict',
            '/setup-loading',
            '/setup-error',
            '/consent',
            '/entry-check',
            '/',
            ...SurveyStep.values.map((step) => step.path),
          ])
            GoRoute(
                path: path,
                builder: (_, state) => Scaffold(
                    body: Text(
                        'route:$path${state.uri.queryParameters['edit'] == 'true' ? '?edit=true' : ''}'))),
        ],
      );

  testWidgets('restored guest routes to summary details without old claim UI',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(AppRouter.redirectFor(f.setup, '/setup-conflict'),
        SurveyStep.resultPath);
    expect(AppRouter.redirectFor(f.setup, SurveyStep.resultPath), isNull);
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.byType(SurveySummaryScreen), findsOneWidget);
    expect(find.text('Kết quả khảo sát của bạn'), findsOneWidget);
    for (final step in SurveyStep.values) {
      expect(find.text(guest.displayAnswer(step)!), findsOneWidget);
    }
    expect(find.textContaining('Lưu kết quả khảo sát'), findsNothing);
    expect(find.text('Lưu kết quả khảo sát?'), findsNothing);
    expect(find.text('Tiếp tục với kết quả này'), findsNothing);
    expect(find.text('Để kết quả trên thiết bị'), findsNothing);
    expect(f.saves, isEmpty);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets('restored summary edit does not save until explicit completion',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('Mục tiêu học tập')));
    await settleSetup(tester);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft?.id, guest.id);
    expect(f.survey.draft?.status, DraftStatus.completed);
    expect(f.saves, isEmpty);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        SurveyStep.goal.path);
    expect(
        find.text('route:${SurveyStep.goal.path}?edit=true'), findsOneWidget);
    router.go(SurveyStep.resultPath);
    await tester.pumpAndSettle();
    expect(f.saves, isEmpty);
    final complete = find.text('Hoàn thành khảo sát');
    await tester.ensureVisible(complete);
    await tester.runAsync(() => tester.tap(complete));
    await settleSetup(tester);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, hasLength(1));
    expect(f.saves.single['p_draft_id'], guest.id);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets(
      'restored edit survives loading route during delayed profile read',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      f.readGate = Completer<void>();
      f.readEntered = Completer<void>();
      await tester.tap(find.text('Mục tiêu học tập'));
      await f.readEntered!.future;
    });
    await tester.pumpAndSettle();
    expect(find.text('route:/setup-loading'), findsOneWidget);
    f.readGate!.complete();
    await settleSetup(tester);
    expect(f.saves, isEmpty);
    expect(
        find.text('route:${SurveyStep.goal.path}?edit=true'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets(
      'partial resume survives loading route during delayed profile read',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.setAnswer(SurveyStep.priority, '', '');
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final resume = find.text('Tiếp tục khảo sát');
    await tester.ensureVisible(resume);
    await tester.runAsync(() async {
      f.readGate = Completer<void>();
      f.readEntered = Completer<void>();
      await tester.tap(resume);
      await f.readEntered!.future;
    });
    await tester.pumpAndSettle();
    expect(find.text('route:/setup-loading'), findsOneWidget);
    f.readGate!.complete();
    await settleSetup(tester);
    expect(f.saves, isEmpty);
    expect(f.survey.draft?.id, guest.id);
    expect(find.text('route:${SurveyStep.priority.path}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets('summary complete CTA explicitly claims and saves restored guest',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(f.saves, isEmpty);
    final complete = find.text('Hoàn thành khảo sát');
    await tester.ensureVisible(complete);
    await tester.runAsync(() => tester.tap(complete));
    await settleSetup(tester);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, hasLength(1));
    expect(f.saves.single['p_draft_id'], guest.id);
    expect(f.saves.single['p_responses'], guest.responses);
    expect(f.survey.guestDraft, isNull);
    expect(router.routeInformationProvider.value.uri.path, '/entry-check');
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets('summary partial CTA claims guest and resumes missing question',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.setAnswer(SurveyStep.priority, '', '');
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Lưu kết quả khảo sát'), findsNothing);
    final resume = find.text('Tiếp tục khảo sát');
    await tester.ensureVisible(resume);
    await tester.runAsync(() => tester.tap(resume));
    await settleSetup(tester);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft?.id, guest.id);
    expect(f.survey.draft?.responses, guest.responses);
    expect(f.survey.guestDraft, isNull);
    expect(f.saves, isEmpty);
    expect(router.routeInformationProvider.value.uri.path,
        SurveyStep.priority.path);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets('summary back keeps guest on device and resumes account',
      (tester) async {
    await tester.runAsync(() async {
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final guest = f.survey.guestDraft!;
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byType(AppBackButton)));
    await settleSetup(tester);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.guestDraft?.id, guest.id);
    expect(f.survey.guestDraft?.responses, guest.responses);
    expect(f.saves, isEmpty);
    expect(router.routeInformationProvider.value.uri.path,
        isNot('/setup-conflict'));
    expect(find.byType(SurveySummaryScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  testWidgets('existing account draft recovers its answers and keeps guest',
      (tester) async {
    late OnboardingDraft account;
    late OnboardingDraft guest;
    await tester.runAsync(() async {
      guest = f.survey.guestDraft!;
      f.survey.selectAccount(_a);
      await _answers(f.survey);
      await f.survey.answer(SurveyStep.time,
          OnboardingQuestion.forStep(SurveyStep.time).options.last, '');
      account = f.survey.draft!;
      f.survey.selectAccount(null);
      await f.survey.prepareGoogle(fromSurvey: true);
      await f.login(_a, consent: true);
    });
    final router = summaryRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft?.id, account.id);
    expect(f.survey.draft?.responses, account.responses);
    expect(f.survey.guestDraft?.id, guest.id);
    expect(find.text(account.displayAnswer(SurveyStep.time)!), findsOneWidget);
    expect(find.text('Lưu kết quả khảo sát'), findsNothing);
    expect(f.saves, isEmpty);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    await f.client.auth.signOut(scope: SignOutScope.local);
    await tester.pump();
  });

  test('live survey Google saves exact draft once after server consent',
      () async {
    final draft = f.survey.guestDraft!;
    await f.begin();
    await f.login(_a);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.consentWrites, 1);
    expect(f.saves.single['p_draft_id'], draft.id);
    expect(f.saves.single['p_responses'], draft.responses);
    expect(f.saves.single['p_expected_user_id'], _a);
    expect(f.saves.single['p_replace'], false);
    expect(f.events.indexOf('consent'), lessThan(f.events.indexOf('save')));
    expect(f.survey.guestDraft, isNull);
    await Future.wait([f.setup.refresh(), f.setup.refresh()]);
    expect(f.saves, hasLength(1));
  });

  test('queued guest edit invalidates exact draft claim inside mutation',
      () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    final expected = f.survey.guestDraft!;
    final edit = f.survey.answer(SurveyStep.time,
        OnboardingQuestion.forStep(SurveyStep.time).options.last, '');
    final claim = f.survey
        .claimGuestDraft(_a, expectedDraft: expected, isCurrent: () => true);
    await Future.wait([edit, claim]);
    expect(f.survey.guestDraft!.id, isNot(expected.id));
    f.survey.selectAccount(_a);
    expect(f.survey.draft, isNull);
  });

  test('queued claim checks current owner at mutation execution', () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    final expected = f.survey.guestDraft!;
    var current = true;
    final claim = f.survey
        .claimGuestDraft(_a, expectedDraft: expected, isCurrent: () => current);
    current = false;
    await claim;
    expect(f.survey.guestDraft?.id, expected.id);
    f.survey.selectAccount(_a);
    expect(f.survey.draft, isNull);
  });

  test('existing unfinished server answers require explicit guest choice',
      () async {
    f.rows[_a] = _row(_a, consent: true)
      ..['responses'] = {'goal': 'Existing answer'};
    await f.begin();
    await f.login(_a);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
    expect(f.rows[_a]!['responses'], {'goal': 'Existing answer'});
    expect(f.survey.guestDraft, isNotNull);
  });

  test('persisted pendingAuthentication without live attempt asks claim',
      () async {
    await f.survey.prepareGoogle(fromSurvey: true);
    f.setup.dispose();
    f.survey = SurveyService.isolated();
    f.setup = LearnerSetup(f.client, f.survey, f.auth);
    await f.setup.refresh();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft, isNotNull);
  });

  test('welcome login does not authorize completed guest adoption', () async {
    final id = f.survey.guestDraft!.id;
    await f.setup.beginGoogle(AuthEntryPoint.welcomeLogin);
    await f.login(_a, consent: true);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft?.id, id);
  });

  test('cancelled attempt leaves delayed callback behind claim gate', () async {
    await f.begin();
    f.setup.returnedWithoutAuthentication();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
  });

  test('cancellation during draft preparation cannot recreate live intent',
      () async {
    f.setup.dispose();
    final gated = _PreparingSurvey();
    f.survey = gated;
    f.setup = LearnerSetup(f.client, gated, f.auth);
    await f.setup.refresh();
    final launch = f.begin();
    await gated.entered.future;
    f.setup.returnedWithoutAuthentication();
    gated.release.complete();
    await launch;
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
  });

  test('failed launcher invalidates intent but preserves answers', () async {
    f.auth.success = false;
    final id = f.survey.guestDraft!.id;
    await f.begin();
    await f.login(_a, consent: true);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft?.id, id);
  });

  test('different complete draft during OAuth still requires claim', () async {
    await f.begin();
    final id = f.survey.guestDraft!.id;
    await f.survey.answer(SurveyStep.time,
        OnboardingQuestion.forStep(SurveyStep.time).options.last, '');
    await f.survey.prepareGoogle(fromSurvey: true);
    expect(f.survey.guestDraft!.id, isNot(id));
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
  });

  test('incomplete draft cannot gain automatic claim authority', () async {
    await f.survey.setAnswer(SurveyStep.priority, '', '');
    await f.begin();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft?.complete, false);
  });

  test('completed account keeps server profile and guest draft', () async {
    f.rows[_a] = _row(_a, consent: true)
      ..addAll({
        'onboarding_completed_at': '2026-01-01T00:00:00Z',
        'completed_draft_id': 'established',
        'responses': {'goal': 'existing'}
      });
    final before = jsonEncode(f.rows[_a]);
    final guest = f.survey.guestDraft!.id;
    await f.begin();
    await f.login(_a);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, isEmpty);
    expect(jsonEncode(f.rows[_a]), before);
    expect(f.survey.guestDraft?.id, guest);
  });

  test('legacy completed account never auto overwrites setup', () async {
    f.rows[_a] = _row(_a, consent: true)..['legacy_learning'] = true;
    await f.begin();
    await f.login(_a);
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft, isNotNull);
  });

  test(
      'established account local draft takes precedence without guest overwrite',
      () async {
    f.survey.selectAccount(_a);
    await _answers(f.survey);
    final existing = f.survey.draft!.id;
    f.survey.selectAccount(null);
    await f.begin();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.survey);
    expect(f.survey.draft?.id, existing);
    expect(f.survey.guestDraft, isNotNull);
    expect(f.saves, isEmpty);
  });

  test('unconfirmed consent acknowledgement cannot claim or save', () async {
    f.persistConsent = false;
    await f.begin();
    await f.login(_a);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft, isNotNull);
    expect(f.survey.draft, isNull);
    expect(f.setup.status, SetupStatus.consent);
  });

  test('failed save retries the already claimed same-owner draft', () async {
    f.failSave = true;
    final draft = f.survey.guestDraft!.id;
    await f.begin();
    await f.login(_a, consent: true);
    expect(f.setup.status, SetupStatus.error);
    expect(f.survey.draft?.id, draft);
    expect(f.survey.draft?.status, DraftStatus.pendingSync);
    final failedAttempts = f.saves.length;
    f.failSave = false;
    await f.setup.retry();
    expect(f.setup.status, SetupStatus.ready);
    expect(f.saves, hasLength(failedAttempts + 1));
    expect(f.saves.map((args) => args['p_draft_id']).toSet(), {draft});
  });

  test('account switch while A profile pending cannot claim for B', () async {
    await f.begin();
    f.rows[_a] = _row(_a, consent: true);
    f.rows[_b] = _row(_b, consent: true);
    final gate = Completer<void>();
    final entered = Completer<void>();
    f.readGate = gate;
    f.readEntered = entered;
    final a = f.login(_a);
    await entered.future;
    await f.login(_b);
    gate.complete();
    await a;
    expect(f.setup.status, SetupStatus.claimDraft);
    expect(f.saves, isEmpty);
    expect(f.survey.guestDraft, isNotNull);
  });
}

Future<void> _answers(SurveyService survey) async {
  for (final step in SurveyStep.values) {
    await survey.answer(
        step,
        OnboardingQuestion.forStep(step,
                goal: OnboardingQuestion.forStep(SurveyStep.goal).options.first)
            .options
            .first,
        '');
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
  @override
  Future<Map<String, dynamic>> signInWithGoogle() async =>
      {'success': success, 'message': 'Cancelled'};
}

class _Fixture {
  _Fixture() {
    client = SupabaseClient('http://localhost:54321', 'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(_request));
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

  Future<void> begin() => setup.beginGoogle(AuthEntryPoint.onboardingCompleted,
      acceptedConsent: true);

  Future<void> login(String id, {bool consent = false}) async {
    rows.putIfAbsent(id, () => _row(id, consent: consent));
    final exp =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    await client.auth.setInitialSession(jsonEncode({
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
        'user_metadata': {}
      },
    }));
    await Future<void>.delayed(Duration.zero);
    await setup.refresh();
  }

  Future<http.Response> _request(http.Request request) async {
    http.Response json(Object value, [int status = 200]) =>
        http.Response(jsonEncode(value), status,
            headers: {'content-type': 'application/json'}, request: request);
    switch (request.url.path) {
      case '/rest/v1/learner_onboarding':
        final id =
            request.url.queryParameters['user_id']!.replaceFirst('eq.', '');
        final snapshot = rows[id] == null ? null : Map.of(rows[id]!);
        if (id == _a && readGate != null) {
          if (!readEntered!.isCompleted) readEntered!.complete();
          await readGate!.future;
        }
        return json([if (snapshot != null) snapshot]);
      case '/rest/v1/rpc/accept_learner_consent':
        consentWrites++;
        events.add('consent');
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        final id = args['p_expected_user_id'] as String;
        if (persistConsent) {
          rows[id] = {...?rows[id], ..._row(id, consent: true)};
        }
        return http.Response('', 204, request: request);
      case '/rest/v1/rpc/complete_learner_onboarding_priority':
        events.add('save');
        final args = jsonDecode(request.body) as Map<String, dynamic>;
        saves.add(args);
        if (failSave) {
          return json({'message': 'unavailable', 'code': '503'}, 503);
        }
        final id = args['p_expected_user_id'] as String;
        final priority = (args['p_responses'] as Map)['practice_priority'];
        rows[id]!.addAll({
          'completed_draft_id': args['p_draft_id'],
          'responses': args['p_responses'],
          'study_minutes': args['p_study_minutes'],
          'preferred_skills': priority == 'no_preference' ? [] : [priority],
          'onboarding_completed_at': '2026-01-01T00:00:00Z',
        });
        return http.Response('', 204, request: request);
      default:
        return json([]);
    }
  }
}
