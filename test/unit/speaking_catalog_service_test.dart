import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/services/speaking_service.dart';
import '../features/speaking_cloud_fixture.dart';

void main() {
  test(
      'Speaking pages preserve raw data, deduplicate concurrent loads and cache success',
      () async {
    final requests = <http.Request>[];
    final client = SupabaseClient('https://speaking.invalid', 'public-test',
        httpClient: speakingFixture(requests: requests));
    final service = SpeakingService(client: client);
    final results =
        await Future.wait([service.loadForecast(), service.loadForecast()]);
    expect(results.first.values.map((v) => v.length).toList(), [2, 44, 66]);
    expect(identical(results.first, results.last), true);
    expect(requests.length, 7);
    expect(requests.every((r) => r.method == 'GET'), true);
    expect(
        requests.skip(1).every((r) =>
            r.url.queryParameters['order'] ==
            'order_index.asc.nullslast,id.asc.nullslast'),
        true);
    await service.loadForecast();
    expect(requests.length, 7);
    await client.dispose();
  });
  test('Fresh reference projection bypasses cached data and rechecks publication', () async {
    final requests = <http.Request>[];
    var mode = 'none';
    final client = SupabaseClient('https://speaking.invalid', 'public-test',
        httpClient: speakingFixture(fault: () => mode, requests: requests));
    addTearDown(client.dispose);
    final service = SpeakingService(client: client);
    final cached = await service.loadForecast();
    expect(requests.length, 7);
    final fresh = await service.loadFreshReferenceForecast();
    expect(fresh.values.fold<int>(0, (sum, rows) => sum + rows.length), 112);
    expect(identical(cached, fresh), isFalse);
    expect(requests.length, 15);
    expect(requests.sublist(7).where((r) =>
        r.url.path.endsWith('/courses')).length, 2);
    expect(identical(await service.loadForecast(), cached), isTrue);
    expect(requests.length, 15);
    for (final fault in ['wrong-scope', 'wrong-authorization',
        'invalid-source-hashes', 'unready']) {
      mode = fault;
      await expectLater(service.loadFreshReferenceForecast(), throwsFormatException);
      expect(identical(await service.loadForecast(), cached), isTrue);
    }
  });

  test('Publication changed mid-read fails closed and fresh retry works', () async {
    var mode = 'changed-release';
    final client = SupabaseClient('https://speaking.invalid', 'public-test',
        httpClient: speakingFixture(fault: () => mode));
    addTearDown(client.dispose);
    final service = SpeakingService(client: client);
    await expectLater(service.loadFreshReferenceForecast(), throwsFormatException);
    mode = 'none';
    final fresh = await service.loadFreshReferenceForecast();
    expect(fresh.values.fold<int>(0, (sum, rows) => sum + rows.length), 112);
  });

  for (final mode in [
    'network',
    'unready',
    'missing',
    'duplicate',
    'order',
    'cue'
  ]) {
    test('$mode fails without fixture fallback and a later retry succeeds',
        () async {
      var current = mode;
      final client = SupabaseClient('https://speaking.invalid', 'public-test',
          httpClient: speakingFixture(fault: () => current));
      final service = SpeakingService(client: client);
      await expectLater(
          service.loadForecast(),
          throwsA(mode == 'network'
              ? isA<PostgrestException>()
              : isA<FormatException>()));
      current = 'none';
      final data = await service.loadForecast();
      expect(data.values.fold<int>(0, (sum, v) => sum + v.length), 112);
      await client.dispose();
    });
  }
}
