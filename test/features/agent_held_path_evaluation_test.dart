// Controlled app integration evaluation. Synthetic authenticated fixture and
// metadata/score outcomes; real source identities, widgets and route.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_metadata_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';

import '../unit/grammar_nouns_path_service_test.dart' show sourceFixture;

const current = ValueKey('agent-held-nouns-start');
const future4 = ValueKey('agent-nouns-locked-3');

class _EvalRepository extends MaterialProgressRepository {
  _EvalRepository() : super(loadIpa:false);
  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
      modules:[MaterialModuleProgress(MaterialModule.grammar,[])],
      dueCards:0,reviewedToday:0,completedDecks:0);
}

class _Harness {
  _Harness() : source=sourceFixture() {
    model=GrammarLessonModel.fromJson(source);
    path=GrammarNounsPathService(storage:storage,
        loadCatalog:() async=>[source],readModels:() async=>[model],
        checkSection:(_) async {},
        readMetadata:(section,id) async {
          if (unavailable) throw StateError('Controlled metadata unavailable');
          final row=metadata[id];
          if (id!=null && (row==null || row.section!=section)) {
            throw StateError('Unknown fixture receipt');
          }
          return GrammarNounsPathMetadata.parse({
            'section_id':section,'release_sha':'a'*64,
            'question_count':GrammarNounsAssessmentService.sectionCounts[section],
            'checked_at':clock.toIso8601String(),
            if(id!=null && row!=null) ...{
              'attempt_id':id,'score':row.score,
              'submitted_at':row.time.toIso8601String(),
            },
          },sectionId:section,expectedAttemptId:id);
        });
  }
  final Map<String,dynamic> source;
  late final GrammarLessonModel model;
  final storage=UserScopedStorage();
  late final scores=GrammarScoreRepository(storage:storage);
  late final GrammarNounsPathService path;
  final prefs=RoadmapPreferencesService();
  final metadata=<String,({String section,int score,DateTime time})>{};
  var clock=DateTime.utc(2026,12,30,1);
  bool unavailable=false;
  late String key;
  late GoRouter router;
  int _attempt=0;

  Future<void> seed({int index=2,bool nominate=true,bool weak=true}) async {
    await prefs.save(goal:'Xây nền tảng',minutes:30,skills:{'grammar'});
    key=(await prefs.load()).pathPreferenceKey();
    if(weak) {
      await record(index,model.subtopics[index].questions.length-2);
      clock=clock.add(const Duration(minutes:1));
    }
    if(nominate) {
      await path.nominate(initialSectionId:model.subtopics[index].id,preferenceKey:key);
    }
  }

  Future<void> record(int index,int score,{DateTime? serverTime}) async {
    final section=model.subtopics[index];
    _attempt++;
    final id='10000000-0000-4000-8000-${_attempt.toString().padLeft(12,'0')}';
    metadata[id]=(section:section.id,score:score,time:serverTime??clock);
    await scores.record(GrammarPracticeScore.fromOutcome(
      attemptId:id,expectedTotal:section.questions.length,receivedAt:clock,
      lessonId:model.id,subtopicId:section.id,
      contentFingerprint:grammarSectionFingerprint(section),outcome:{
        'result_id':id,'score':score,'total_questions':section.questions.length,
        'band_score':null,'score_origin':'server_exact_v1',
      }));
  }

  Future<void> mount(WidgetTester t,{bool nominateCandidate=false}) async {
    GrammarLessonsRepository.instance.clearCache();
    GrammarLessonsRepository.fixtureLoaderForTesting=() async=>[source];
    router=GoRouter(routes:[
      GoRoute(path:'/',builder:(_,__)=>MaterialRoadmapScreen(
        agentFocused:true,repository:_EvalRepository(),nounsPathService:path,
        planGrammarLoader:() async=>[],
        grammarCheckpointLoader:() async=>nominateCandidate ?
            GrammarStudyCheckpoint(lessonId:model.id,
                subtopicId:model.subtopics[2].id,title:model.subtopics[2].title) : null,
      )),
      userRoutes.whereType<GoRoute>().singleWhere((r)=>r.path=='/grammar/lesson'),
    ]);
    t.view.physicalSize=const Size(390,844);
    t.view.devicePixelRatio=1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp.router(
        theme:AppTheme.lightTheme,routerConfig:router));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t,Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> openCurrent(WidgetTester t) async {
    await tap(t,find.byKey(current));
    expect(find.byType(GrammarLessonDetailScreen),findsOneWidget);
  }

  Future<void> back(WidgetTester t) async {
    router.pop();
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    expect(t.takeException(),isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    router.dispose();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('agent-evaluation-fixture-owner');
  });
  tearDown(() {
    GrammarLessonsRepository.fixtureLoaderForTesting=null;
    GrammarLessonsRepository.instance.clearCache();
    UserScope.instance.selectForTesting(null);
  });

  testWidgets('AG-01 exact eligible Nouns candidate nominates source path',
      (t) async {
    final h=_Harness();
    await h.seed(nominate:false,weak:false);
    await h.mount(t,nominateCandidate:true);
    await h.tap(t,find.text('Xem gợi ý hôm nay'));
    expect(await h.path.hasStoredPath(),isTrue);
    expect(find.text('Danh từ tập hợp'),findsOneWidget);
    expect(find.byKey(current),findsOneWidget);
    expect(find.byKey(future4),findsOneWidget);
    await h.close(t);
  });

  testWidgets('AG-02 prior exact 43/45 weak result displays only verified review',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);
    expect(find.text('43/45 câu đúng · 2 cần ôn'),findsOneWidget);
    expect(find.text('ÔN TẬP'),findsOneWidget);
    final p=await h.path.resolve(preferenceKey:h.key);
    expect(p.completed(0),isFalse);
    expect(p.completed(1),isFalse);
    await h.close(t);
  });

  testWidgets('AG-03 actual typed Grammar route then Back without submit holds',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);
    final before=await h.path.resolve(preferenceKey:h.key);
    await h.openCurrent(t);
    expect(find.textContaining('Mục 3/6'),findsOneWidget);
    expect(find.byKey(const ValueKey('grammar-theory-scroll-grm-nouns_sub_3')),findsOneWidget);
    await h.back(t);
    final after=await h.path.resolve(preferenceKey:h.key);
    expect(after.currentIndex,2);
    expect(after.nominatedAt,before.nominatedAt);
    expect((await h.scores.readHistory()).length,1);
    await h.close(t);
  });

  testWidgets('AG-04 newer weak exact completion keeps current review',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);await h.openCurrent(t);
    h.clock=h.clock.add(const Duration(minutes:1));
    await h.record(2,42);await h.back(t);
    expect(find.text('42/45 câu đúng · 3 cần ôn'),findsOneWidget);
    expect(find.byKey(future4),findsOneWidget);
    expect((await h.path.resolve(preferenceKey:h.key)).currentIndex,2);
    await h.close(t);
  });

  testWidgets('AG-05 new corrected exact completion unlocks one next section',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);await h.openCurrent(t);
    h.clock=h.clock.add(const Duration(minutes:1));
    await h.record(2,45);await h.back(t);
    expect(find.text('Sở hữu cách'),findsOneWidget);
    expect(find.byKey(future4),findsNothing);
    expect(find.byKey(const ValueKey('agent-nouns-locked-4')),findsOneWidget);
    final p=await h.path.resolve(preferenceKey:h.key);
    expect(p.currentIndex,3);
    expect(p.completed(2),isTrue);
    await h.close(t);
  });

  testWidgets('AG-06 old server replay with fresh local ack cannot unlock',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);await h.openCurrent(t);
    final old=h.clock.subtract(const Duration(days:1));
    h.clock=h.clock.add(const Duration(minutes:1));
    await h.record(2,45,serverTime:old);await h.back(t);
    expect((await h.path.resolve(preferenceKey:h.key)).currentIndex,2);
    expect(find.byKey(future4),findsOneWidget);
    await h.close(t);
  });

  testWidgets('AG-07 future Agent lock does not block independent Grammar',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);
    await h.tap(t,find.byKey(future4));
    expect(find.byType(MaterialRoadmapScreen),findsOneWidget);
    unawaited(h.router.push<void>('/grammar/lesson',extra:{
      'lessonId':h.model.id,'initialSubtopicIndex':3,
      'launchLease':UserScope.instance.capture(),
    }));
    await t.pumpAndSettle();
    expect(find.byType(GrammarLessonDetailScreen),findsOneWidget);
    expect(find.textContaining('Mục 4/6'),findsOneWidget);
    expect(find.byKey(const ValueKey('grammar-theory-scroll-grm-nouns_sub_4')),findsOneWidget);
    await h.back(t);
    expect((await h.path.resolve(preferenceKey:h.key)).currentIndex,2);
    await h.close(t);
  });

  testWidgets('AG-08 daily-time edit retains current anchor and receipt',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);
    final old=await h.path.resolve(preferenceKey:h.key);
    await h.tap(t,find.text('Chỉnh kế hoạch'));
    await h.tap(t,find.widgetWithText(ChoiceChip,'15'));
    await h.tap(t,find.text('Lưu kế hoạch'));
    expect((await h.prefs.load()).minutes,15);
    final p=await h.path.resolve(preferenceKey:h.key);
    expect(p.currentIndex,2);expect(p.nominatedAt,old.nominatedAt);
    expect((await h.scores.readHistory()).length,1);
    await h.close(t);
  });

  testWidgets('AG-09 explicit goal edit resets only cursor, keeps prior work',
      (t) async {
    final h=_Harness();await h.seed();await h.mount(t);
    await h.storage.run(() async=>(await h.storage.open())
        .setString('evaluation-draft','kept'));
    await h.tap(t,find.text('Chỉnh kế hoạch'));
    await h.tap(t,find.widgetWithText(ChoiceChip,'Giao tiếp'));
    await h.tap(t,find.text('Lưu kế hoạch'));
    expect(await h.path.hasStoredPath(),isFalse);
    expect((await h.scores.readHistory()).length,1);
    expect(await h.storage.run(() async=>(await h.storage.open())
        .getString('evaluation-draft')),'kept');
    await h.close(t);
  });

  testWidgets('AG-10 unavailable held metadata retries without rerank',
      (t) async {
    final h=_Harness();await h.seed();h.unavailable=true;await h.mount(t);
    expect(find.text('Chưa xác minh được lộ trình đang học.'),findsOneWidget);
    expect(find.byKey(current),findsNothing);
    expect(find.text('Xem gợi ý hôm nay'),findsNothing);
    expect(await h.path.hasStoredPath(),isTrue);
    h.unavailable=false;
    await h.tap(t,find.text('Thử lại'));
    expect(find.text('Danh từ tập hợp'),findsOneWidget);
    expect((await h.path.resolve(preferenceKey:h.key)).currentIndex,2);
    await h.close(t);
  });

  testWidgets('AG-11 no eligible source produces no invented path',
      (t) async {
    final h=_Harness();await h.seed(nominate:false,weak:false);await h.mount(t);
    await h.tap(t,find.text('Xem gợi ý hôm nay'));
    expect(find.byKey(current),findsNothing);
    expect(await h.path.hasStoredPath(),isFalse);
    expect(find.textContaining('Chưa có bài mới vừa thời lượng'),findsOneWidget);
    await h.close(t);
  });

  testWidgets('AG-12 final genuine completion exposes real endpoint',
      (t) async {
    final h=_Harness();await h.seed(index:5,weak:false);await h.mount(t);
    await h.openCurrent(t);
    h.clock=h.clock.add(const Duration(minutes:1));
    await h.record(5,100);await h.back(t);
    expect(find.text('Đã đến cuối lộ trình'),findsOneWidget);
    expect(find.byKey(current),findsNothing);
    expect((await h.path.resolve(preferenceKey:h.key)).finished,isTrue);
    await h.tap(t,find.text('Xem gợi ý tiếp theo'));
    expect(await h.path.hasStoredPath(),isFalse);
    expect((await h.scores.readHistory()).length,1);
    await h.close(t);
  });
}
