import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/app_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Mock transport and OAuth platform bridge; no real Google/Cloud request.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase supabase;
  const newUser = '22222222-2222-4222-8222-222222222222';
  const otherUser = '33333333-3333-4333-8333-333333333333';
  final rows = <String, Map<String, dynamic>>{};
  var nextUser = newUser;
  var failRead = false, failFinalSave = true;
  var finalSaves = 0, consentWrites = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'test-key',
        authOptions: FlutterAuthClientOptions(
            autoRefreshToken: false,
            detectSessionInUri: false,
            pkceAsyncStorage: _AuthCodeStorage()),
        httpClient: MockClient((request) async {
          http.Response json(Object body, [int status = 200]) =>
              http.Response(jsonEncode(body), status,
                  request: request,
                  headers: {'content-type': 'application/json'});
          switch (request.url.path) {
            case '/auth/v1/token':
              return json({
                'access_token': _accessToken(nextUser),
                'refresh_token': 'test-fixture-refresh',
                'token_type': 'bearer',
                'expires_in': 3600,
                'user': _googleUser(nextUser)
              });
            case '/auth/v1/user':
              return json(_googleUser(nextUser));
            case '/auth/v1/logout':
              return http.Response('', 204, request: request);
            case '/rest/v1/rpc/get_learner_setup':
              if (failRead) {
                return json({'message': 'offline', 'code': 'network'}, 503);
              }
              final id = (jsonDecode(request.body) as Map)['p_expected_user_id']
                  as String;
              return json({'user_id': id, ...?rows[id]});
            case '/rest/v1/rpc/accept_learner_consent':
              consentWrites++;
              final id = (jsonDecode(request.body) as Map)['p_expected_user_id']
                  as String;
              rows.putIfAbsent(id, () => {}).addAll({
                'user_id': id,
                'terms_version': 1,
                'privacy_policy_version': 1,
                'terms_accepted_at': '2026-12-18',
                'privacy_accepted_at': '2026-12-18',
                'age_declaration': LearnerSetup.ageDeclaration,
                'age_declaration_at': '2026-12-18'
              });
              return http.Response('', 204, request: request);
            case '/rest/v1/rpc/save_learner_setup':
              final args = jsonDecode(request.body) as Map;
              final action = args['p_action'];
              if (action != 'draft') {
                finalSaves++;
                if (failFinalSave) {
                  failFinalSave = false;
                  return json(
                      {'message': 'save unavailable', 'code': 'network'}, 503);
                }
              }
              final id = args['p_expected_user_id'] as String;
              final responses =
                  Map<String, dynamic>.from(args['p_responses'] as Map);
              final row = rows[id]!;
              row.addAll({
                'survey_draft_id': args['p_draft_id'],
                'survey_draft_responses': responses,
                'survey_skipped_questions': args['p_skipped_questions'],
                'survey_revision': (row['survey_revision'] as int? ?? 0) + 1,
                'survey_last_action': action,
                'onboarding_status': action == 'draft'
                    ? 'in_progress'
                    : action == 'skip'
                        ? 'skipped'
                        : 'completed'
              });
              if (action != 'draft') {
                row.addAll({
                  'completed_draft_id': args['p_draft_id'],
                  'responses': responses,
                  'study_minutes': responses['time'] is String
                      ? int.parse(
                          (responses['time'] as String).split(' ').first)
                      : null,
                  'preferred_skills':
                      !responses.containsKey('practice_priority')
                          ? null
                          : responses['practice_priority'] == 'no_preference'
                              ? []
                              : [responses['practice_priority']],
                  'onboarding_completed_at': '2026-12-18'
                });
              }
              return http.Response('', 204, request: request);
            default:
              return json([]);
          }
        }));
  });
  tearDownAll(() => supabase.dispose());

  testWidgets(
      'Google-first sheet, cancel/retry, read failure, partial save and account restore',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = AppRouter.router, setup = LearnerSetup.instance;
    final auth = supabase.client.auth;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launched = <Uri>[];
    var canLaunch = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') {
        launched.add(Uri.parse(call.arguments['url'] as String));
        return canLaunch;
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    String path() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump();
      if (setup.oauthBusy) {
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.pumpAndSettle();
      }
    }

    Future<void> accept() async {
      for (final checkbox in [
        find.byType(Checkbox).first,
        find.byType(Checkbox).last
      ]) {
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
      }
    }

    Future<void> callback(String id) async {
      nextUser = id;
      await auth.getOAuthSignInUrl(
          provider: OAuthProvider.google,
          redirectTo: 'studydeckai://login-callback');
      await auth.getSessionFromUrl(
          Uri.parse('studydeckai://login-callback?code=test-code'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
            theme: AppTheme.lightTheme, routerConfig: router)));
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Bắt đầu ngay'), findsOneWidget);
    expect(find.text('Dùng tài khoản Google để bắt đầu hoặc học tiếp.'),
        findsNothing);
    router.go('/survey-goal');
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    await tap('Bắt đầu ngay');
    expect(find.text('Đăng nhập để lưu tiến độ học tập vào tài khoản của bạn.'),
        findsNothing);
    expect(path(), '/login');
    expect(find.byType(BottomSheet), findsOneWidget);
    final google = find.widgetWithText(OutlinedButton, 'Tiếp tục với Google');
    expect(tester.widget<OutlinedButton>(google).onPressed, isNull);
    await accept();
    await tap('Tiếp tục với Google');
    expect(find.textContaining('Không thể mở trang đăng nhập'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(auth.currentSession, isNull);
    canLaunch = true;
    await tap('Thử lại');
    expect(setup.oauthBusy, isTrue);
    expect(find.text('Tôi đã quay lại từ Google'), findsNothing);
    expect(launched.last.queryParameters['provider'], 'google');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    expect(setup.oauthBusy, isFalse);
    expect(setup.oauthCancelled, isTrue);
    expect(auth.currentSession, isNull);
    await tap('Bắt đầu ngay');
    expect(find.textContaining('Đăng nhập chưa hoàn tất'), findsNothing);
    expect(find.text('Thử lại'), findsNothing);
    await accept();
    await tap('Tiếp tục với Google');
    // The lifecycle timeout can close the sheet before the OAuth callback.
    setup.returnedWithoutAuthentication(revokeConsent: false);
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    failRead = true;
    await callback(newUser);
    expect(path(), '/setup-error');
    expect(consentWrites, 0);
    expect(finalSaves, 0);
    failRead = false;
    await tap('Thử lại');
    expect(path(), '/onboarding');
    expect(find.textContaining('Đăng nhập thành công'), findsNothing);
    expect(find.text('Tài khoản của bạn đã sẵn sàng.'), findsNothing);
    expect(finalSaves, 0);
    await tap('Bắt đầu ngay');
    expect(path(), '/survey-goal');
    expect(consentWrites, 1);
    expect(auth.currentSession, isNotNull);
    final countBeforeWelcomeBack = launched.length;
    router.go('/onboarding');
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    await tap('Bắt đầu ngay');
    expect(path(), '/survey-goal');
    expect(launched.length, countBeforeWelcomeBack);
    await tap('Luyện thi chứng chỉ quốc tế');
    await tap('Tiếp tục');
    expect(path(), '/survey-level');
    final levelChoice = find.byKey(const ValueKey('survey-choice-0'));
    await tester.ensureVisible(levelChoice);
    await tester.tap(levelChoice);
    await tester.pumpAndSettle();
    await tap('Tiếp tục');
    expect(path(), '/survey-time');
    await tap('15 phút/ngày');
    await tap('Tiếp tục');
    await tap('Đọc');
    await tap('Tiếp tục');
    expect(path(), '/survey-summary');
    expect(find.text('Xem lại câu trả lời'), findsOneWidget);
    expect(find.text('Trình độ tự đánh giá'), findsOneWidget);
    final draftId = setup.survey.draft!.id;
    await tap('Hoàn tất khảo sát');
    expect(path(), '/setup-error');
    expect(setup.survey.draft!.id, draftId);
    expect(rows[newUser]!['onboarding_completed_at'], isNull);
    await tap('Thử lại');
    expect(path(), '/');
    expect(finalSaves, 2);
    expect(router.canPop(), isFalse);
    expect(rows[newUser]!['completed_draft_id'], draftId);
    expect((rows[newUser]!['responses'] as Map).containsKey('level'), isTrue);
    expect(setup.survey.draft, isNull);
    expect(setup.survey.studyMinutes, 15);
    final launchCount = launched.length;
    router.go('/entry');
    await setup.refresh();
    await tester.pumpAndSettle();
    expect(path(), '/');
    expect(launched.length, launchCount);
    await auth.signOut(scope: SignOutScope.local);
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    rows[otherUser] = {
      ...rows[newUser]!,
      'user_id': otherUser,
      'responses': null,
      'study_minutes': null,
      'preferred_skills': null,
      'onboarding_completed_at': null,
      'completed_draft_id': null,
      'onboarding_status': 'in_progress',
      'survey_draft_id': 'other-account-draft',
      'survey_draft_responses': {'goal': 'Du lịch & Định cư nước ngoài'},
      'survey_skipped_questions': ['level'],
      'survey_revision': 1
    };
    await tap('Bắt đầu ngay');
    await accept();
    await tap('Tiếp tục với Google');
    await callback(otherUser);
    expect(path(), '/onboarding',
        reason:
            'status=${setup.status}, valid=${setup.hasValidSession}, welcome=${setup.awaitingWelcomeContinue}, busy=${setup.oauthBusy}, error=${setup.error}, id=${setup.accountId}');
    await tap('Bắt đầu ngay');
    expect(path(), '/survey-time');
    expect(setup.survey.draft!.id, 'other-account-draft');
    expect(setup.survey.draft!.responses,
        {'goal': 'Du lịch & Định cư nước ngoài'});
    expect(setup.survey.studyMinutes, isNull);
    expect(rows[newUser]!['completed_draft_id'], draftId);
    await auth.signOut(scope: SignOutScope.local);
    await tester.pumpAndSettle();
    await tap('Bắt đầu ngay');
    await accept();
    await tap('Tiếp tục với Google');
    await callback(newUser);
    expect(path(), '/onboarding');
    expect(find.textContaining('Đăng nhập thành công'), findsNothing);
    expect(find.text('Tài khoản của bạn đã sẵn sàng.'), findsNothing);
    final countBeforeContinue = launched.length;
    await tap('Bắt đầu ngay');
    expect(path(), '/');
    expect(launched.length, countBeforeContinue);
    await auth.signOut(scope: SignOutScope.local);
    await tester.pumpAndSettle();
    rows[otherUser] = {'user_id': otherUser};
    final writesBeforeConsent = consentWrites;
    await callback(otherUser);
    expect(path(), '/onboarding');
    expect(consentWrites, writesBeforeConsent);
    router.go('/consent');
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    await tap('Bắt đầu ngay');
    expect(find.text('Xác nhận trước khi học'), findsNothing);
    expect(find.text('Đăng xuất'), findsNothing);
    expect(find.byType(Checkbox), findsNWidgets(2));
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(path(), '/onboarding');
    expect(consentWrites, writesBeforeConsent);
    await tap('Bắt đầu ngay');
    await accept();
    await tap('Xác nhận và tiếp tục');
    expect(path(), '/survey-goal');
    expect(consentWrites, writesBeforeConsent + 1);
    await tester.pumpWidget(const SizedBox());
    await auth.signOut(scope: SignOutScope.local);
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 60)));
}

Map<String, dynamic> _googleUser(String id) => {
      'id': id,
      'email': '$id@example.test',
      'app_metadata': {'provider': 'google'},
      'user_metadata': {'full_name': 'Fixture learner'},
      'created_at': '2026-01-01T00:00:00Z'
    };
String _accessToken(String id) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'sub': id,
        'exp': DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000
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
