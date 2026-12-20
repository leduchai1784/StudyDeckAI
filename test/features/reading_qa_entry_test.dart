import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/assessment/screens/server_assessment_screen.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('actual route only exists in the explicit opt-in build', () {
    final paths = userRoutes.whereType<GoRoute>().map((route) => route.path);
    expect(paths, contains('/reading'));
    expect(
      paths.contains('/reading/qa'),
      const bool.fromEnvironment('STUDYDECK_READING_QA'),
    );
  });

  group('Private Reading catalog', () {
    late List<http.Request> requests;
    late UserScope scope;
    late SupabaseClient client;

    // Supabase starts a real JSON isolate. Keep its lifecycle outside the
    // widget test's simulated clock, as in the Reading practice-flow tests.
    setUp(() {
      requests = <http.Request>[];
      scope = UserScope.forTesting()..selectForTesting('qa-fixture');
      client = SupabaseClient('https://synthetic.invalid', 'public-test',
          httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200,
            request: request, headers: {'content-type': 'application/json'});
      }));
    });

    tearDown(() async {
      scope.dispose();
      await client.dispose();
    });

    testWidgets('QA screen uses only the private catalog and no fallback',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ServerAssessmentScreen(
          kind: 'reading',
          readingQaOnly: true,
          service: AssessmentService(client, scope: scope),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Reading QA'), findsOneWidget);
      expect(find.text('Chưa có bài sẵn sàng'), findsOneWidget);
      expect(requests.single.url.path, endsWith('/list_reading_qa_assessments'));
      expect(requests.single.body, isNot(contains('qa-fixture')));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
