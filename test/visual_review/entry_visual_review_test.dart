import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/features/auth/login/screens/login_screen.dart';
import 'package:studydeck_ai/features/onboarding/screens/onboarding_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_goal_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_current_level_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_time_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_summary_screen.dart';
import 'package:studydeck_ai/features/onboarding/screens/survey_question_screen.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/application/onboarding_controller.dart';

void main() {
  const reviewWidth = int.fromEnvironment('REVIEW_WIDTH', defaultValue: 390);
  final theme = const bool.fromEnvironment('DARK_REVIEW')
      ? AppTheme.darkTheme
      : AppTheme.lightTheme;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'https://visual.invalid',
        publishableKey: 'fixture',
        httpClient: MockClient((_) async => http.Response('[]', 200)));
    final loader = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final survey = SurveyService();
    await survey.loadSurveyData();
    const selections = [
      'Luyện thi chứng chỉ quốc tế',
      'Giao tiếp được câu đơn giản',
      '15 phút/ngày',
      'reading'
    ];
    for (var index = 0; index < SurveyStep.values.length; index++) {
      await survey.answer(SurveyStep.values[index], selections[index], '');
    }
  });
  tearDownAll(() => Supabase.instance.dispose());
  for (final entry in <String, Widget Function()>{
    'welcome': () => const OnboardingScreen(),
    'login': () => const Scaffold(body: LoginScreen(asSheet: true)),
    'goal': () => const SurveyGoalScreen(),
    'level': () => const SurveyCurrentLevelScreen(),
    'time': () => const SurveyTimeScreen(),
    'priority': () => const SurveyQuestionScreen(step: SurveyStep.priority),
    'summary': () => const SurveySummaryScreen(),
  }.entries) {
    testWidgets('capture ${entry.key}', (tester) async {
      tester.view.physicalSize = Size(reviewWidth.toDouble(), 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      if (entry.key == 'login') {
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => const OnboardingScreen()),
          GoRoute(
              path: '/login',
              pageBuilder: (_, __) =>
                  const LoginSheetPage(entry: AuthEntryPoint.welcomeLogin)),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: ProviderScope(
                child: MaterialApp.router(
                    debugShowCheckedModeBanner: false,
                    theme: theme,
                    routerConfig: router))));
        await tester.pumpAndSettle();
        final start = find.text('Bắt đầu ngay');
        expect(start, findsOneWidget);
        await tester.ensureVisible(start);
        await tester.tap(start);
        await tester.pumpAndSettle();
        final sheet = tester.widget<LoginScreen>(find.byType(LoginScreen));
        expect(sheet.asSheet, isTrue);
        expect(sheet.entry, AuthEntryPoint.welcomeLogin);
      } else {
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: ProviderScope(
                child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: theme,
                    home: entry.value()))));
      }
      if (find.byType(SurveyQuestionScreen).evaluate().isNotEmpty) {
        await tester.runAsync(() => ProviderScope.containerOf(
                tester.element(find.byType(SurveyQuestionScreen)))
            .read(onboardingControllerProvider.notifier)
            .load());
      }
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await precacheImage(
            const AssetImage('assets/icons/google_g.png'), key.currentContext!);
        await precacheImage(
            const AssetImage('assets/icons/app_logo.png'), key.currentContext!);
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Future<void> capture(String name) async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('scratch').create(recursive: true);
          await File(
                  'scratch/entry-${const String.fromEnvironment('REVIEW', defaultValue: 'before')}-$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture(entry.key);
      if (reviewWidth == 320 && entry.key == 'level') {
        final lastChoice = find.text('Tự tin nói nhiều chủ đề');
        await tester.ensureVisible(lastChoice);
        await tester.pumpAndSettle();
        expect(lastChoice.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capture('level-bottom');
      }
    }, skip: !const bool.fromEnvironment('CAPTURE_ENTRY_UI'));
  }
}
