// Opt-in real Cloud catalog reads; no recording, grading or provider requests.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/services/speaking_service.dart';

void main() {
  test('live Speaking exactly preserves all112 topics and576 questions',
      () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
    try {
      final data = await SpeakingService(client: client).loadForecast();
      var total = 0;
      for (final entry in data.entries) {
        final original =
            jsonDecode(File('assets/data/${entry.key}').readAsStringSync());
        expect(entry.value, original);
        for (final item in entry.value) {
          total += item['questions'] is List
              ? (item['questions'] as List).length
              : 1 + (item['part3Questions'] as List).length;
        }
      }
      expect(total, 576);
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_SPEAKING_READ'),
      timeout: const Timeout(Duration(minutes: 2)));
}
