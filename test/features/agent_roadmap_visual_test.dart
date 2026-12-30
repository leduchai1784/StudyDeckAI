// Actual Flutter route/widget captures with controlled source and owner fixtures.
// Neither production learner data nor a provider is used.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'catalog_fixture.dart';

Map<String, dynamic> _wordForms() {
  final catalog = jsonDecode(File('assets/data/grammar_lessons.json').readAsStringSync());
  Map<String, dynamic>? find(Object? value) {
    if (value is Map<String, dynamic>) {
      final title = value['title'];
      if (title is String && value['subtopics'] is List &&
          (title.toLowerCase().contains('word forms') ||
           title.toLowerCase().contains('dạng thức từ'))) {
        return value;
      }
      for (final child in value.values) {
        final found = find(child);
        if (found != null) return found;
      }
    } else if (value is List) {
      for (final child in value) {
        final found = find(child);
        if (found != null) return found;
      }
    }
    return null;
  }
  final row = find(catalog)!;
  // Preserve real source identity/text, omit all answer keys.
  for (final section in row['subtopics'] as List) {
    section['questions'] = [
      for (final question in section['questions'] as List)
        {'id': question['id'], 'questionText': question['questionText'],
         'options': question['options']},
    ];
  }
  return row;
}

class _Repo extends MaterialProgressRepository {
  _Repo() : super(loadIpa: false);
  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
    modules: [MaterialModuleProgress(MaterialModule.grammar, [])],
    dueCards: 0, reviewedToday: 0, completedDecks: 0);
  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
  final wordForms = _wordForms();
  useCatalogFixture(grammarLessons: [wordForms]);
  const baseline = bool.fromEnvironment('BASELINE_AGENT_LAYOUT');
  const capture = bool.fromEnvironment('CAPTURE_AGENT_LAYOUT');
  setUpAll(() async {
    final font = FontLoader('BeVietnamPro');
    for (final weight in ['Regular','Medium','SemiBold','Bold']) {
      font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final empty in [false, true]) {
        testWidgets('Agent visual route width=$width dark=$dark empty=$empty',
          (tester) async {
            tester.view.physicalSize = Size(width, 844);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            SharedPreferences.setMockInitialValues({});
            UserScope.instance.selectForTesting('roadmap-visual-fixture');
            addTearDown(() => UserScope.instance.selectForTesting(null));
            CloudLearningCatalog.instance.clearCache();
            // The real catalog loader uses asynchronous I/O; initialize its
            // public projection outside the fake test clock, as timebox tests do.
            final rows=await tester.runAsync(() => CloudLearningCatalog.instance.load('grammar'));
            expect(rows?.single['id'],wordForms['id']);
            await RoadmapPreferencesService().save(
              goal:'Xây nền tảng', minutes:30, skills:{'grammar'});
            final ledger=StudyTimeLedger();
            await ledger.add({
              ledger.currentDateKey: 28 * Duration.millisecondsPerMinute,
            });
            final boundary=GlobalKey();
            final router=GoRouter(initialLocation:'/ai/tools/agent', routes:[
              GoRoute(path:'/ai/tools/agent', builder:(_,__) =>
                MaterialRoadmapScreen(agentFocused:true, repository:_Repo(),
                  grammarCheckpointLoader:() async=>null,
                  planGrammarLoader:empty ? () async=>[] : null)),
            ]);
            addTearDown(router.dispose);
            await tester.pumpWidget(MaterialApp.router(
              theme:dark?AppTheme.darkTheme:AppTheme.lightTheme,
              routerConfig:router,
              builder:(context,child)=>RepaintBoundary(key:boundary,child:child!)));
            await tester.pumpAndSettle();
            final propose=find.text('Xem gợi ý hôm nay');
            await tester.ensureVisible(propose);
            await tester.tap(propose);
            await tester.pumpAndSettle();
            if (empty) {
              expect(find.text('Học trong 2 phút'), findsNothing);
              expect(find.text('Học ngay'), findsNothing);
            } else {
              expect(find.text('Học trong 2 phút'), findsOneWidget,
                reason: 'Rendered fixture labels: ${tester.widgetList<Text>(find.byType(Text)).map((widget)=>widget.data ?? widget.textSpan?.toPlainText()).toList()}');
              expect(find.textContaining(wordForms['title'] as String), findsOneWidget);
              if (!baseline) expect(find.text('Học ngay'), findsOneWidget);
            }
            if (!baseline) {
              expect(find.text('Thời gian hôm nay'), findsOneWidget);
              expect(find.text('28/30 phút'), findsOneWidget);
              expect(find.text('Gợi ý hôm nay'), findsOneWidget);
              expect(find.text('Tự chọn học liệu'), findsNothing);
              expect(find.text('Gợi ý theo quy tắc, tự cập nhật sau khi học; chưa lưu thành lịch.'), findsNothing);
              expect(find.byIcon(Icons.lock_outline), findsNothing);
            }
            expect(tester.takeException(),isNull);
            if (capture) {
              final title=find.text(baseline ? 'Thời gian học hôm nay' : 'Thời gian hôm nay');
              await tester.ensureVisible(title);
              await tester.pumpAndSettle();
              final render=boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
              await tester.runAsync(() async {
                final image=await render.toImage(pixelRatio:1);
                final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
                final folder=Directory('scratch/agent-roadmap-visuals')..createSync(recursive:true);
                await File('${folder.path}/${empty?'empty':'word-forms'}-${width.toInt()}-${dark?'dark':'light'}.png')
                  .writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
          });
      }
    }
  }
}
