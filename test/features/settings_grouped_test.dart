import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';

void main() {
  final requests = <http.Request>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-public',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
  });
  setUp(requests.clear);
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> showSettings(WidgetTester tester,
      {double scale = 1, bool dark = false}) async {
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: _TestProviderRoot(child: child!)),
      home: const SettingsScreen(),
    ));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 412.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('grouped settings fits $width at scale $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await showSettings(tester, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.byType(Switch), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.text('Tài khoản'), findsOneWidget);
        expect(find.text('Tùy chọn học tập'), findsOneWidget);
        expect(find.text('Ứng dụng'), findsOneWidget);
        expect(find.text('Hỗ trợ & pháp lý'), findsOneWidget);
        await tester
            .ensureVisible(find.text('StudyDeck AI · Phiên bản 1.0.0+1'));
        await tester.pumpAndSettle();
        expect(find.text('StudyDeck AI · Phiên bản 1.0.0+1').hitTestable(),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(requests, isEmpty);
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('logout confirm label contrast in ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await showSettings(tester, dark: dark, scale: 1.5);
      await tester.ensureVisible(find.text('Đăng xuất'));
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      final button = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Đăng Xuất'));
      final label = button.child! as Text;
      final fill = button.style!.backgroundColor!.resolve({})!;
      final foreground = button.style!.foregroundColor!.resolve({})!;
      final scheme = (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme;
      expect(fill, scheme.error);
      expect(label.style!.color, foreground);
      expect(foreground, scheme.onError);
      expect(_contrast(foreground, fill), greaterThanOrEqualTo(4.5));
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'privacy panel exposes unsupported data actions without actionable buttons',
      (tester) async {
    await showSettings(tester);
    await tester.tap(find.text('Quyền riêng tư & dữ liệu'));
    await tester.pumpAndSettle();
    for (final title in ['Quản lý dữ liệu', 'Xóa tài khoản']) {
      final tile = find
          .ancestor(of: find.text(title), matching: find.byType(InkWell))
          .first;
      expect(tester.widget<InkWell>(tile).onTap, isNull);
    }
    expect(find.text('Chưa hỗ trợ'), findsWidgets);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'legal content opens and cancel sign-out leaves session untouched',
      (tester) async {
    await showSettings(tester);
    await tester.ensureVisible(find.text('Điều khoản sử dụng'));
    await tester.tap(find.text('Điều khoản sử dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Điều Khoản Sử Dụng StudyDeck AI'), findsOneWidget);
    await tester.ensureVisible(find.text('Đã hiểu'));
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

class _TestProviderRoot extends StatelessWidget {
  const _TestProviderRoot({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ProviderScope(child: child);
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}
