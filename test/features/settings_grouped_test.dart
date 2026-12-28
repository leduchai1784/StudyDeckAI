import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName, appBuildNumber;
import 'package:studydeck_ai/shared/widgets/studydeck_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/theme_mode_provider.dart';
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
  test('Settings fallback matches the release manifest', () {
    expect(File('pubspec.yaml').readAsLinesSync(), contains('version: 1.0.0+1'));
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

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final doubleOpen in [false, true]) {
        testWidgets('theme picker rapid taps remain in actual Settings '
            '$width dark=$dark doubleOpen=$doubleOpen', (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final preferences = await SharedPreferences.getInstance();
          await preferences.setString(
              ThemeModeController.preferenceKey, ThemeMode.system.name);
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: _TestProviderRoot(child: child!)),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SettingsScreen())),
                  child: const Text('Mở cài đặt'),
                ),
              ),
            ),
          ));
          await tester.tap(find.text('Mở cài đặt'));
          await tester.pumpAndSettle();
          expect(find.text('Cài đặt'), findsOneWidget);

          final open = find.widgetWithText(ListTile, 'Giao diện');
          await tester.tap(open);
          if (doubleOpen) await tester.tap(open);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          final choice = find.widgetWithText(ListTile, 'Tối');
          await tester.tap(choice);
          // A second pointer arrives before the reverse transition has built
          // its first frame. The Settings route must not be popped as well.
          if (!doubleOpen) await tester.tap(choice, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.text('Cài đặt'), findsOneWidget);
          expect(find.text('Tối'), findsOneWidget);
          expect(preferences.getString(ThemeModeController.preferenceKey),
              ThemeMode.dark.name);
          expect(requests, isEmpty);
          expect(tester.takeException(), isNull);

          // Reopening after the earlier route transition must still work.
          await tester.tap(open);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          await tester.tap(find.widgetWithText(ListTile, 'Sáng'));
          await tester.pumpAndSettle();
          expect(find.text('Cài đặt'), findsOneWidget);
          expect(preferences.getString(ThemeModeController.preferenceKey),
              ThemeMode.light.name);
          expect(tester.takeException(), isNull);
        });
      }
    }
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
        expect(find.text('Thông tin hồ sơ'), findsNothing);
        expect(find.text('Mục tiêu & trình độ'), findsNothing);
        expect(find.text('Thời gian học mỗi ngày'), findsNothing);
        expect(find.text('Điều khoản & chính sách'), findsOneWidget);
        expect(find.text('Điều khoản sử dụng'), findsNothing);
        expect(find.text('Chính sách bảo mật'), findsNothing);
        expect(find.text('Tùy chỉnh'), findsOneWidget);
        expect(find.text('Ngôn ngữ giao diện'), findsNothing);
        expect(find.text('Tài khoản & hỗ trợ'), findsOneWidget);
        final version = find.byKey(const ValueKey('settings-build-version'));
        await tester.ensureVisible(version);
        await tester.pumpAndSettle();
        expect(version.hitTestable(), findsOneWidget);
        const name = appBuildName;
        const number = appBuildNumber;
        final suffix = number == null || number.isEmpty ? '' : '+$number';
        expect(tester.widget<Text>(version).data,
            name == null || name.isEmpty
                ? 'StudyDeck AI · Phiên bản 1.0.0+1'
                : 'StudyDeck AI · Phiên bản $name$suffix');
        expect(tester.getTopLeft(version).dy,
            greaterThan(tester.getBottomLeft(find.text('Đăng xuất')).dy));
        expect(tester.takeException(), isNull);
        expect(requests, isEmpty);
      });
    }
  }


  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('fitting Settings stays aligned and does not drag at '
          '$width dark=$dark', (tester) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await showSettings(tester, scale: 1.5, dark: dark);
        final header = find.text('Tùy chỉnh');
        final footer = find.byKey(const ValueKey('settings-build-version'));
        final scroll = find.byType(Scrollable);
        final barBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
        final initial = tester.getTopLeft(header);
        expect(initial.dy - barBottom, inInclusiveRange(0, 24));
        final position = tester.state<ScrollableState>(scroll).position;
        expect(position.maxScrollExtent, 0);
        expect(position.physics.shouldAcceptUserOffset(position), isFalse);
        expect(footer.hitTestable(), findsOneWidget);
        await tester.drag(scroll, const Offset(0, 150));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(header), initial);
        await tester.drag(scroll, const Offset(0, -150));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(header), initial);
        expect(tester.takeException(), isNull);
      });

      testWidgets('short Settings can scroll normally with header fixed on top '
          'at $width dark=$dark', (tester) async {
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await showSettings(tester, scale: 1.5, dark: dark);
        final header = find.text('Tùy chỉnh');
        final version = find.byKey(const ValueKey('settings-build-version'));
        final scroll = find.byType(Scrollable);
        final barBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
        final initial = tester.getTopLeft(header);
        expect(initial.dy - barBottom, inInclusiveRange(0, 24));
        final position = tester.state<ScrollableState>(scroll).position;
        await tester.ensureVisible(version);
        await tester.pumpAndSettle();
        expect(version.hitTestable(), findsOneWidget);
        expect(position.pixels, inInclusiveRange(0, position.maxScrollExtent));
        expect(tester.getBottomLeft(find.byType(AppBar)).dy, barBottom);
        position.jumpTo(position.minScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(header), initial);
        final before = position.pixels;
        await tester.drag(scroll, const Offset(130, 0));
        await tester.pumpAndSettle();
        expect(position.pixels, before);
        expect(tester.getTopLeft(header), initial);
        expect(tester.takeException(), isNull);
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
    await tester.ensureVisible(find.text('Điều khoản & chính sách'));
    await tester.tap(find.text('Điều khoản & chính sách'));
    await tester.pumpAndSettle();
    for (final title in ['Quản lý dữ liệu', 'Xóa tài khoản']) {
      final tile = find
          .ancestor(of: find.text(title), matching: find.byType(InkWell))
          .first;
      expect(tester.widget<InkWell>(tile).onTap, isNull);
    }
    expect(find.text('Chưa hỗ trợ'), findsWidgets);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'legal content opens and cancel sign-out leaves session untouched',
      (tester) async {
    await showSettings(tester);
    final entry = find.text('Điều khoản & chính sách');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    for (final policy in StudyDeckPolicy.values) {
      await tester.ensureVisible(find.text(policy.label));
      await tester.tap(find.text(policy.label));
      await tester.pumpAndSettle();
      expect(find.text(policy.title), findsOneWidget);
      await tester.ensureVisible(find.text('Đã hiểu'));
      await tester.tap(find.text('Đã hiểu'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.byTooltip('Đóng'));
    await tester.tap(find.byTooltip('Đóng'));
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
