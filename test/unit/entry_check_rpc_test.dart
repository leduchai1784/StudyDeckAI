import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_sync.dart';

void main() {
  late SupabaseClient client;
  late UserScope scope;
  late SupabaseEntryCheckRemote remote;
  late Future<http.Response> Function(http.Request) rpc;
  final state = EntryCheckState(status: EntryCheckStatus.invited);
  const operation = '11111111-1111-4111-8111-111111111111';
  Map<String, Object?> envelope() => {
        'state': state.toJson(),
        'revision': 1,
        'operation_id': operation,
        'updated_at': '2026-12-16T05:00:00Z',
        'result': null,
      };
  http.Response json(Object? value, [int status = 200]) =>
      http.Response(jsonEncode(value), status,
          headers: {'content-type': 'application/json'});
  setUp(() async {
    rpc = (_) async => json(null);
    client = SupabaseClient(
        'https://entry-sync-fixture.invalid', 'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return json({
          'access_token': 'fake-access-token',
          'refresh_token': 'fake-refresh-token',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': '22222222-2222-4222-8222-222222222222',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'entry@example.test',
            'created_at': '2026-12-16T00:00:00Z',
          },
        });
      }
      if (request.url.path == '/auth/v1/logout') {
        return http.Response('', 204, request: request);
      }
      final response = await rpc(request);
      return http.Response(response.body, response.statusCode,
          headers: response.headers, request: request);
    }));
    await client.auth.signInWithPassword(
        email: 'entry@example.test', password: 'test-password');
    scope = UserScope.forTesting()..attach(client);
    remote = SupabaseEntryCheckRemote(client, scope.capture());
  });
  tearDown(() async {
    scope.dispose();
    await client.dispose();
  });

  test('RPC sends state/revision/operation only; never caller user id',
      () async {
    final requests = <http.Request>[];
    rpc = (request) async {
      requests.add(request);
      return json(envelope());
    };
    expect((await remote.fetch())!.revision, 1);
    final saved =
        await remote.save(state, expectedRevision: 0, operationId: operation);
    expect(saved.operationId, operation);
    expect(requests.first.url.path, '/rest/v1/rpc/get_entry_check_state');
    expect(jsonDecode(requests.first.body), {});
    expect(requests.last.url.path, '/rest/v1/rpc/save_entry_check_state');
    expect(jsonDecode(requests.last.body), {
      'p_state': state.toJson(),
      'p_expected_revision': 0,
      'p_operation_id': operation,
    });
  });

  test('missing RPC is unavailable, and CAS has a typed conflict', () async {
    rpc = (_) async =>
        json({'code': 'PGRST202', 'message': 'Missing function'}, 404);
    await expectLater(
        remote.fetch(), throwsA(isA<EntryCheckRemoteUnavailable>()));
    rpc = (_) async =>
        json({'code': 'PT409', 'message': 'entry_check_conflict'}, 409);
    await expectLater(
        remote.save(state, expectedRevision: 0, operationId: operation),
        throwsA(isA<EntryCheckRemoteConflict>()));
  });

  test('late response after sign-out cannot expose previous account state',
      () async {
    final entered = Completer<void>();
    final response = Completer<http.Response>();
    rpc = (_) {
      entered.complete();
      return response.future;
    };
    final pending = remote.fetch();
    final rejected = expectLater(pending, throwsA(isA<UserScopeException>()));
    await entered.future;
    await client.auth.signOut(scope: SignOutScope.local);
    response.complete(json(envelope()));
    await rejected;
  });

  test('malformed acknowledgement cannot be interpreted as a synced record',
      () async {
    rpc = (_) async => json({...envelope(), 'revision': 0});
    await expectLater(remote.fetch(), throwsFormatException);
    rpc = (_) async => json({...envelope(), 'updated_at': 'not-a-server-time'});
    await expectLater(remote.fetch(), throwsFormatException);
  });
}
