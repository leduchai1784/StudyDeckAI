import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import '../support/ipa_practice_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'Progress-center IPA cache read never refreshes or syncs; practice keeps default sync',
      () async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('cache-owner');
    final storage = UserScopedStorage();
    final attempt =
        IpaPracticeAttempt.start(pair).answer(pair.questions.first, 'bad');
    final raw = jsonEncode({
      'version': 1,
      'attempts': [
        {
          'state': attempt.toJson(),
          'revision': 0,
          'operation_id': newIpaPracticeId(),
          'pending': true,
          'conflict': false,
        }
      ]
    });
    await storage.run(
        () async => (await storage.open()).setString('ipa_practice_v1', raw));
    final remote = FakeIpaRemote();
    final service = IpaProgressService(remote: remote);
    await service.load(synchronize: false);
    expect(service.attempt(attempt.id)!.answers, {'q1': 'bad'});
    expect(service.statusFor(attempt.id), IpaSyncStatus.pending);
    expect(remote.rows, isEmpty);
    expect(
        await storage.run(
            () async => (await storage.open()).getString('ipa_practice_v1')),
        raw);
    await service.load();
    expect(remote.rows.keys, [attempt.id]);
    expect(service.statusFor(attempt.id), IpaSyncStatus.saved);
    service.dispose();
    UserScope.instance.selectForTesting(null);
  });
}
