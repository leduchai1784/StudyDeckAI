// Exact synthetic Supabase source/RPC fixture; no network or real grading.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'catalog_fixture.dart';

void main() {
  const lessonId = GrammarNounsAssessmentService.lessonId;
  const sectionId = 'grm-nouns_sub_5';
  var revoked = false;
  var drift = false;
  var moved = false;
  var denyDestination = false;
  var changeOwner = false;
  var checks = 0;
  var writes = 0;
  Map<String, dynamic> section(String id, int count) => {
    'id': id,
    'title': 'Section $id',
    'review_status': 'pending',
    'theoryContent': ['Exact theory fixture $id'],
    'questions': [
      for (var i = 0; i < count; i++)
        {
          'id': '$id-q$i',
          'questionText': drift && id == sectionId && i == 0
              ? 'Changed source' : 'Fixture prompt $i',
          'options': ['Option one', 'Option two'],
        },
    ],
  };
  Map<String, dynamic> lesson() {
    final sections = [
      for (final e in GrammarNounsAssessmentService.sectionCounts.entries)
        section(e.key, e.value),
    ];
    if (moved) sections.insert(0, sections.removeLast());
    return {
      'id': lessonId,
      'title': 'Current Nouns fixture',
      'titleVi': 'Ngữ pháp danh từ',
      'titleEn': 'Nouns',
      'category': 'reference',
      'review_status': 'pending',
      'durationMinutes': 120,
      'subtopics': sections,
    };
  }

  useCatalogFixture(grammarLessons: [lesson()], assessmentRpc: (request) {
    final path = request.url.path;
    if (path.contains('/rpc/begin_grammar') ||
        path.contains('/rpc/submit_grammar')) {
      writes++;
      return [];
    }
    if (path.endsWith('/rpc/get_grammar_nouns_section')) {
      checks++;
      if (changeOwner && checks == 2) {
        UserScope.instance.selectForTesting('new-review-owner');
      }
      final params = jsonDecode(request.body) as Map;
      final selected = params['p_section'] as String;
      return revoked || (denyDestination && checks >= 3)
          ? []
          : section(selected, GrammarNounsAssessmentService.sectionCounts[selected]!);
    }
    if (!path.endsWith('/rpc/get_catalog_lessons')) return null;
    final params = jsonDecode(request.body) as Map;
    if (params['p_course_id'] != 'grammar') return null;
    return [
      {
        'id': 'grammar-0',
        'course_id': 'grammar',
        'title': 'Current Nouns fixture',
        'order_index': 0,
        'content': jsonEncode({
          'format': 'studydeck.catalog.lesson.v1',
          'kind': 'grammar_lesson',
          'external_id': lessonId,
          'payload': lesson(),
        }),
      },
    ];
  });

  GrammarPracticeScore receipt(int id, DateTime time, int correct) {
    final model = GrammarLessonModel.fromJson(lesson());
    final target = model.subtopics.singleWhere((s) => s.id == sectionId);
    final attempt = '00000000-0000-4000-8000-${id.toString().padLeft(12, '0')}';
    return GrammarPracticeScore.fromOutcome(
      attemptId: attempt,
      expectedTotal: target.questions.length,
      receivedAt: time,
      lessonId: lessonId,
      subtopicId: sectionId,
      contentFingerprint: grammarSectionFingerprint(target),
      outcome: {
        'result_id': attempt,
        'score': correct,
        'total_questions': target.questions.length,
        'band_score': null,
        'score_origin': 'server_exact_v1',
      },
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 70; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 20));
      if (i > 8 && !tester.binding.hasScheduledFrame) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (!tester.binding.hasScheduledFrame) break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 4));
  }

  for (final width in [320.0, 390.0]) {
    for (final mode in [
      'valid', 'clean', 'revoked', 'drift', 'moved', 'destination-denied',
      'late-owner',
    ]) {
      testWidgets('Agent exact Grammar retained score $mode at $width',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('original-review-owner');
        revoked = drift = moved = denyDestination = changeOwner = false;
        checks = writes = 0;
        GrammarLessonsRepository.instance.clearCache();
        addTearDown(() {
          UserScope.instance.selectForTesting(null);
          GrammarLessonsRepository.instance.clearCache();
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
        final store = GrammarScoreRepository();
        final weak = receipt(1,
            DateTime.now().toUtc().subtract(const Duration(minutes: 2)), 40);
        await store.record(weak);
        final ledger = StudyTimeLedger();
        await ledger.add({
          ledger.currentDateKey: 28 * Duration.millisecondsPerMinute,
        });
        await tester.runAsync(
            () => GrammarLessonsRepository.instance.getAllLessons());
        final actual = userRoutes.whereType<GoRoute>()
            .singleWhere((r) => r.path == '/grammar/lesson');
        final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
          GoRoute(
            path: '/ai/tools/agent',
            builder: (_, __) => MaterialRoadmapScreen(
              agentFocused: true,
              repository: MaterialProgressRepository(loadIpa: false),
            ),
          ),
          actual,
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await settle(tester);
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await settle(tester);
        }

        await tap(find.text('Xem gợi ý hôm nay'));
        final tile = find.byKey(const ValueKey('agent-exact-grammar-review'));
        expect(tile, findsOneWidget);
        expect(find.text('Dành 2 phút ôn Ngữ pháp'), findsOneWidget);
        expect(find.textContaining('40/43 câu'), findsOneWidget);
        expect(find.text('Gợi ý theo quy tắc, tự cập nhật sau khi học; chưa lưu thành lịch.'),
            findsNothing);
        expect(find.text('Gợi ý hôm nay'), findsOneWidget);
        expect(find.text('Học ngay'), findsOneWidget);
        expect(checks, 1);
        expect(writes, 0);
        expect((await store.readHistory()).single.toJson(), weak.toJson());

        if (mode == 'clean') {
          await store.record(receipt(2, DateTime.now().toUtc(), 43));
        }
        revoked = mode == 'revoked';
        drift = mode == 'drift';
        moved = mode == 'moved';
        denyDestination = mode == 'destination-denied';
        changeOwner = mode == 'late-owner';
        await tap(tile);
        final correctSection = find.byKey(
            const ValueKey('grammar-theory-scroll-$sectionId'));
        if (mode == 'valid') {
          expect(router.state.uri.path, '/grammar/lesson');
          expect(find.byType(GrammarLessonDetailScreen), findsOneWidget);
          expect(correctSection, findsOneWidget);
          expect(find.byKey(const ValueKey('grammar-theory-scroll-grm-nouns_sub_1')),
              findsNothing);
          expect(checks, greaterThanOrEqualTo(3));
          // Represent a later actual server-confirmed result through the
          // same local receipt contract. The Agent rereads it on Back.
          await store.record(receipt(2, DateTime.now().toUtc(), 43));
          router.pop();
          await settle(tester);
          expect(router.state.uri.path, '/ai/tools/agent');
          expect(tile, findsNothing);
          expect((await store.readHistory()).length, 2);
        } else if (mode == 'destination-denied') {
          expect(router.state.uri.path, '/grammar/lesson');
          expect(correctSection, findsNothing);
          expect(find.text('Thử lại'), findsOneWidget);
        } else {
          expect(router.state.uri.path, '/ai/tools/agent');
          expect(correctSection, findsNothing);
          expect(find.byType(GrammarLessonDetailScreen), findsNothing);
          expect(tile, findsNothing);
        }
        expect(writes, 0);
        if (mode != 'late-owner') {
          expect((await ledger.today()).milliseconds,
              28 * Duration.millisecondsPerMinute);
          expect((await store.readHistory()).last.toJson(), weak.toJson());
        } else {
          expect(await GrammarScoreRepository().readHistory(), isEmpty);
        }
        expect(tester.takeException(), isNull);
      }, skip: !CloudLearningCatalog.enabled);
    }
  }
}
