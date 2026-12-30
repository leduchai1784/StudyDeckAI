// Synthetic owner/source metadata fixtures; actual widget/route, not live QA.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_metadata_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';

import '../unit/grammar_nouns_path_service_test.dart' show sourceFixture;

class _Repository extends MaterialProgressRepository {
  _Repository() : super(loadIpa:false);
  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
      modules:[],dueCards:0,reviewedToday:0,completedDecks:0);
}

void main() {
  setUpAll(() async {
    final font = FontLoader('BeVietnamPro');
    for (final weight in ['Regular','Medium','SemiBold','Bold']) {
      font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('held-path-fixture-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final dark in [false,true]) {
      testWidgets('held Nouns viewport ${width.toInt()} dark=$dark, typed route, Back and unlock',
          (tester) async {
        tester.view.physicalSize = Size(width,844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final prefs = RoadmapPreferencesService();
        await prefs.save(goal:'Xây nền tảng',minutes:30,skills:{'grammar'});
        final key = (await prefs.load()).pathPreferenceKey();
        final source=sourceFixture();
        final model=GrammarLessonModel.fromJson(source);
        final scope=UserScope.instance;
        final storage=UserScopedStorage(scope:scope);
        var now=DateTime.utc(2026,12,30,1);
        final scores=GrammarScoreRepository(storage:storage);
        final metadata=<String,({String section,int score,DateTime time})>{};
        Future<void> record(int score,int id) async {
          final section=model.subtopics[2];
          final attempt='10000000-0000-4000-8000-${id.toString().padLeft(12,'0')}';
          metadata[attempt]=(section:section.id,score:score,time:now);
          await scores.record(GrammarPracticeScore.fromOutcome(
              attemptId:attempt,expectedTotal:45,receivedAt:now,
              lessonId:model.id,subtopicId:section.id,
              contentFingerprint:grammarSectionFingerprint(section),outcome:{
                'result_id':attempt,'score':score,'total_questions':45,
                'band_score':null,'score_origin':'server_exact_v1',
              }));
        }
        final path=GrammarNounsPathService(storage:storage,
            loadCatalog:() async=>[source],readModels:() async=>[model],
            checkSection:(_) async {},
            readMetadata:(section,id) async {
              final row=metadata[id];
              if (id!=null && (row==null || row.section!=section)) {
                throw StateError('Unknown fixture receipt');
              }
              return GrammarNounsPathMetadata.parse({
                'section_id':section,
                'release_sha':'a'*64,
                'question_count':GrammarNounsAssessmentService.sectionCounts[section],
                'checked_at':now.toIso8601String(),
                if(id!=null && row!=null) ...{
                  'attempt_id':id,'score':row.score,
                  'submitted_at':row.time.toIso8601String(),
                },
              },sectionId:section,expectedAttemptId:id);
            });
        await record(43,1);
        now=now.add(const Duration(minutes:1));
        await path.nominate(initialSectionId:model.subtopics[2].id,
            preferenceKey:key);
        final boundary=GlobalKey();
        final repo=_Repository();
        final router=GoRouter(routes:[
          GoRoute(path:'/',builder:(_,__)=>MaterialRoadmapScreen(
              agentFocused:true,repository:repo,nounsPathService:path)),
          userRoutes.whereType<GoRoute>().singleWhere((r)=>r.path=='/grammar/lesson'),
        ]);
        await tester.pumpWidget(MaterialApp.router(
            theme:dark?AppTheme.darkTheme:AppTheme.lightTheme,
            routerConfig:router,
            builder:(context,child)=>MediaQuery(
              data:MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
              child:RepaintBoundary(key:boundary,child:child!))));
        await tester.pumpAndSettle();
        expect(find.text('Danh từ tập hợp'),findsOneWidget);
        expect(find.text('43/45 câu đúng · 2 cần ôn'),findsOneWidget);
        expect(find.byKey(const ValueKey('agent-nouns-locked-3')),findsOneWidget);
        expect(find.byKey(const ValueKey('agent-nouns-locked-4')),findsOneWidget);
        expect(find.byKey(const ValueKey('agent-nouns-locked-5')),findsOneWidget);
        expect(find.text('Tự chọn học liệu'),findsNothing);
        expect(tester.takeException(),isNull);
        if (const bool.fromEnvironment('CAPTURE_HELD_NOUNS_PATH')) {
          final render=boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image=await render.toImage(pixelRatio:1);
            final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
            final folder=Directory('scratch/held-nouns-path')..createSync(recursive:true);
            await File('${folder.path}/${width.toInt()}-${dark?'dark':'light'}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.tap(f);
          await tester.pumpAndSettle();
        }
        await tap(find.byKey(const ValueKey('agent-nouns-locked-3')));
        expect(find.byType(MaterialRoadmapScreen),findsOneWidget);
        final start=find.byKey(const ValueKey('agent-held-nouns-start'));
        await tap(start);
        expect(find.byType(GrammarLessonDetailScreen),findsOneWidget);
        expect(find.textContaining('Mục 3/6'),findsOneWidget);
        // The held route must not label section 3 with the first lesson title.
        expect(find.descendant(of:find.byType(AppBar),
            matching:find.textContaining('Danh từ tập hợp')),findsOneWidget);
        expect(find.descendant(of:find.byType(AppBar),
            matching:find.text(model.titleVi)),findsNothing);
        expect(find.byKey(const ValueKey('grammar-theory-scroll-grm-nouns_sub_3')),
            findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Danh từ tập hợp'),findsOneWidget);
        expect((await path.resolve(preferenceKey:key)).currentIndex,2);
        await tap(find.text('Chỉnh kế hoạch'));
        await tap(find.widgetWithText(ChoiceChip,'15'));
        await tap(find.text('Lưu kế hoạch'));
        expect((await prefs.load()).minutes,15);
        expect((await path.resolve(preferenceKey:key)).currentIndex,2);
        expect(find.text('Danh từ tập hợp'),findsOneWidget);
        await tap(start);
        now=now.add(const Duration(minutes:1));
        // Fixture simulates acknowledged exact score from a newly completed
        // assessment; no live user progress is written.
        await record(45,2);
        router.pop();
        await tester.pumpAndSettle();
        expect((await path.resolve(preferenceKey:key)).currentIndex,3);
        expect(find.byKey(const ValueKey('agent-nouns-locked-3')),findsNothing);
        expect(find.text('Sở hữu cách'),findsOneWidget);
        await tap(start);
        expect(find.byType(GrammarLessonDetailScreen),findsOneWidget);
        expect(find.textContaining('Mục 4/6'),findsOneWidget);
        expect(find.descendant(of:find.byType(AppBar),
            matching:find.textContaining('Sở hữu cách')),findsOneWidget);
        expect(find.descendant(of:find.byType(AppBar),
            matching:find.text(model.titleVi)),findsNothing);
        router.pop();
        await tester.pumpAndSettle();
        await tap(find.text('Chỉnh kế hoạch'));
        await tap(find.widgetWithText(ChoiceChip,'Giao tiếp'));
        await tap(find.text('Lưu kế hoạch'));
        expect(await path.hasStoredPath(),isFalse);
        expect((await scores.readHistory()).length,2);
        expect(find.byKey(const ValueKey('agent-held-nouns-start')),findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        router.dispose();
        expect(tester.takeException(),isNull);
      });
    }
  }
}
