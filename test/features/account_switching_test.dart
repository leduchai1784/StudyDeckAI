import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/app.dart';
import 'package:studydeck_ai/features/assessment/screens/server_assessment_screen.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_test_model.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_result_model.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase supabase;
  var owner = 'a';
  Completer<void>? holdB;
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
          if (request.url.path == '/rest/v1/learner_onboarding') {
            final requested =
                request.url.queryParameters['user_id']!.replaceFirst('eq.', '');
            if (requested == 'b' && holdB != null) await holdB!.future;
            body = [
              {
                'user_id': requested,
                'terms_version': 1,
                'privacy_policy_version': 1,
                'terms_accepted_at': '2026-01-01T00:00:00Z',
                'privacy_accepted_at': '2026-01-01T00:00:00Z',
                'age_declaration': LearnerSetup.ageDeclaration,
                'age_declaration_at': '2026-01-01T00:00:00Z',
                'legacy_learning': true,
              }
            ];
          }
          return http.Response(jsonEncode(body), 200,
              request: request, headers: {'content-type': 'application/json'});
        }));
  });
  tearDownAll(() => supabase.dispose());
  testWidgets(
      'account change removes private route extras and branch state while B profile loads',
      (tester) async {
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

    await login('a');

    await tester.pumpWidget(const StudyDeckApp());

    await tester.pumpAndSettle();
    expect(LearnerSetup.instance.status, SetupStatus.ready);
    final oldRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    Future<void> tab(String label) async {
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text(label)));
      await tester.pumpAndSettle();
    }

    await tab('Học tập');

    await tester.enterText(find.byType(TextField), 'Reading');
    await tester.pumpAndSettle();
    await tab('Trang chủ');
    await tab('Học tập');

    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Reading');
    await tab('AI');

    expect(find.text('AI Tutor'), findsOneWidget);
    expect(find.text('Agent và đề xuất cá nhân hóa chưa khả dụng.'),
        findsOneWidget);
    await tab('Trang chủ');
    oldRouter.go('/reading/result');
    await tester.pumpAndSettle();
    expect(oldRouter.routeInformationProvider.value.uri.path, '/reading');
    expect(tester.takeException(), isNull);
    oldRouter.go('/');
    await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    // Client-built scores/results are rejected even for the current owner.
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(find.byType(ServerAssessmentScreen), findsOneWidget);
    holdB = Completer<void>();
    await login('b');

    await tester.pump();
    await tester.pump();
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(find.textContaining('Learner a'), findsNothing);
    final newRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    expect(identical(oldRouter, newRouter), isFalse);
    expect(newRouter.canPop(), isFalse);
    holdB!.complete();

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    expect(tester.takeException(), isNull);
    holdB = null;

    await login('a');

    await tester.pumpAndSettle();
    expect(find.text('PRIVATE_A_CARD'), findsNothing);
    await tab('Học tập');

    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    await tab('Cá nhân');

    expect(find.text('Learner a'), findsOneWidget);
    final profileRouter = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerConfig! as GoRouter;
    unawaited(profileRouter.push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Nhắc nhở học tập'), findsOneWidget);
    await tester.ensureVisible(find.text('Trợ giúp & góp ý'));
    final help = find
        .ancestor(
            of: find.text('Trợ giúp & góp ý'), matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(help).onTap, isNull);
    expect(find.text('Chưa hỗ trợ'), findsWidgets);
    expect(find.textContaining('1900'), findsNothing);
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng Xuất'));

    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(UserScope.instance.owner, isNull);
    expect(find.text('Khám phá lộ trình học'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    LearnerSetup.instance.dispose();
    UserScope.instance.dispose();
    await tester.pump();
  });
}
