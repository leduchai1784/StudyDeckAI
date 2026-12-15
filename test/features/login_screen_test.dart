import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/app_router.dart';
import 'package:studydeck_ai/features/auth/login/screens/login_screen.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase supabase;
  const newUser = 'new-learner';
  const returningUser = 'returning-learner';
  final setupRows = <String, Map<String, dynamic>>{};
  String nextUser = newUser;
  bool failNextSave = true;
  bool failProfileLoad = false;
  int saves = 0;
  int consentWrites = 0;
  Completer<http.Response>? logoutResponse;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-key',
      httpClient: MockClient((request) async {
        http.Response json(Object body, [int status = 200]) => http.Response(
              jsonEncode(body),
              status,
              request: request,
              headers: {'content-type': 'application/json'},
            );

        switch (request.url.path) {
          case '/auth/v1/token':
            return json({
              'access_token': _accessToken(nextUser),
              'refresh_token': 'test-refresh-token',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': _googleUser(nextUser),
            });
          case '/auth/v1/user':
            return json(_googleUser(nextUser));
          case '/auth/v1/logout':
            return logoutResponse == null
                ? http.Response('', 204)
                : await logoutResponse!.future;
          case '/rest/v1/learner_onboarding':
            if (failProfileLoad) return json({'message': 'offline'}, 400);
            final filter = request.url.queryParameters['user_id'];
            final row = setupRows[filter?.replaceFirst('eq.', '')];
            return json([
              if (row != null)
                {...row, 'user_id': filter?.replaceFirst('eq.', '')}
            ]);
          case '/rest/v1/rpc/accept_learner_consent':
            consentWrites++;
            final args = jsonDecode(request.body) as Map<String, dynamic>;
            final id = args['p_expected_user_id'] as String;
            setupRows.putIfAbsent(id, () => {}).addAll({
              'terms_version': args['p_terms_version'],
              'privacy_policy_version': args['p_privacy_version'],
              'terms_accepted_at': '2026-01-01T00:00:00Z',
              'privacy_accepted_at': '2026-01-01T00:00:00Z',
              'age_declaration': args['p_age_declaration'],
              'age_declaration_at': '2026-01-01T00:00:00Z',
            });
            return http.Response('', 204, request: request);
          case '/rest/v1/rpc/complete_learner_onboarding_priority':
            saves++;
            if (failNextSave) {
              failNextSave = false;
              return json({'message': 'not saved'}, 400);
            }
            final args = jsonDecode(request.body) as Map<String, dynamic>;
            final id = args['p_expected_user_id'] as String;
            setupRows[id]!.addAll({
              'completed_draft_id': args['p_draft_id'],
              'responses': args['p_responses'],
              'preferred_skills':
                  (args['p_responses'] as Map)['practice_priority'] ==
                          'no_preference'
                      ? []
                      : [(args['p_responses'] as Map)['practice_priority']],
              'study_minutes': args['p_study_minutes'],
              'onboarding_completed_at': '2026-01-01T00:00:00Z',
            });
            return http.Response('', 204, request: request);
          default:
            return json([]);
        }
      }),
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _AuthCodeStorage(),
      ),
    );
  });

  tearDownAll(() => supabase.dispose());

  testWidgets(
      'Guest survey, Google callback, consent and retry keep account data scoped',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final router = AppRouter.router;
    final auth = supabase.client.auth;
    final setup = LearnerSetup.instance;
    const launchChannel = MethodChannel('plugins.flutter.io/url_launcher');
    final launchedUrls = <Uri>[];
    var canLaunch = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launchChannel, (call) async {
      if (call.method == 'launch') {
        launchedUrls.add(Uri.parse(call.arguments['url'] as String));
        return canLaunch;
      }
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launchChannel, null));
    String path() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;

    Future<void> tap(String label) async {
      final widget = find.text(label);
      if (widget.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          widget,
          150,
          scrollable: find.byType(Scrollable).hitTestable().last,
        );
      }
      await tester.ensureVisible(widget.last);
      await tester.tap(widget.last);
      await tester.pump();
      if (setup.oauthBusy) {
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.pumpAndSettle();
      }
    }

    Future<void> googleCallback(String userId) async {
      nextUser = userId;
      await auth.getOAuthSignInUrl(
        provider: OAuthProvider.google,
        redirectTo: 'studydeckai://login-callback',
      );
      await auth.getSessionFromUrl(
          Uri.parse('studydeckai://login-callback?code=test-code'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.2)),
        child: _TestProviderRoot(child: child!),
      ),
    ));
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    router.go('/settings');
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');

    await tap('Đăng nhập');
    expect(
        find.text('Bắt đầu hành trình học tập').hitTestable(), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));
    final google = find.widgetWithText(OutlinedButton, 'Tiếp tục với Google');
    expect(tester.widget<OutlinedButton>(google.last).onPressed, isNull);
    await tester.tapOnText(find.textRange.ofSubstring('Chính sách bảo mật',
        descendentOf: find.byType(LoginScreen)));
    await tester.pumpAndSettle();
    expect(find.text('Chính Sách Bảo Mật StudyDeck AI'), findsOneWidget);
    await tap('Đã hiểu');
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isFalse);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(google.last).onPressed, isNull);
    await tester.ensureVisible(find.byType(Checkbox).last);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tap('Tiếp tục với Google');
    expect(launchedUrls.single.queryParameters['provider'], 'google');
    expect(find.textContaining('Không thể mở trang đăng nhập'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    await tap('Bắt đầu ngay');
    expect(path(), '/survey-goal');
    await tap('Luyện thi chứng chỉ quốc tế');
    await tap('Tiếp tục');
    expect(setup.survey.resumePath, '/survey-level');
    router.go('/entry');
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    await tap('Bắt đầu ngay');
    expect(path(), '/survey-level');
    for (final answer in [
      'Giao tiếp được câu đơn giản',
      '15 phút/ngày',
      'Đọc'
    ]) {
      await tap(answer);
      await tap('Tiếp tục');
    }
    expect(path(), '/survey-summary');
    expect(auth.currentSession, isNull);
    expect(setup.survey.draft?.studyMinutes, 15);

    // Every edit returns to review and leaves other answers untouched.
    final beforeEdit = setup.survey.draft!.responses;
    await tap('Mục tiêu học tập');
    await tap('Cơ hội nghề nghiệp & Thăng tiến');
    await tap('Tiếp tục');
    expect(path(), '/survey-summary');
    expect(setup.survey.draft!.answers[SurveyStep.priority]!.title,
        beforeEdit['practice_priority']);
    expect(setup.survey.draft!.answers[SurveyStep.time]!.title,
        beforeEdit['time']);
    expect(setup.survey.draft!.complete, isTrue);
    await tap('Ưu tiên luyện tập');
    expect(path(), '/survey-priority');
    await tap('Nghe');
    await tap('Tiếp tục');
    expect(path(), '/survey-summary');
    expect(
        setup.survey.draft!.answers[SurveyStep.priority]!.title, 'listening');
    expect(setup.survey.draft!.answers[SurveyStep.level]!.title,
        beforeEdit['level']);
    await tap('Thời gian học mỗi ngày');
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(path(), '/survey-summary');
    expect(setup.survey.draft!.answers[SurveyStep.time]!.title,
        beforeEdit['time']);

    // A completed anonymous draft resumes its review without repeating answers.
    final savedGoal = setup.survey.draft!.answers[SurveyStep.goal];
    router.go('/entry');
    await setup.refresh();
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    await tap('Bắt đầu ngay');
    expect(path(), '/survey-summary');
    expect(setup.survey.draft!.answers[SurveyStep.goal], savedGoal);

    await tap('Lưu lộ trình và bắt đầu học');
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Lưu lộ trình học tập của bạn'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(path(), '/survey-summary');
    final originalDraft = setup.survey.draft!.id;
    expect(setup.survey.draft!.practicePriority, PracticePriority.listening);
    expect(setup.survey.draft!.responses['level'], beforeEdit['level']);
    expect(setup.survey.draft!.responses['time'], beforeEdit['time']);

    await tap('Lưu lộ trình và bắt đầu học');
    canLaunch = true;
    expect(tester.widget<LoginScreen>(find.byType(LoginScreen).last).entry,
        AuthEntryPoint.onboardingCompleted);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Checkbox).last);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tap('Tiếp tục với Google');
    expect(setup.oauthBusy, isTrue);
    expect(setup.survey.draft?.status, DraftStatus.pendingAuthentication);
    final active = find.widgetWithText(OutlinedButton, 'Đang đăng nhập…');
    expect(tester.widget<OutlinedButton>(active.last).onPressed, isNull);
    await tester.ensureVisible(find.byTooltip('Đóng'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(setup.survey.draft?.id, originalDraft);
    expect(setup.oauthBusy, isFalse);
    await tap('Lưu lộ trình và bắt đầu học');
    expect(path(), '/login');
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).onChanged,
        isNotNull);
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isFalse);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Checkbox).last);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    expect(tester.widget<LoginScreen>(find.byType(LoginScreen).last).entry,
        AuthEntryPoint.onboardingCompleted);
    await tap('Tiếp tục với Google');
    await tester.pump(const Duration(milliseconds: 200));
    expect(setup.oauthError, isNull);
    expect(launchedUrls.length, 3);
    expect(setup.survey.guestDraft?.status, DraftStatus.pendingAuthentication);
    expect(setup.survey.draft?.id, originalDraft);
    await googleCallback(newUser);
    expect(setup.survey.guestDraft?.id, originalDraft);
    expect(saves, 0);
    expect(path(), '/setup-conflict');
    expect(find.text('Lưu kết quả khảo sát?'), findsOneWidget);
    await tap('Tiếp tục với kết quả này');
    expect(path(), '/setup-error');
    expect(setup.survey.draft?.id, originalDraft);
    expect(consentWrites, 1);
    expect(saves, 1);

    tester.view.physicalSize = const Size(440, 880);
    await tester.pumpAndSettle();
    await tap('Thử lại');
    expect(path(), '/');
    expect(saves, 2);
    expect(setupRows[newUser]?['completed_draft_id'], originalDraft);
    expect(setup.survey.draft, isNull);
    expect(setup.survey.dailyLessonTarget, 2);

    router.go('/settings');
    await tester.pumpAndSettle();
    logoutResponse = Completer<http.Response>();
    addTearDown(() {
      final pending = logoutResponse;
      if (pending != null && !pending.isCompleted) {
        pending.complete(http.Response('', 204));
      }
    });
    await tap('Đăng xuất');
    final confirmLogout = find.widgetWithText(ElevatedButton, 'Đăng Xuất');
    await tester.tap(confirmLogout);
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    expect(auth.currentSession, isNull);
    expect(logoutResponse!.isCompleted, isFalse);
    logoutResponse!.complete(http.Response('', 204));
    await tester.pumpAndSettle();

    setupRows[returningUser] = {
      ...setupRows[newUser]!,
      'completed_draft_id': 'saved-server-draft'
    };
    for (final step in SurveyStep.values) {
      await setup.survey.answer(
          step,
          step == SurveyStep.time
              ? '30 phút/ngày'
              : OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS')
                  .options
                  .first,
          '📚');
    }
    final separateGuest = setup.survey.guestDraft!.id;
    failProfileLoad = true;
    await googleCallback(returningUser);
    expect(path(), '/setup-error');
    expect(saves, 2);
    failProfileLoad = false;
    await tap('Thử lại');
    expect(path(), '/');
    expect(consentWrites, 1);
    expect(saves, 2);
    expect(
        setupRows[returningUser]?['completed_draft_id'], 'saved-server-draft');
    expect(setup.survey.guestDraft?.id, separateGuest);

    setupRows[returningUser]!['terms_version'] = 0;
    await setup.refresh();
    await tester.pumpAndSettle();
    expect(path(), '/consent');
    expect(consentWrites, 1);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Checkbox).last);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tap('Xác nhận và tiếp tục');
    expect(path(), '/');
    expect(consentWrites, 2);
    expect(saves, 2);

    await auth.signOut();
    await tester.pumpAndSettle();
    await setup.survey.prepareGoogle(fromSurvey: true);
    await googleCallback(returningUser);
    expect(path(), '/');
    expect(saves, 2);
    expect(setup.survey.guestDraft?.id, separateGuest);
    // An explicit local claim can still exercise the existing conflict policy;
    // ordinary returning login no longer interrupts Home with a guest draft.
    await setup.survey.claimGuestDraft(returningUser);
    expect(setup.survey.draft?.id, separateGuest);

    await setup.submitSurvey();
    await tester.pumpAndSettle();
    expect(path(), '/setup-conflict');
    failNextSave = true;
    await tap('Dùng kết quả khảo sát mới');
    expect(path(), '/setup-error');
    expect(
        setupRows[returningUser]?['completed_draft_id'], 'saved-server-draft');
    await tap('Thử lại');
    expect(path(), '/');
    expect(setupRows[returningUser]?['completed_draft_id'], separateGuest);
    expect(saves, 4);

    await setup.survey.answer(SurveyStep.goal, 'Bản nháp giữ lại', '🎯');
    final draftBeforeExpiry = setup.survey.draft!.id;
    final expiredSession = jsonEncode({
      'access_token': _accessToken(returningUser, expired: true),
      'refresh_token': 'test-refresh-token',
      'token_type': 'bearer',
      'user': _googleUser(returningUser),
    });
    await auth.setInitialSession(expiredSession);
    await expectLater(
        auth.recoverSession(expiredSession), throwsA(isA<AuthException>()));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    final restored = SurveyService.isolated();
    await restored.loadSurveyData();
    restored.selectAccount(returningUser);
    expect(restored.draft?.id, draftBeforeExpiry);
    expect(tester.takeException(), isNull);
  });
}

Map<String, dynamic> _googleUser(String userId) => {
      'id': userId,
      'email': '$userId@example.test',
      'app_metadata': {'provider': 'google'},
      'user_metadata': {'full_name': 'StudyDeck Tester'},
      'created_at': '2026-01-01T00:00:00Z',
    };

String _accessToken(String userId, {bool expired = false}) {
  final date = DateTime.now().add(Duration(hours: expired ? -1 : 1));
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'sub': userId,
        'exp': date.millisecondsSinceEpoch ~/ 1000,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.test';
}

class _AuthCodeStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _values.remove(key);
  }
}

class _TestProviderRoot extends StatelessWidget {
  const _TestProviderRoot({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ProviderScope(child: child);
}
