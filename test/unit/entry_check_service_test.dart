import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late EntryCheckService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('a');
    service = EntryCheckService(scope: scope);
  });
  tearDown(() => scope.dispose());

  for (final form in [EntryCheckForms.ten, EntryCheckForms.twelve]) {
    test('${form.id}: draft restart/back/defer/pinned form/complete', () async {
      expect(await service.load(), isNull);
      expect((await service.inviteIfAbsent()).status, EntryCheckStatus.invited);
      await service.start(form.id);
      await service.answer('q1', 'a');
      await service.moveTo(3);
      service = EntryCheckService(scope: scope);
      expect((await service.load())!.currentIndex, 3);
      await service.moveTo(0);
      expect((await service.load())!.answers, {'q1': 'a'});
      final deferred = await service.defer();
      expect(deferred.score, isNull);
      expect(deferred.status, EntryCheckStatus.deferred);
      expect(
          (await service.inviteIfAbsent()).status, EntryCheckStatus.deferred);
      final resumed = await service.start(form == EntryCheckForms.ten
          ? EntryCheckForms.twelve.id
          : EntryCheckForms.ten.id);
      expect(resumed.formId, form.id);
      expect(resumed.answers, {'q1': 'a'});
      await expectLater(service.complete(), throwsStateError);
      for (final q in form.questions) {
        await service.answer(q.id, q.correctChoiceId);
      }
      final completed = await service.complete();
      expect(completed.score!.correct, form.questions.length);
      expect((await EntryCheckService(scope: scope).load())!.score!.total,
          form.questions.length);
      expect((await service.defer()).status, EntryCheckStatus.completed);
      expect((await service.start(EntryCheckForms.ten.id)).formId, form.id);
      await expectLater(service.answer('q1', 'b'), throwsStateError);
    });
  }
  test('skip before start persists without a zero score', () async {
    final skipped = await service.defer();
    expect(skipped.formId, isNull);
    expect(skipped.score, isNull);
    expect((await EntryCheckService(scope: scope).load())!.status,
        EntryCheckStatus.deferred);
  });
  test('malformed commands cannot mutate the saved draft', () async {
    await expectLater(service.start('unknown'), throwsArgumentError);
    expect(await service.load(), isNull);
    await service.start(EntryCheckForms.ten.id);
    await service.answer('q1', 'a');
    await expectLater(service.answer('q11', 'a'), throwsFormatException);
    await expectLater(service.answer('q1', 'z'), throwsFormatException);
    await expectLater(service.moveTo(-1), throwsRangeError);
    await expectLater(service.moveTo(10), throwsRangeError);
    expect((await service.load())!.answers, {'q1': 'a'});
    expect((await service.load())!.currentIndex, 0);
  });
  test('parallel answer/move operations retain all updates atomically',
      () async {
    await service.start(EntryCheckForms.ten.id);
    await Future.wait([
      service.answer('q1', 'a'),
      service.answer('q2', 'c'),
      service.moveTo(1)
    ]);
    final state = (await service.load())!;
    expect(state.answers, {'q1': 'a', 'q2': 'c'});
    expect(state.currentIndex, 1);
  });
  test('A B A isolates drafts and permanently invalidates old service',
      () async {
    await service.start(EntryCheckForms.ten.id);
    await service.answer('q1', 'a');
    scope.selectForTesting('b');
    await expectLater(
        service.answer('q2', 'c'), throwsA(isA<UserScopeException>()));
    await expectLater(service.moveTo(2), throwsA(isA<UserScopeException>()));
    final b = EntryCheckService(scope: scope);
    expect(await b.load(), isNull);
    await b.defer();
    scope.selectForTesting('a');
    expect(
        (await EntryCheckService(scope: scope).load())!.answers, {'q1': 'a'});
    await expectLater(service.load(), throwsA(isA<UserScopeException>()));
  });
  test('queued A answer/move reject account switch before transaction',
      () async {
    await service.start(EntryCheckForms.ten.id);
    final storage = UserScopedStorage(scope: scope);
    final entered = Completer<void>();
    final release = Completer<void>();
    final blocker = storage.run(() async {
      entered.complete();
      await release.future;
    });
    await entered.future;
    final blockerCheck =
        expectLater(blocker, throwsA(isA<UserScopeException>()));
    final answerCheck = expectLater(
        service.answer('q1', 'a'), throwsA(isA<UserScopeException>()));
    final moveCheck =
        expectLater(service.moveTo(2), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('b');
    release.complete();
    await Future.wait([blockerCheck, answerCheck, moveCheck]);
    expect(await EntryCheckService(scope: scope).load(), isNull);
    scope.selectForTesting('a');
    final state = (await EntryCheckService(scope: scope).load())!;
    expect(state.answers, isEmpty);
    expect(state.currentIndex, 0);
  });
  test('unknown/corrupt stored forms fail closed without overwrite', () async {
    final storage = UserScopedStorage(scope: scope);
    for (final raw in [
      '{broken',
      jsonEncode({
        'schemaVersion': 1,
        'formId': 'future_form',
        'status': 'inProgress',
        'currentIndex': 0,
        'answers': <String, String>{}
      })
    ]) {
      await storage.run(() async {
        await (await storage.open())
            .setString(EntryCheckService.storageKey, raw);
      });
      await expectLater(service.load(), throwsFormatException);
      await expectLater(service.inviteIfAbsent(), throwsFormatException);
      await expectLater(
          service.start(EntryCheckForms.ten.id), throwsFormatException);
      await storage.run(() async {
        expect((await storage.open()).getString(EntryCheckService.storageKey),
            raw);
      });
    }
  });
  test('signed out writes rejected', () async {
    scope.selectForTesting(null);
    final guest = EntryCheckService(scope: scope);
    expect(await guest.load(), isNull);
    await expectLater(
        guest.inviteIfAbsent(), throwsA(isA<UserScopeException>()));
  });
}
