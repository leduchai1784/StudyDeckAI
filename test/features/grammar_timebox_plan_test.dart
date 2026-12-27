import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';

import 'catalog_fixture.dart';

class _TimeboxRepo extends MaterialProgressRepository {
  _TimeboxRepo(this.dueCards) : super(loadIpa: false);

  final int dueCards;

  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
        modules: const [MaterialModuleProgress(MaterialModule.grammar, [])],
        dueCards: dueCards,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
  // Exercise the actual Cloud Grammar catalog loader and timebox selector
  // with a read-only public projection. No planGrammarLoader shortcut.
  useCatalogFixture(grammarLessons: [
    {
      'id': 'timebox-lesson',
      'title': 'Long Grammar lesson',
      'category': 'reference',
      'durationMinutes': 120,
      'subtopics': [
        {
          'id': 'timebox-section',
          'title': 'Published practice',
          'questions': [
            {
              'id': 'fixture-question',
              'questionText': 'Choose a word',
              'options': ['one', 'two'],
            },
          ],
        },
      ],
    },
  ]);

  for (final fixture in [
    (due: 0, width: 320.0, unavailable: false),
    (due: 2, width: 390.0, unavailable: false),
    (due: 2, width: 390.0, unavailable: true),
  ]) {
    testWidgets(
      'Grammar proposed minutes; due=${fixture.due} unavailable=${fixture.unavailable}',
      (tester) async {
        tester.view.physicalSize = Size(fixture.width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('timebox-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        CloudLearningCatalog.instance.clearCache();

        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setInt('roadmap.minutes', 10);
          await prefs.setStringList('roadmap.skills', ['grammar']);
          if (fixture.unavailable) {
            // Corrupt present draft cannot be treated as a new section.
            await prefs.setString(
                GrammarStudyCheckpointRepository.draftKey('timebox-lesson'),
                'bad-draft');
          }
        });
        final before = await storage.run(
            () async => (await storage.open()).getKeys());
        await tester.runAsync(
            () => CloudLearningCatalog.instance.load('grammar'));
        Object? arguments;
        final router = GoRouter(initialLocation: '/profile/roadmap', routes: [
          GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(
              repository: _TimeboxRepo(fixture.due),
            ),
          ),
          GoRoute(
            path: '/grammar/lesson',
            builder: (_, state) {
              arguments = state.extra;
              return const Scaffold(body: Text('Grammar route'));
            },
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();

        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();

        final remaining = fixture.due > 0 ? 5 : 10;
        final timebox = find.text('Học trong $remaining phút');
        expect(find.text('Ôn thẻ đến hạn'),
            fixture.due > 0 ? findsOneWidget : findsNothing);
        expect(await storage.run(
            () async => (await storage.open()).getKeys()), before);
        final draft = await storage.run(() async =>
            (await storage.open()).getString(
                GrammarStudyCheckpointRepository.draftKey('timebox-lesson')));
        if (fixture.unavailable) {
          expect(timebox, findsNothing);
          expect(find.text('5/10 phút đề xuất'), findsOneWidget);
          expect(find.text('10/10 phút đề xuất'), findsNothing);
          expect(find.textContaining('Bài Ngữ pháp mới ngắn nhất'),
              findsOneWidget);
          expect(draft, 'bad-draft');
          expect(tester.takeException(), isNull);
          return;
        }
        expect(timebox, findsOneWidget);
        expect(find.text('10/10 phút đề xuất'), findsOneWidget);
        expect(find.text('5/10 phút đề xuất'), findsNothing);
        expect(find.textContaining('Bài Ngữ pháp mới ngắn nhất'), findsNothing);
        expect(find.textContaining('không phải ước tính hoàn thành bài'),
            findsOneWidget);
        expect(find.textContaining('Thời gian học thực được ghi riêng.'),
            findsOneWidget);
        expect(draft, isNull);

        await tester.ensureVisible(timebox);
        await tester.tap(timebox);
        await tester.pumpAndSettle();
        expect(find.text('Grammar route'), findsOneWidget);
        final payload = Map<String, dynamic>.from(arguments as Map);
        expect(payload.remove('launchLease'),
            isA<UserLease>().having((lease) => lease.isCurrent, 'current', isTrue));
        expect(payload, {
          'lessonId': 'timebox-lesson',
          'startSubtopicId': 'timebox-section',
          'sessionMinutes': remaining,
        });
        expect(tester.takeException(), isNull);
      },
      skip: !CloudLearningCatalog.enabled,
    );
  }
}
