import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/onboarding/screens/onboarding_screen.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';
import 'package:studydeck_ai/shared/widgets/confirm_sign_out.dart';
import 'package:studydeck_ai/shared/widgets/studydeck_policy.dart';
import 'package:studydeck_ai/shared/widgets/studydeck_logo_header.dart';
import 'package:studydeck_ai/shared/responsive/responsive_builder.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'sizing-test',
        httpClient: MockClient((_) async => http.Response('[]', 200)));
  });
  tearDownAll(() => Supabase.instance.dispose());
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(375, 812),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      for (final dpr in [1.0, 3.5]) {
        testWidgets('Welcome sizing $size scale $scale DPR $dpr',
            (tester) async {
          tester.view.devicePixelRatio = dpr;
          tester.view.physicalSize = size * dpr;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: const OnboardingScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(StudyDeckLogoHeader), findsOneWidget);
          expect(find.text('Đăng nhập'), findsNothing);
          final button = find
              .ancestor(
                  of: find.text('Bắt đầu ngay'),
                  matching: find.byWidgetPredicate(
                      (widget) => widget is ButtonStyleButton))
              .first;
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final rect = tester.getRect(button);
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
          expect(find.text('Học tiếng Anh\ntheo cách của bạn'), findsOneWidget);
          expect(find.text('Ghi nhớ từ vựng hiệu quả'), findsOneWidget);
          expect(find.text('Học theo mục tiêu'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
      testWidgets('Survey and long controls $size scale $scale',
          (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: SurveyStepLayout(
                step: 1,
                title: 'Mục tiêu học tiếng Anh phù hợp với thời gian của bạn',
                description:
                    'Nội dung dài cần xuống dòng và giữ nguyên cỡ chữ theo cài đặt hệ thống.',
                options: const [
                  {
                    'title':
                        'Luyện tập tiếng Anh cho học tập và công việc hằng ngày',
                    'subtitle':
                        'Dành thời gian đều đặn để luyện tập từng kỹ năng.',
                    'icon': Icons.school_outlined
                  }
                ],
                selectedIndex: 0,
                onChanged: (_) {},
                onContinue: () {},
                saving: false)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byType(PrimaryButton));
        expect(tester.takeException(), isNull);
      });
      testWidgets('Policy sheet and sign-out dialog $size scale $scale',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: Scaffold(
                body: Builder(
                    builder: (context) => Column(children: [
                          TextButton(
                              onPressed: () => confirmSignOut(context),
                              child: const Text('Dialog')),
                          TextButton(
                              onPressed: () =>
                                  StudyDeckPolicy.privacy.show(context),
                              child: const Text('Policy')),
                        ])))));
        await tester.tap(find.text('Dialog'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Hủy'));
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Policy'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Đã hiểu'));
        await tester.tap(find.text('Đã hiểu'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
      });
    }
  }
  testWidgets('Wide page and reading widths share existing bounds',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final reading in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: ResponsiveContent(
                  reading: reading,
                  child: const SizedBox(key: ValueKey('bounded-content'))))));
      expect(
          tester.getSize(find.byKey(const ValueKey('bounded-content'))).width,
          reading ? AppSpace.readingWidth : AppSpace.pageWidth);
    }
  });
}
