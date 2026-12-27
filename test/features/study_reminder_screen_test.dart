import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/notifications/screens/study_reminder_screen.dart';
import 'package:studydeck_ai/features/notifications/services/study_reminder_service.dart';

import '../support/fake_study_reminder_platform.dart';

void main() {
  late UserScope scope;
  late FakeStudyReminderPlatform platform;
  late StudyReminderService service;

  setUp(() {
    scope = UserScope.forTesting();
    platform = FakeStudyReminderPlatform()..install();
    service = StudyReminderService(
      scope: scope,
      channel: FakeStudyReminderPlatform.channel,
      android: true,
    );
  });

  tearDown(() {
    service.dispose();
    scope.dispose();
    platform.uninstall();
  });

  Future<void> launch(
    WidgetTester tester, {
    StudyReminderService? overrideService,
    double width = 390,
    bool dark = false,
  }) async {
    // Start the owner synchronization in the WidgetTest fake-async zone.
    // setUp() runs outside it; caching that pending Future stalls the
    // loading animation even though the MethodChannel mock is responsive.
    scope.selectForTesting('fixture-a');
    (overrideService ?? service).start();
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: StudyReminderScreen(service: overrideService ?? service),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('passive, explicit grant, save and cancel at $width dark=$dark',
          (tester) async {
        await launch(tester, width: width, dark: dark);
        expect(find.text('Đang tắt'), findsOneWidget);
        expect(platform.count('requestPermission'), 0);
        expect(platform.count('enable'), 0);
        // Select the adjacent hour through the real dropdown menu.
        final hours = find.byKey(const ValueKey('Giờ'));
        await tester.ensureVisible(hours);
        await tester.tap(hours);
        await tester.pumpAndSettle();
        final option = find.text('18').hitTestable();
        expect(option, findsOneWidget);
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(tester.widget<DropdownButton<int>>(hours).value, 18);
        final minutes = find.byKey(const ValueKey('Phút'));
        await tester.ensureVisible(minutes);
        await tester.tap(minutes);
        await tester.pumpAndSettle();
        final minute = find.text('01').hitTestable();
        expect(minute, findsOneWidget);
        await tester.tap(minute);
        await tester.pumpAndSettle();
        expect(tester.widget<DropdownButton<int>>(minutes).value, 1);
        await tapText(tester, 'Bật nhắc nhở');
        expect(find.text('Đang tắt'), findsOneWidget);
        expect(find.textContaining('Chưa bật được nhắc nhở'), findsOneWidget);
        expect(platform.count('enable'), 0);
        platform.grantOnRequest = true;
        await tapText(tester, 'Bật nhắc nhở');
        expect(find.text('Đã đặt · 18:01'), findsOneWidget);
        expect(platform.lastEnabledMinute, 1081);
        await tester.ensureVisible(minutes);
        await tester.tap(minutes);
        await tester.pumpAndSettle();
        final updatedMinute = find.text('02').hitTestable();
        expect(updatedMinute, findsOneWidget);
        await tester.tap(updatedMinute);
        await tester.pumpAndSettle();
        await tapText(tester, 'Lưu giờ nhắc');
        expect(find.text('Đã đặt · 18:02'), findsOneWidget);
        expect(platform.lastEnabledMinute, 1082);
        expect(platform.count('requestPermission'), 2);
        await tapText(tester, 'Tắt nhắc nhở');
        expect(find.text('Đang tắt'), findsOneWidget);
        expect(platform.minuteOfDay, isNull);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('stale account hides selected time and all mutation actions',
      (tester) async {
    platform.grantOnRequest = true;
    await launch(tester);
    await tapText(tester, 'Bật nhắc nhở');
    expect(find.text('Đã đặt · 19:00'), findsOneWidget);
    scope.selectForTesting('fixture-b');
    await tester.pumpAndSettle();
    expect(find.text('Đã đặt · 19:00'), findsNothing);
    expect(find.text('Tắt nhắc nhở'), findsNothing);
    expect(find.text('Cần đăng nhập lại'), findsOneWidget);
    expect(platform.minuteOfDay, isNull);
  });

  testWidgets('read failure allows retry, never creates a false enabled state',
      (tester) async {
    platform.failNextStatus = true;
    await launch(tester);
    expect(find.text('Chưa xác nhận được nhắc nhở'), findsOneWidget);
    expect(find.text('Bật nhắc nhở'), findsNothing);
    await tapText(tester, 'Thử lại');
    expect(find.text('Đang tắt'), findsOneWidget);
    expect(platform.count('enable'), 0);
    expect(platform.count('requestPermission'), 0);
  });

  testWidgets('unsupported Web/platform clearly has no scheduling control',
      (tester) async {
    final unsupported = StudyReminderService(
      scope: scope,
      channel: FakeStudyReminderPlatform.channel,
      android: false,
    );
    final before = platform.count('status');
    await launch(tester, overrideService: unsupported);
    expect(find.text('Chỉ hỗ trợ trên Android'), findsOneWidget);
    expect(find.text('Bật nhắc nhở'), findsNothing);
    expect(platform.count('status'), before);
    expect(platform.count('requestPermission'), 0);
  });
}
