// Synthetic current public catalogue and authenticated-read contract fixture.
// No network, real account, keys, attempt or score writes.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/reading_review_recommendation.dart';

import 'catalog_fixture.dart';

const _id = 'cam-15-4';
const _owner = 'reading-starter-fixture';
String _questionId(int n) => '${_id}_q$n';
int _part(int n) => n <= 13 ? 1 : (n <= 26 ? 2 : 3);
String _title(int part) => 'Fixture passage $part';
String _body(int part) => '<p>Fixture passage $part.</p>';
String _prompt(int n) => 'Fixture question $n';

void main() {
  var mode = 'ready';
  final reads = <String>[];
  useCatalogFixture(assessmentRpc: (request) {
    final path = request.url.pathSegments.last;
    if (path == 'reading_tests') {
      reads.add('catalog');
      if (mode == 'absent') return [];
      return [
        {
          'id': _id,
          'title': 'Reading fixture',
          'book_series': 15,
          'test_number': 4,
          'total_questions': 40,
        },
      ];
    }
    if (path == 'reading_passages') {
      reads.add('passages');
      return [
        for (var part = 1; part <= 3; part++)
          {
            'id': 'part-$part',
            'title': _title(part),
            'part_number': part,
            'content_html': _body(part),
          },
      ];
    }
    if (path == 'reading_questions') {
      reads.add('questions');
      return [
        for (var n = 1; n <= 40; n++)
          {
            'id': _questionId(n),
            'passage_id': 'part-${_part(n)}',
            'question_number': n,
            'question_type': n == 1 ? 'tfng' : 'fill-blank',
            'question_text': _prompt(n),
          }
      ];
    }
    if (path == 'get_reading_full_exam') {
      reads.add(path);
      expect(jsonDecode(request.body), {'p_test_id': _id});
      if (mode == 'switch') {
        UserScope.instance.selectForTesting('different-owner');
        UserScope.instance.selectForTesting(_owner);
      }
      if (mode == 'preview') return {};
      return {
        'resource_id': _id,
        'kind': 'reading',
        'sections': [
          for (var part = 1; part <= 3; part++)
            {'id': 'part-$part', 'title': _title(part), 'body': _body(part)},
        ],
        'questions': [
          for (var n = 1; n <= (mode == 'incomplete' ? 39 : 40); n++)
            {
              'id': _questionId(n),
              'number': n,
              'prompt': mode == 'changed' && n == 1 ? 'Different' : _prompt(n),
              'type': n == 1 ? 'tfng' : 'fill-blank',
              'options': null,
              if (mode == 'leak' && n == 1) 'answer': 'Fixture forbidden key',
            },
        ],
      };
    }
    if (path.startsWith('begin_') || path.startsWith('submit_')) {
      fail('Recommendation must not mutate an attempt');
    }
    return null;
  });

  setUp(() {
    mode = 'ready';
    reads.clear();
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(_owner);
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<FirstLessonSuggestion?> suggest() =>
      FirstLessonService().suggest(PracticePriority.reading);

  test('ready exact Reading is an automatic starter without a receipt', () async {
    final lesson = await suggest();
    expect(lesson?.id, _id);
    expect(lesson?.title, 'Cambridge 15 · Test 4');
    expect(lesson?.route, '/reading?test=cam-15-4');
    expect(reads, contains('get_reading_full_exam'));
    final launch = lesson!.extra as ReadingReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    mode = 'preview';
    expect(await launch.revalidate(), isFalse);
    expect(await suggest(), isNull);
  });

  test('missing/preview/partial/mismatched/leaked source never becomes a starter',
      () async {
    for (final status in ['absent', 'preview', 'incomplete', 'changed', 'leak']) {
      mode = status;
      expect(await suggest(), isNull, reason: status);
    }
  });

  test('same owner generation switch during read and guest are not admitted', () async {
    mode = 'switch';
    expect(await suggest(), isNull);
    UserScope.instance.selectForTesting(null);
    reads.clear();
    expect(await suggest(), isNull);
    expect(reads, isEmpty);
  });

  for (final revoke in [false, true]) {
    testWidgets('actual Reading route revalidates starter; revoked=$revoke', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lesson = await tester.runAsync(suggest);
      expect(lesson?.route, '/reading?test=cam-15-4');
      final actual = userRoutes.whereType<GoRoute>()
          .singleWhere((route) => route.path == '/reading');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Start'))),
        actual,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      if (revoke) mode = 'preview';
      router.push<void>(lesson!.route);
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text('Làm đề 40 câu'), revoke ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
