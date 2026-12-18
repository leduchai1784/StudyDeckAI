import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';

void main() {
  late SupabaseClient client;
  late ListeningService service;
  setUp(() {
    client = SupabaseClient('https://dictation-test.invalid', 'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
      final rows = request.url.path.endsWith('/dictation_sentences')
          ? [
              {'sentence_number': 1, 'target_text': 'Real practice sentence.'}
            ]
          : [
              {
                'id': 'a',
                'title': 'Higher band',
                'band_level': 'Band 6.5 - 7.5',
                'category': 'numbers'
              },
              {
                'id': 'b',
                'title': 'Lower band',
                'band_level': 'Band 4.0 - 5.0',
                'category': 'spelling'
              },
            ];
      return http.Response(jsonEncode(rows), 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    service = ListeningService(client: client);
    ListeningService.overrideForTesting = service;
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    await client.dispose();
  });

  test('owner-authorized public self-practice loads actual sentences',
      () async {
    const summary = DictationExercise(
        id: 'a',
        title: 'Practice',
        bandLevel: 'Band 6.5 - 7.5',
        sourceTopic: '',
        durationMinutes: 1,
        sentences: []);
    final detail = await service.fetchDictationDetail(summary);
    expect(detail.sentences.single.targetText, 'Real practice sentence.');
    expect(detail.sentences.single.audioUrl, isNull);
  });

  testWidgets('band choices come from downloaded rows and filter real items',
      (tester) async {
    await tester.runAsync(() => service.fetchDictationExercises());
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const DictationLibraryScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();
    final bandMenu = find.byType(DropdownButton<String>).last;
    await tester.tap(bandMenu);
    await tester.pumpAndSettle();
    expect(find.text('Band 5.5 - 7.0'), findsNothing);
    final choice = find.text('Band 4.0 - 5.0').last;
    expect(choice, findsOneWidget);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Lower band'), findsOneWidget);
    expect(find.text('Higher band'), findsNothing);
  });

  testWidgets('ascending band sort changes exercise order', (tester) async {
    await tester.runAsync(() => service.fetchDictationExercises());
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme, home: const DictationLibraryScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gợi ý nhất'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Band điểm tăng dần'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Lower band')).dy,
        lessThan(tester.getTopLeft(find.text('Higher band')).dy));
  });

  test('incomplete or denied public content never falls back to a fixture',
      () async {
    const summary = DictationExercise(
        id: 'missing',
        title: 'Unavailable',
        bandLevel: '',
        sourceTopic: '',
        durationMinutes: 1,
        sentences: []);
    for (final status in [200, 403]) {
      final unavailable = SupabaseClient(
          'https://dictation-denied.invalid', 'public-test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async => http.Response(
              status == 200
                  ? '[]'
                  : '{"message":"permission denied","code":"42501"}',
              status,
              request: request,
              headers: {'content-type': 'application/json'})));
      try {
        await expectLater(
            ListeningService(client: unavailable).fetchDictationDetail(summary),
            throwsA(status == 200
                ? isA<FormatException>()
                : isA<PostgrestException>()));
      } finally {
        await unavailable.dispose();
      }
    }
  });
}
