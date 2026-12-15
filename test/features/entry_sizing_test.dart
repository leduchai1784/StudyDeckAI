import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/auth/login/screens/login_screen.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'entry-sizing-test',
      httpClient: MockClient((_) async => http.Response('[]', 200)),
    );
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
      testWidgets('Entry alignment $size text scale $scale', (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = size * 3;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        Widget app(Widget child) => MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: child,
            );

        for (final entry in AuthEntryPoint.values) {
          await tester.pumpWidget(app(Scaffold(
              body: LoginScreen(
            key: ValueKey(entry),
            asSheet: true,
            entry: entry,
          ))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final checks = find.byType(Checkbox);
          expect(checks, findsNWidgets(2));
          expect(tester.getRect(checks.first).left,
              tester.getRect(checks.last).left);
          for (final check in [checks.first, checks.last]) {
            expect(
                tester.getSize(check).shortestSide, greaterThanOrEqualTo(48));
          }
          final intro = tester.getRect(find.textContaining('Tôi đồng ý với '));
          final age = tester.getRect(find.text(
              'Tôi từ đủ 16 tuổi hoặc đã được cha mẹ hoặc người giám hộ đồng ý cho đăng ký.'));
          expect(intro.left, closeTo(age.left, .01));
          for (final label in ['Chính sách bảo mật', 'Điều khoản sử dụng']) {
            expect(find.textRange.ofSubstring(label).evaluate(), hasLength(1));
          }
          final google =
              find.widgetWithText(OutlinedButton, 'Tiếp tục với Google');
          await tester.ensureVisible(google);
          expect(tester.getSize(google).height, greaterThanOrEqualTo(52));
          expect(tester.widget<OutlinedButton>(google).onPressed, isNull);
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(app(const LoginScreen(consentOnly: true)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Xác nhận và tiếp tục'));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(app(SurveyStepLayout(
          step: 1,
          title: 'Mục tiêu học tiếng Anh',
          description: 'Chọn mục tiêu của bạn.',
          options: const [
            {'title': 'Luyện thi', 'subtitle': 'IELTS', 'icon': Icons.school},
            {
              'title': 'Phát triển bản thân và rèn luyện trí não',
              'subtitle':
                  'Học thêm một ngôn ngữ để mở rộng tư duy và giao tiếp trong công việc hằng ngày.',
              'icon': Icons.work
            },
            {
              'title': 'Du lịch và định cư ở nước ngoài',
              'subtitle': 'Giao tiếp tại sân bay và khách sạn',
              'icon': Icons.flight
            },
          ],
          selectedIndex: 0,
          onChanged: (_) {},
          onContinue: () {},
          saving: false,
        )));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rects = [
          for (var i = 0; i < 3; i++)
            tester.getRect(find.byKey(ValueKey('survey-choice-$i')))
        ];
        for (final rect in rects.skip(1)) {
          expect(rect.height, greaterThanOrEqualTo(72));
          expect(rect.left, rects.first.left);
          expect(rect.width, rects.first.width);
        }
        // Owner-requested equal siblings grow together for the longest label.
        for (final rect in rects.skip(1)) {
          expect(rect.height, closeTo(rects.first.height, .01));
        }
        for (var i = 1; i < rects.length; i++) {
          expect(rects[i].top - rects[i - 1].bottom, closeTo(12, .01));
        }
        await tester.ensureVisible(find.text('Tiếp tục'));
        final continueRect = tester.getRect(find.text('Tiếp tục'));
        expect(continueRect.bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
