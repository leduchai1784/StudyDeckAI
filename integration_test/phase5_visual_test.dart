// Test-only emulator harness: real Flutter UI, synthetic identity, no cloud calls.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/app.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const capturePhase = String.fromEnvironment('UI_CAPTURE_PHASE');
  const captureSeries = String.fromEnvironment('UI_CAPTURE_SERIES',
      defaultValue: 'ui-consistency');
  const captureScale =
      String.fromEnvironment('UI_CAPTURE_TEXT_SCALE', defaultValue: '1.0');
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const owner = 'phase5-visual-test-user';
  const user = {
    'id': owner,
    'aud': 'authenticated',
    'role': 'authenticated',
    'created_at': '2026-01-01T00:00:00Z',
    'app_metadata': {'provider': 'google'},
    'user_metadata': {'full_name': 'Người học kiểm thử'},
  };
  late Supabase supabase;
  Completer<void>? profileDelay;
  var profileFailure = false;
  var forbiddenCalls = 0;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'test-public-key',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false),
        httpClient: MockClient((request) async {
          Object body = [];
          var status = 200;
          switch (request.url.path) {
            case '/auth/v1/user':
              body = user;
            case '/rest/v1/users':
              body = [];
            case '/rest/v1/learner_onboarding':
              if (profileDelay != null) await profileDelay!.future;
              if (profileFailure) {
                body = {'message': 'test outage'};
                status = 400;
              } else {
                body = [
                  {
                    'user_id': owner,
                    'terms_version': 1,
                    'privacy_policy_version': 1,
                    'terms_accepted_at': '2026-01-01T00:00:00Z',
                    'privacy_accepted_at': '2026-01-01T00:00:00Z',
                    'age_declaration': LearnerSetup.ageDeclaration,
                    'age_declaration_at': '2026-01-01T00:00:00Z',
                    'legacy_learning': true,
                    'study_minutes': 15,
                  }
                ];
              }
            default:
              ++forbiddenCalls;
              throw StateError('Unexpected test transport request');
          }
          return http.Response(jsonEncode(body), status,
              request: request, headers: {'content-type': 'application/json'});
        }));
  });
  tearDownAll(() => supabase.dispose());

  testWidgets(
      'capture Phase 5 UI with a test identity and local-only transport',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue =
        double.parse(captureScale);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const StudyDeckApp());
    await tester.pumpAndSettle();
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    final output = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/${capturePhase.isEmpty ? 'phase5_screenshots' : '${captureSeries.replaceAll('-', '_')}_$capturePhase'}');
    await output.create(recursive: true);
    Future<void> capture(String name) async {
      await tester.pump();
      final bytes = await binding.takeScreenshot(name);
      await File('${output.path}/$name.png').writeAsBytes(bytes);
      final view = tester.view;
      await File('${output.path}/$name.json').writeAsString(jsonEncode({
        'physical_width': view.physicalSize.width,
        'physical_height': view.physicalSize.height,
        'device_pixel_ratio': view.devicePixelRatio,
        'logical_width': view.physicalSize.width / view.devicePixelRatio,
        'logical_height': view.physicalSize.height / view.devicePixelRatio,
        'text_scale':
            MediaQuery.textScalerOf(tester.element(find.byType(Scaffold).last))
                    .scale(14) /
                14,
        'requested_text_scale': double.parse(captureScale),
        'identity': 'synthetic test identity; local transport only',
      }));
    }

    GoRouter router() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
            as GoRouter;
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label).last);
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await capture('welcome');
    await tap('Bắt đầu ngay');
    await capture('onboarding');
    for (var i = 0; i < 4; ++i) {
      await tap('Tiếp tục');
      if (capturePhase.isNotEmpty && i < 3) {
        await capture('onboarding_step_${i + 2}');
      }
    }
    expect(find.text('Kết quả khảo sát của bạn'), findsOneWidget);
    await capture('onboarding_result');
    await tap('Lưu lộ trình và bắt đầu học');
    expect(find.text('Lưu lộ trình học tập của bạn'), findsOneWidget);
    await capture('auth_new_user');
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    router().go('/onboarding');
    await tester.pumpAndSettle();
    await tap('Đăng nhập');
    expect(find.text('Chào mừng trở lại!'), findsOneWidget);
    await capture('auth_returning_user');
    if (capturePhase.isNotEmpty) {
      await tap('Chính sách bảo mật');
      await capture('privacy_policy');
      await tap('Đã hiểu');
      await tap('Điều khoản sử dụng');
      await capture('terms_policy');
      await tap('Đã hiểu');
    }
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    final expires =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'sub': owner, 'exp': expires})));
    await supabase.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expires,
      'user': user,
    }));
    await tester.pumpAndSettle();
    expect(LearnerSetup.instance.status, SetupStatus.ready);
    await capture('home');
    if (capturePhase.isNotEmpty) {
      // Same real production router/widgets, synthetic session and local assets.
      // The capture identity never contains an email or a real account token.
      Future<void> visit(String name, String path, {Object? extra}) async {
        router().go(path, extra: extra);
        await tester.pumpAndSettle();
        await capture(name);
        expect(tester.takeException(), isNull, reason: name);
      }

      await visit('grammar_lesson', '/grammar/lesson',
          extra: {'lessonId': 'grm_01_word_forms'});
      await tester.tap(find.textContaining('Luyện tập (').first);
      await tester.pumpAndSettle();
      await capture('grammar_exercise');
      await visit('deck_list', '/flashcards');
      await visit('deck_detail', '/deck-detail',
          extra: {'deckId': 'A1', 'deckTitle': 'Từ vựng A1'});
      final words = await EduwordsService().fetchWordsByLevel();
      await visit('flashcard_review', '/flashcard-review', extra: {
        'level': 'A1',
        'levelTitle': 'Từ vựng A1',
        'customWords': words['A1']!.take(3).toList(),
        'mode': 'study',
      });
      await visit('learning', '/learning');
      await visit('learning_ielts', '/learning?tab=ielts');
      await visit('learning_cefr', '/learning?tab=cefr');
      await visit('learning_grammar', '/learning?tab=grammar');
      await visit('listening', '/listening');
      await visit('speaking', '/speaking');
      await visit('reading', '/reading');
      await visit('writing', '/writing');
      await visit('ai_chat', '/ai-tutor/chat');
      await visit('profile', '/profile');
      await visit('settings', '/settings');
      await visit('personal_decks_empty', '/personal-decks');
      await visit('documents_unavailable', '/documents');
      router().go('/');
      await tester.pumpAndSettle();
    }
    Future<void> tab(String label) async {
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text(label)));
      await tester.pumpAndSettle();
    }

    await tab('Học tập');
    await capture('learning_hub');
    await tab('AI');
    expect(find.text('AI chưa khả dụng'), findsOneWidget);
    await capture('ai_center');
    await tab('Cá nhân');
    expect(find.text('Người học kiểm thử'), findsOneWidget);
    await capture('profile');
    await tester.ensureVisible(find.text('Chưa có lần luyện Quiz A1'));
    await tester.pumpAndSettle();
    await capture('empty');

    profileDelay = Completer<void>();
    final refreshing = LearnerSetup.instance.refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await capture('loading');
    profileDelay!.complete();
    await refreshing;
    profileDelay = null;
    await tester.pumpAndSettle();
    profileFailure = true;
    await LearnerSetup.instance.refresh();
    await tester.pumpAndSettle();
    expect(LearnerSetup.instance.status, SetupStatus.error);
    await capture('error');
    profileFailure = false;
    await tap('Thử lại');
    expect(LearnerSetup.instance.status, SetupStatus.ready);
    expect(forbiddenCalls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    LearnerSetup.instance.dispose();
    UserScope.instance.dispose();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
