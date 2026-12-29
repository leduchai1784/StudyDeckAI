import 'dart:convert';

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
  var resumeSource = false;
  var sourcePending = false;
  var assessmentAvailable = true;
  var sourceChanged = false;
  const lessonId = 'grm_02_nouns';
  const sectionId = 'grm-nouns_sub_5';
  List<Map<String, dynamic>> questions({bool changed = false}) => [
    for (var i = 0; i < 43; i++)
      {
        'id': 'fixture-$i',
        'questionText': changed && i == 0 ? 'Changed source' : 'Choose $i',
        'options': ['one', 'two'],
      }
  ];
  Map<String, dynamic> section() => {
    'id': sectionId,
    'title': 'Current section',
    'theoryContent': ['Actual Nouns theory fixture'],
    'questions': questions(changed: sourceChanged),
  };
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
          'theoryContent': ['Actual published theory'],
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
  ], assessmentRpc: (request) {
    if (!resumeSource) return null;
    if (request.url.path.endsWith('/rpc/get_grammar_nouns_section')) {
      return assessmentAvailable ? section() : [];
    }
    if (!request.url.path.endsWith('/rpc/get_catalog_lessons')) return null;
    final params = jsonDecode(request.body) as Map<String, dynamic>;
    if (params['p_course_id'] != 'grammar') return null;
    return [
      {
        'id': 'grammar-0',
        'course_id': 'grammar',
        'title': 'Current Nouns lesson',
        'order_index': 0,
        'content': jsonEncode({
          'format': 'studydeck.catalog.lesson.v1',
          'kind': 'grammar_lesson',
          'external_id': lessonId,
          'payload': {
            'id': lessonId,
            'title': 'Current Nouns lesson',
            'category': 'reference',
            if (sourcePending) 'review_status': 'pending',
            'durationMinutes': 120,
            'subtopics': [section()],
          },
        }),
      },
    ];
  });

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
        expect(find.textContaining('Ngữ pháp · Lý thuyết · Long Grammar lesson'), findsOneWidget);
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
          'startWithTheory': true,
          'sessionMinutes': remaining,
        });
        expect(tester.takeException(), isNull);
      },
      skip: !CloudLearningCatalog.enabled,
    );
  }

  Future<void> settleResume(WidgetTester tester) async {
    for (var i = 0; i < 70; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 20));
      if (i > 8 && !tester.binding.hasScheduledFrame) {
        // Allow actual mock HTTP decoding to settle before the assertion.
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (!tester.binding.hasScheduledFrame) break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 4));
  }

  for (final state in ['retired', 'changed', 'pending', 'score-denied',
      'malformed-draft', 'changed-before-open', 'revoked-before-open', 'valid']) {
    testWidgets('current grammar checkpoint gate: $state', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('current-checkpoint-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      resumeSource = true;
      sourceChanged = state == 'changed';
      sourcePending = state == 'pending';
      assessmentAvailable = state != 'score-denied';
      addTearDown(() {
        resumeSource = sourceChanged = sourcePending = false;
        assessmentAvailable = true;
        CloudLearningCatalog.instance.clearCache();
      });
      CloudLearningCatalog.instance.clearCache();
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setInt('roadmap.minutes', 10);
        await prefs.setStringList('roadmap.skills', ['grammar']);
      });
      final checkpointRepo = GrammarStudyCheckpointRepository();
      final checkpoint = GrammarStudyCheckpoint(
          lessonId: lessonId,
          subtopicId: state == 'retired' ? 'retired-section' : sectionId,
          title: 'Saved Nouns checkpoint');
      final snapshot = jsonEncode({
        checkpoint.subtopicId: {
          'content': jsonEncode([
            for (final q in questions())
              [q['id'], q['questionText'], q['options'], -1],
          ]),
          'position': 0,
          'read': true,
          'answers': {(state == 'malformed-draft' ? '00' : '0'): 1},
        },
      });
      await checkpointRepo.saveDraft(
          lessonId: lessonId, snapshot: snapshot, active: checkpoint);
      // Fill the old singleton cache; validation must use a fresh projection.
      await tester.runAsync(() => CloudLearningCatalog.instance.load('grammar'));
      Object? opened;
      final router = GoRouter(initialLocation: '/profile/roadmap', routes: [
        GoRoute(path: '/profile/roadmap', builder: (_, __) =>
            MaterialRoadmapScreen(repository: _TimeboxRepo(0))),
        GoRoute(path: '/grammar/lesson', builder: (_, state) {
          opened = state.extra;
          return const Scaffold(body: Text('Grammar route'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await settleResume(tester);
      final propose = find.text('Xem gợi ý hôm nay');
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await settleResume(tester);
      final resume = find.text('Dành 10 phút học tiếp');
      if (state == 'valid' || state == 'revoked-before-open' ||
          state == 'changed-before-open') {
        expect(resume, findsOneWidget);
        expect(find.textContaining('Current Nouns lesson · Current section'), findsOneWidget);
        if (state == 'revoked-before-open') assessmentAvailable = false;
        if (state == 'changed-before-open') sourceChanged = true;
        await tester.ensureVisible(resume);
        await tester.tap(resume);
        await settleResume(tester);
        if (state == 'valid') {
          final payload = Map<String, dynamic>.from(opened as Map);
          expect(payload.remove('launchLease'),
              isA<UserLease>().having((lease) => lease.isCurrent, 'current', isTrue));
          expect(payload, {'lessonId': lessonId,
            'resumeSubtopicId': sectionId, 'sessionMinutes': 10});
        } else {
          expect(opened, isNull);
          expect(find.text('Grammar route'), findsNothing);
        }
      } else {
        expect(resume, findsNothing);
        expect(opened, isNull);
        if (state == 'retired') {
          expect(find.text('Học trong 10 phút'), findsOneWidget);
        }
      }
      expect((await checkpointRepo.load())?.subtopicId, checkpoint.subtopicId);
      expect(await storage.run(() async => (await storage.open()).getString(
          GrammarStudyCheckpointRepository.draftKey(lessonId))), snapshot);
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }

}
