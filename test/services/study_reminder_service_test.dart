import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/notifications/services/study_reminder_service.dart';

import '../support/fake_study_reminder_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserScope scope;
  late FakeStudyReminderPlatform platform;
  late StudyReminderService service;

  setUp(() {
    scope = UserScope.forTesting()..selectForTesting('fixture-owner-a');
    platform = FakeStudyReminderPlatform()..install();
    service = StudyReminderService(
      scope: scope,
      channel: FakeStudyReminderPlatform.channel,
      android: true,
    )..start();
  });

  tearDown(() {
    service.dispose();
    scope.dispose();
    platform.uninstall();
  });

  test('read is passive; explicit denial never arms a reminder', () async {
    final lease = scope.capture();
    expect((await service.status(lease)).enabled, false);
    expect(platform.count('requestPermission'), 0);
    final denied = await service.enableAt(lease, 7 * 60 + 15);
    expect(denied.enabled, false);
    expect(denied.permissionGranted, false);
    expect(platform.count('requestPermission'), 1);
    expect(platform.count('enable'), 0);
    expect(platform.minuteOfDay, isNull);
  });

  test('explicit grant, hour/minute, change and cancel use owner hash', () async {
    platform.grantOnRequest = true;
    final lease = scope.capture();
    final first = await service.enableAt(lease, 7 * 60 + 15);
    expect(first.enabled, true);
    expect(first.minuteOfDay, 435);
    expect(platform.owner, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(platform.owner, isNot('fixture-owner-a'));
    final changed = await service.enableAt(lease, 23 * 60 + 59);
    expect(changed.minuteOfDay, 1439);
    expect(platform.count('requestPermission'), 1);
    expect(platform.count('enable'), 2);
    expect((await service.disable(lease)).enabled, false);
    expect(platform.minuteOfDay, isNull);
  });

  test('startup with same owner preserves opt-in; a different owner resets',
      () async {
    platform.grantOnRequest = true;
    final lease = scope.capture();
    await service.enableAt(lease, 600);
    service.dispose();
    service = StudyReminderService(
      scope: scope,
      channel: FakeStudyReminderPlatform.channel,
      android: true,
    )..start();
    expect((await service.status(lease)).minuteOfDay, 600);
    scope.selectForTesting('fixture-owner-b');
    expect((await service.status(scope.capture())).enabled, false);
    expect(platform.minuteOfDay, isNull);
    expect(platform.count('enable'), 1);
  });

  test('same owner logout/relogin generation clears prior reminder', () async {
    platform.grantOnRequest = true;
    final oldLease = scope.capture();
    await service.enableAt(oldLease, 600);
    scope.selectForTesting(null);
    scope.selectForTesting('fixture-owner-a');
    expect((await service.status(scope.capture())).enabled, false);
    expect(platform.minuteOfDay, isNull);
    expect(oldLease.isCurrent, false);
    await expectLater(service.enableAt(oldLease, 700),
        throwsA(isA<UserScopeException>()));
    expect(platform.count('enable'), 1);
  });

  test('permission completing after owner switch cannot arm stale owner',
      () async {
    platform.pendingPermission = Completer<bool>();
    final oldLease = scope.capture();
    final action = service.enableAt(oldLease, 1110);
    final rejected = expectLater(action, throwsA(isA<UserScopeException>()));
    // Wait for the mocked permission request, not a real OS dialog.
    for (var attempt = 0;
        platform.count('requestPermission') == 0 && attempt < 20;
        attempt++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(platform.count('requestPermission'), 1);
    scope.selectForTesting('fixture-owner-b');
    expect((await service.status(scope.capture())).enabled, false);
    platform.pendingPermission!.complete(true);
    await rejected;
    expect(platform.count('enable'), 0);
    expect(platform.minuteOfDay, isNull);
  });

  test('guest cannot ask for permission and unsupported platform is inert',
      () async {
    scope.selectForTesting(null);
    final guest = scope.capture();
    await expectLater(service.enableAt(guest, 600),
        throwsA(isA<UserScopeException>()));
    expect(platform.count('requestPermission'), 0);
    final unsupported = StudyReminderService(
      scope: scope,
      channel: FakeStudyReminderPlatform.channel,
      android: false,
    )..start();
    expect(unsupported.supported, false);
    await expectLater(
        unsupported.enableAt(guest, 600), throwsA(isA<UnsupportedError>()));
    unsupported.dispose();
    expect(platform.count('enable'), 0);
  });

  test('malformed status is not represented as enabled', () async {
    platform.corruptStatus = true;
    await expectLater(
        service.status(scope.capture()), throwsA(isA<FormatException>()));
    expect(platform.count('requestPermission'), 0);
  });

  test('permission revoked clears prior configuration in native contract',
      () async {
    platform.grantOnRequest = true;
    final lease = scope.capture();
    await service.enableAt(lease, 600);
    platform.permission = false;
    final after = await service.status(lease);
    expect(after.enabled, false);
    expect(after.minuteOfDay, isNull);
    expect(platform.count('requestPermission'), 1);
  });
}
