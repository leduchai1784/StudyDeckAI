import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_completion.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  int reads = 0;
  bool failCatalog = false;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    const prompts = [
      WritingPrompt(
        id: 'map-fixture',
        taskType: WritingTaskType.task1,
        category: WritingCategory.map,
        categoryLabel: 'Map',
        title: 'Campus map',
        promptText: 'Describe the changes to the campus.',
        sampleEssayBand8: 'Study reference',
      ),
      WritingPrompt(
        id: 'essay-fixture',
        taskType: WritingTaskType.task2,
        category: WritingCategory.opinion,
        categoryLabel: 'Opinion',
        title: 'Education essay',
        promptText: 'Discuss the impact of educational technology.',
        sampleEssayBand8: 'Study reference',
      ),
    ];
    await Supabase.initialize(
      url: 'https://writing-catalog-fixture.invalid',
      publishableKey: 'fixture-public-key',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        reads++;
        if (failCatalog) {
          return http.Response(jsonEncode({'message': 'Unavailable'}), 400,
              request: request,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }
        final List<Map<String, dynamic>> rows;
        if (request.url.pathSegments.last == 'courses') {
          expect(request.url.queryParameters['topic'],
              'eq.studydeck.catalog.v1.writing_prompts');
          rows = [
            {
              'id': 'fixture-course',
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': 'ready',
                'usage': 'reference_study',
                'lesson_count': prompts.length,
              }),
            }
          ];
        } else {
          expect(request.url.pathSegments.last, 'lessons');
          expect(request.url.queryParameters['course_id'], 'eq.fixture-course');
          rows = [
            for (var i = 0; i < prompts.length; i++)
              {
                'id': 'fixture-row-$i',
                'order_index': i,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': 'writing_prompts',
                  'external_id': prompts[i].id,
                  'payload': prompts[i].toJson(),
                }),
              }
          ];
        }
        return http.Response(jsonEncode(rows), 200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    reads = 0;
    failCatalog = false;
    WritingCatalogRepository.instance.clearCache();
    UserScope.instance.selectForTesting('writing-catalog-search-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> waitFor(WidgetTester tester, Finder target) async {
    final elapsed = Stopwatch()..start();
    while (target.evaluate().isEmpty &&
        elapsed.elapsed < const Duration(seconds: 6)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    expect(target, findsOneWidget);
  }

  for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.5)]) {
    testWidgets('Actual Writing catalogue clear and reset $width x $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final shot = GlobalKey();
      // Keep fonts identical in the full CI and visual fixture.
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle
              .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      });
      final router = GoRouter(
        initialLocation: '/writing/tests',
        routes: [
          userRoutes.whereType<GoRoute>().singleWhere(
                (route) => route.path == '/writing/tests',
              ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: shot, child: child),
        ),
      ));
      expect(find.byType(WritingTestsListScreen), findsOneWidget);
      final first = find.text('Campus map');
      final second = find.text('Education essay');
      final search = find.byType(TextField);
      await waitFor(tester, first);
      await tester.pumpAndSettle();
      expect(second, findsOneWidget);
      expect(reads, 2);

      Future<void> frame(String name) async {
        final capture = Platform.environment['WRITING_CATALOG_CAPTURE_DIR'];
        if (capture == null || scale != 1) return;
        final layer =
            shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-writing-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      await frame('catalogue');
      await tester.enterText(search, 'Education');
      await tester.pumpAndSettle();
      expect(first, findsNothing);
      expect(second, findsOneWidget);
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);

      await tester.ensureVisible(find.text('Task 1'));
      await tester.tap(find.text('Task 1'));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(second, findsNothing);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'Education');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy đề thi phù hợp'), findsOneWidget);
      expect(find.text('Chưa có đề Writing'), findsNothing);
      final reset = find.text('Xóa bộ lọc');
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await frame('filtered-empty');
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(reads, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  Future<void> mountEntry(WidgetTester tester, double width, bool dark,
      {GlobalKey? shot, double scale = 1.5, bool expectRemote = true, bool archivedFixture = false}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/writing/tests',
      routes: [
        if (archivedFixture)
          GoRoute(path: '/writing/tests', builder: (_, __) => const WritingTestsListScreen(archivedFixturePrompts: originalWritingTask1Prompts))
        else userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/writing/tests',
            ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: shot == null ? child! : RepaintBoundary(key: shot, child: child),
      ),
    ));
    await waitFor(tester, find.text(
        expectRemote ? 'Education essay' : (archivedFixture ? 'Community Centre Visits' : 'Chưa tải được đề Writing.')));
    await tester.pumpAndSettle();
  }


  testWidgets('Actual Writing route does not serve local charts during Cloud outage or retry', (tester) async {
    failCatalog = true;
    await mountEntry(tester, 390, false, expectRemote: false);
    expect(find.text('Community Centre Visits'), findsNothing);
    expect(find.text('Luyện Task 1'), findsNothing);
    expect(find.text('Chưa tải được đề Writing.'), findsOneWidget);
    failCatalog = false;
    await tester.tap(find.text('Thử lại'));
    await waitFor(tester, find.text('Education essay'));
    expect(find.text('Campus map'), findsOneWidget);
    expect(find.text('Community Centre Visits'), findsNothing);
    expect(find.text('Luyện Task 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  Finder action(String label) =>
      find.widgetWithText(ElevatedButton, label);

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Writing entry ignores competing queued actions and preserves draft $width dark=$dark',
          (tester) async {
        await mountEntry(tester, width, dark);
        final preview = action('Xem trước');
        final editor = action('Vào viết bài');
        // Capture callbacks from one rendered frame: a second already-queued
        // action must not push another route while the first is transitioning.
        final queuedPreview = tester.widget<ElevatedButton>(preview).onPressed!;
        final queuedEditor = tester.widget<ElevatedButton>(editor).onPressed!;
        await tester.ensureVisible(editor);
        await tester.pumpAndSettle();
        final point = tester.getCenter(editor);
        await tester.tapAt(point);
        queuedEditor();
        queuedPreview();
        await tester.pumpAndSettle();
        final practice = find.byType(WritingPracticeScreen);
        expect(practice, findsOneWidget);
        expect(tester.widget<WritingPracticeScreen>(practice).prompt.id,
            'essay-fixture');
        final text = find.byType(TextField);
        expect(text, findsOneWidget);
        await tester.enterText(text, 'My retained writing draft.');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Rời bài'), findsOneWidget);
        await tester.tap(find.text('Rời bài'));
        await tester.pumpAndSettle();
        expect(find.byType(WritingTestsListScreen), findsOneWidget);
        expect(practice, findsNothing, reason: 'one Back returns to list');
        expect(find.text('Có bản nháp trong phiên'), findsOneWidget);

        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        await tester.tap(preview);
        await tester.pumpAndSettle();
        expect(tester.widget<WritingPracticeScreen>(practice).prompt.id,
            'map-fixture');
        expect(find.byType(TextField), findsNothing,
            reason: 'missing-chart Task 1 remains read-only');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(WritingTestsListScreen), findsOneWidget);
        await tester.ensureVisible(editor);
        await tester.pumpAndSettle();
        await tester.tap(editor);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(text).controller!.text,
            'My retained writing draft.');
        expect(reads, 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets(
          'Writing entry is bound to original account before mount $width dark=$dark',
          (tester) async {
        await mountEntry(tester, width, dark);
        final editor = action('Vào viết bài');
        await tester.ensureVisible(editor);
        await tester.pumpAndSettle();
        // Actual button tap schedules the route; the account changes before
        // the editor's first frame. No fresh editor may adopt the new owner.
        await tester.tap(editor);
        UserScope.instance.selectForTesting('other-writing-entry-fixture');
        await tester.pumpAndSettle();
        expect(find.text('Phiên viết đã kết thúc vì tài khoản thay đổi.'),
            findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.byKey(const ValueKey('writing-elapsed-time')), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(WritingTestsListScreen), findsOneWidget);
        expect(find.text('Có bản nháp trong phiên'), findsNothing);
        await tester.ensureVisible(editor);
        await tester.pumpAndSettle();
        await tester.tap(editor);
        await tester.pumpAndSettle();
        expect(find.byType(WritingPracticeScreen), findsOneWidget);
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
            isEmpty);
        expect(reads, 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  Future<void> originalFrame(WidgetTester tester, GlobalKey shot,
      String name) async {
    final capture = Platform.environment['WRITING_CATALOG_CAPTURE_DIR'];
    if (capture == null) return;
    final layer = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await layer.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$capture/$name.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
            'Original Task 1 real entry, chart and draft $width dark=$dark x $scale',
            (tester) async {
          final shot = GlobalKey();
          await mountEntry(tester, width, dark, shot: shot, scale: scale, archivedFixture: true);
          final suffix = '${width.toInt()}-${dark ? 'dark' : 'light'}';
          final search = find.byType(TextField);
          await tester.enterText(search, 'Community Centre');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(find.text('Community Centre Visits'), findsOneWidget);
          expect(find.textContaining('StudyDeck biên soạn'), findsOneWidget);
          expect(find.text('Education essay'), findsNothing);
          final start = action('Luyện Task 1');
          await tester.ensureVisible(start);
          await tester.pumpAndSettle();
          if (scale == 1) {
            await originalFrame(tester, shot, 'original-task1-list-$suffix');
          }
          await tester.tap(start);
          await tester.pumpAndSettle();
          final practice = find.byType(WritingPracticeScreen);
          expect(practice, findsOneWidget);
          final prompt = tester.widget<WritingPracticeScreen>(practice).prompt;
          expect(prompt.minWords, 150);
          expect(prompt.timeMinutes, 20);
          expect(prompt.targetBand, isEmpty);
          expect(prompt.sampleEssayBand8, isEmpty);
          expect(find.text('Scale: 0–500 visits'), findsOneWidget);
          expect(find.textContaining('StudyDeck biên soạn'), findsOneWidget);
          expect(find.text('Chấm bài bằng AI'), findsNothing);
          final jan = find.byKey(const ValueKey('writing-chart-bar-Jan'));
          final may = find.byKey(const ValueKey('writing-chart-bar-May'));
          expect(tester.getSize(may).width / tester.getSize(jan).width,
              closeTo(390 / 240, 0.001));
          final mayPoint =
              find.byKey(const ValueKey('writing-chart-point-May'));
          expect(tester.widget<Semantics>(mayPoint).properties.label,
              'May: 390 visits');
          if (scale == 1) {
            await originalFrame(tester, shot, 'original-task1-prompt-$suffix');
            await tester.ensureVisible(
                find.byKey(const ValueKey('writing-original-visual')));
            await tester.pumpAndSettle();
            await originalFrame(tester, shot, 'original-task1-chart-$suffix');
          }
          final text = find.byType(TextField);
          const essay = 'Visits rose from 240 in Jan overall.';
          final submit = find.byKey(const ValueKey('writing-submit-essay'));
          expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
          await tester.ensureVisible(text);
          await tester.enterText(text, essay);
          tester.view.viewInsets = const FakeViewPadding(bottom: 200);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          expect(tester.getBottomLeft(submit).dy,
              lessThanOrEqualTo(644));
          tester.view.resetViewInsets();
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.text('Xem lại bài viết'), findsOneWidget);
          expect(find.text('7 từ · Mục tiêu 150 từ'), findsOneWidget);
          expect(find.text('Chưa có chấm điểm hay nhận xét AI.'),
              findsOneWidget);
          expect(find.textContaining('Tự kiểm tra:'), findsOneWidget);
          expect(find.textContaining('Đối chiếu dữ liệu gốc:'), findsOneWidget);
          expect(find.text('Đối chiếu từ khóa trong bài'), findsOneWidget);
          expect(find.text('Số liệu: 240'), findsOneWidget);
          expect(find.text('Đơn vị: visits'), findsOneWidget);
          expect(find.text('Nhãn / đối tượng: Jan'), findsOneWidget);
          expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
              essay);
          if (scale == 1) {
            await tester.ensureVisible(find.text('Đối chiếu từ khóa trong bài'));
            await tester.pumpAndSettle();
            await originalFrame(tester, shot, 'original-task1-review-$suffix');
          }
          final check =
              find.byKey(const ValueKey('writing-original-checklist-0'));
          await tester.ensureVisible(check);
          await tester.pumpAndSettle();
          expect(tester.widget<CheckboxListTile>(check).value, isFalse);
          await tester.tap(check);
          await tester.pumpAndSettle();
          expect(tester.widget<CheckboxListTile>(check).value, isTrue);
          if (scale == 1) {
            await originalFrame(tester, shot,
                'original-task1-checklist-$suffix');
          }
          await tester.tap(find.text('Sửa bài'));
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(text).controller!.text, essay);
          await tester.enterText(text, 'An unrelated draft about cats.');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.text('Số liệu: 240'), findsNothing);
          expect(find.text('Chưa thấy từ khóa hoặc số liệu khớp trực tiếp.'),
              findsOneWidget);
          expect(tester.widget<CheckboxListTile>(check).value, isFalse);
          await tester.tap(find.text('Sửa bài'));
          await tester.pumpAndSettle();
          await tester.enterText(text, essay);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Rời bài'));
          await tester.pumpAndSettle();
          expect(find.text('Có bản nháp trong phiên'), findsOneWidget);
          await tester.ensureVisible(start);
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(text).controller!.text, essay);
          expect(reads, 2);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }

  testWidgets('Original Task 1 remains distinct on remote catalogue failure',
      (tester) async {
    failCatalog = true;
    await mountEntry(tester, 390, false, expectRemote: false, archivedFixture: true);
    expect(find.textContaining('Chưa tải được đề Writing trực tuyến'),
        findsOneWidget);
    expect(find.text('Campus map'), findsNothing);
    expect(find.text('Education essay'), findsNothing);
    expect(action('Luyện Task 1'), findsNWidgets(7));
    failCatalog = false;
    await tester.tap(find.text('Thử lại'));
    await waitFor(tester, find.text('Education essay'));
    expect(find.text('Community Centre Visits'), findsOneWidget);
    expect(find.text('Campus map'), findsOneWidget);
    expect(find.textContaining('Chưa tải được đề Writing trực tuyến'),
        findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Original Task 1 data is complete and cannot be granted by remote JSON',
      () {
    const prompts = originalWritingTask1Prompts;
    expect(prompts.map((prompt) => prompt.id).toSet().length, prompts.length);
    for (final prompt in prompts) {
      expect(prompt.isPreviewOnly, isFalse);
      expect(prompt.minWords, 150);
      expect(prompt.timeMinutes, 20);
      expect(prompt.targetBand, isEmpty);
      expect(prompt.sampleEssayBand8, isEmpty);
      expect(WritingPrompt.fromJson(prompt.toJson()).isPreviewOnly, isTrue);
    }
    final table = originalWritingTask1Table.originalChart! as WritingOriginalTable;
    expect(table.rows.every((row) => row.values.length == table.columns.length),
        isTrue);
    for (var i = 0; i < table.columns.length; i++) {
      expect(table.rows.fold<int>(0, (total, row) => total + row.values[i]),
          100);
    }
    final line = originalWritingTask1Line.originalChart! as WritingOriginalLineChart;
    expect(line.series.every((series) => series.values.length == line.labels.length),
        isTrue);
    expect(line.series.expand((series) => series.values).every(
        (value) => value >= 0 && value <= line.maximum), isTrue);
    final pie = originalWritingTask1Pie.originalChart! as WritingOriginalPieChart;
    expect(pie.rows.every((row) => row.values.length == pie.periods.length), isTrue);
    for (var i = 0; i < pie.periods.length; i++) {
      expect(pie.rows.fold<int>(0, (total, row) => total + row.values[i]), 100);
    }
    final map = originalWritingTask1Map.originalChart! as WritingOriginalMap;
    expect(map.layouts.length, 2);
    expect(map.layouts.every((layout) => layout.rows.length == 3 &&
        layout.rows.every((row) => row.length == 3)), isTrue);
    final process = originalWritingTask1Process.originalChart! as WritingOriginalProcess;
    expect(process.steps.length, 6);
    expect(process.steps.every((step) => step.label.isNotEmpty &&
        step.detail.isNotEmpty), isTrue);
    final mixed = originalWritingTask1Mixed.originalChart! as WritingOriginalMixedChart;
    expect(mixed.bar.points.map((point) => point.label),
        mixed.table.rows.map((row) => row.label));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        for (final (category, title, keyName, accessibleValue) in [
          (WritingCategory.table, 'Travel to Work',
              'writing-data-Car-2025', 'Car, 2025: 35 % of employees'),
          (WritingCategory.lineGraph, 'Printed and Digital Library Loans',
              'writing-data-2024-Digital', '2024, Digital: 48 thousand loans'),
          (WritingCategory.pieChart, 'Local Arts Festival Budget',
              'writing-data-Staff-2025', 'Staff, 2025: 35 % of total budget'),
          (WritingCategory.map, 'Community Garden Layout',
              'writing-map-2025-0-2', '2025, North-east: Café'),
          (WritingCategory.process, 'Recycled Paper Notebooks',
              'writing-process-step-3', 'Step 3: Pulping. The selected paper is mixed with water.'),
          (WritingCategory.mixedGraph, 'Museum Visits and Spending',
              'writing-data-2024-Average spend', '2024, Average spend: 11 £ per visitor'),
        ]) {
          testWidgets(
              'Original ${category.name} form, values and local review at $width dark=$dark x $scale',
              (tester) async {
            final shot = GlobalKey();
            await mountEntry(tester, width, dark, shot: shot, scale: scale, archivedFixture: true);
            final suffix = '${category.name}-${width.toInt()}-${dark ? 'dark' : 'light'}';
            await tester.ensureVisible(find.text('Task 1'));
            await tester.tap(find.text('Task 1'));
            await tester.pumpAndSettle();
            final filter =
                find.byKey(ValueKey('writing-category-${category.name}'));
            await tester.ensureVisible(filter);
            await tester.pumpAndSettle();
            await tester.tap(filter);
            await tester.pumpAndSettle();
            expect(find.text(title), findsOneWidget);
            final start = action('Luyện Task 1');
            expect(start, findsOneWidget);
            await tester.ensureVisible(start);
            await tester.pumpAndSettle();
            if (scale == 1) {
              await originalFrame(tester, shot, 'original-task1-list-$suffix');
            }
            await tester.tap(start);
            await tester.pumpAndSettle();
            final practice = find.byType(WritingPracticeScreen);
            final prompt = tester.widget<WritingPracticeScreen>(practice).prompt;
            expect(prompt.title, title);
            expect(prompt.category, category);
            expect(prompt.minWords, 150);
            expect(prompt.timeMinutes, 20);
            expect(find.textContaining('StudyDeck biên soạn'), findsOneWidget);
            final plot =
                find.byKey(const ValueKey('writing-original-line-plot'));
            expect(plot, category == WritingCategory.lineGraph
                ? findsOneWidget : findsNothing);
            final pie = find.byKey(const ValueKey('writing-pie-2022'));
            expect(pie, category == WritingCategory.pieChart
                ? findsOneWidget : findsNothing);
            final map = find.byKey(const ValueKey('writing-map-2005'));
            expect(map, category == WritingCategory.map
                ? findsOneWidget : findsNothing);
            expect(find.byKey(const ValueKey('writing-process-step-1')),
                category == WritingCategory.process ? findsOneWidget : findsNothing);
            expect(find.byKey(const ValueKey('writing-chart-bar-2024')),
                category == WritingCategory.mixedGraph ? findsOneWidget : findsNothing);
            final data = find.byKey(ValueKey(keyName));
            expect(tester.widget<Semantics>(data).properties.label,
                accessibleValue);
            final visual =
                find.byKey(const ValueKey('writing-original-visual'));
            await tester.ensureVisible(visual);
            await tester.pumpAndSettle();
            if (scale == 1) {
              await originalFrame(tester, shot, 'original-task1-visual-$suffix');
              await tester.ensureVisible(
                  switch (category) {
                    WritingCategory.map =>
                      find.byKey(const ValueKey('writing-map-2025')),
                    WritingCategory.process =>
                      find.byKey(const ValueKey('writing-process-step-6')),
                    _ => find.byKey(const ValueKey('writing-original-data-table')),
                  });
              await tester.pumpAndSettle();
              await originalFrame(tester, shot, 'original-task1-values-$suffix');
            }
            final field = find.byType(TextField);
            final essay = switch (category) {
              WritingCategory.table => 'Car was 50 percent in 2020 overall.',
              WritingCategory.lineGraph =>
                'Printed recorded 52 thousand loans in 2020.',
              WritingCategory.pieChart => 'Staff had 35 percent in 2025 overall.',
              WritingCategory.map => 'The Café replaced Lawn in 2025 overall.',
              WritingCategory.process =>
                'Collection precedes Sorting in the process diagram.',
              WritingCategory.mixedGraph =>
                'Museum average spend reached £11 in 2024.',
              _ => throw StateError('Unexpected original category'),
            };
            final expectedMatch = switch (category) {
              WritingCategory.table => 'Số liệu: 50',
              WritingCategory.lineGraph => 'Số liệu: 52',
              WritingCategory.pieChart => 'Số liệu: 35',
              WritingCategory.map => 'Nhãn / đối tượng: Lawn, Café',
              WritingCategory.process => 'Nhãn / đối tượng: Collection, Sorting',
              WritingCategory.mixedGraph => 'Số liệu: 11',
              _ => throw StateError('Unexpected original category'),
            };
            await tester.ensureVisible(field);
            await tester.enterText(field, essay);
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('writing-submit-essay')));
            await tester.pumpAndSettle();
            expect(find.text('Xem lại bài viết'), findsOneWidget);
            expect(find.text('7 từ · Mục tiêu 150 từ'), findsOneWidget);
            expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
            expect(find.textContaining('Tự kiểm tra:'), findsOneWidget);
            expect(find.textContaining('Đối chiếu dữ liệu gốc:'), findsOneWidget);
            expect(find.text('Đối chiếu từ khóa trong bài'), findsOneWidget);
            expect(find.text(expectedMatch), findsOneWidget);
            expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
                essay);
            if (scale == 1) {
              await tester.ensureVisible(find.text('Đối chiếu từ khóa trong bài'));
              await tester.pumpAndSettle();
              await originalFrame(tester, shot, 'original-task1-review-$suffix');
            }
            await tester.tap(find.text('Sửa bài'));
            await tester.pumpAndSettle();
            expect(tester.widget<TextField>(field).controller!.text, essay);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          });
        }
      }
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('Original Task 1 explicit completion only $width dark=$dark x $scale',
            (tester) async {
          UserScope.instance.selectForTesting(
              'writing-original-confirm-$width-$dark-$scale');
          final shot = GlobalKey();
          await mountEntry(tester, width, dark, shot: shot, scale: scale, archivedFixture: true);
          final repo = WritingOriginalCompletionRepository(
              lease: UserScope.instance.capture());
          Future<List<WritingOriginalCompletionReceipt>> receipts() async =>
              (await tester.runAsync(repo.read))!;
          await tester.enterText(find.byType(TextField), 'Community Centre');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          final start = action('Luyện Task 1');
          await tester.ensureVisible(start);
          await tester.tap(start);
          await tester.pumpAndSettle();
          final field = find.byType(TextField);
          final submit = find.byKey(const ValueKey('writing-submit-essay'));
          await tester.ensureVisible(field);
          await tester.enterText(field, List.filled(150, '...').join(' '));
          await tester.pumpAndSettle();
          expect(tester.widget<ElevatedButton>(submit).onPressed, isNull,
              reason: 'punctuation-only input cannot satisfy the word target');
          await tester.enterText(field, 'Short draft.');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.text('Đạt mục tiêu số từ để xác nhận hoàn thành.'),
              findsOneWidget);
          expect(find.text('Xác nhận hoàn thành'), findsNothing);
          expect(await receipts(), isEmpty);
          await tester.tap(find.text('Sửa bài'));
          await tester.pumpAndSettle();

          // Authored, ungraded fixture draft for readable visual evidence.
          const essay =
              'The bar chart presents the number of visits recorded at a fictional '
              'community centre during the first six months of the year. Overall, the '
              'number increased despite two noticeable declines, and May was the busiest '
              'month while March recorded the fewest visits. In January, the centre '
              'received 240 visits. This figure rose modestly to 270 in February before '
              'falling to 210 in March. The sharpest rise occurred between March and '
              'April, when visits increased by 110 to reach 320. The upward trend '
              'continued in May, with 390 visits, which was 150 higher than the January '
              'figure. Although the number declined to 360 in June, it remained above '
              'every month except May. Taken together, the figures show that the centre '
              'attracted considerably more visits in the final three months than in the '
              'first three months, with relatively small fluctuations between the fourth '
              'and sixth months after the substantial increase in April.';
          await tester.ensureVisible(field);
          await tester.enterText(field, essay);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.tap(submit);
          await tester.pumpAndSettle();
          final confirm = find.text('Xác nhận hoàn thành');
          expect(find.text('150 từ · Mục tiêu 150 từ'), findsOneWidget);
          expect(confirm, findsOneWidget);
          expect(await receipts(), isEmpty,
              reason: 'review and reaching target alone cannot save completion');
          await tester.tap(find.text('Sửa bài'));
          await tester.pumpAndSettle();
          expect(await receipts(), isEmpty);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          await tester.ensureVisible(confirm);
          if (scale == 1) {
            await originalFrame(tester, shot,
                'original-task1-confirm-${width.toInt()}-${dark ? 'dark' : 'light'}');
          }
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pumpAndSettle();
          final receipt = (await receipts()).single;
          expect(receipt.promptId, originalWritingTask1.id);
          expect(receipt.contentFingerprint,
              currentOriginalWritingPromptFingerprints[originalWritingTask1.id]);
          expect(tester.widget<TextField>(field).controller!.text, essay);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.textContaining('Đề này đã có xác nhận hoàn thành'), findsOneWidget);
          expect(confirm, findsNothing);
          expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
          if (scale == 1) {
            await originalFrame(tester, shot,
                'original-task1-confirmed-${width.toInt()}-${dark ? 'dark' : 'light'}');
          }
          await tester.tap(find.text('Sửa bài'));
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Rời bài'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(start);
          await tester.tap(start);
          await tester.pumpAndSettle();
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pumpAndSettle();
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.textContaining('Đề này đã có xác nhận hoàn thành'), findsOneWidget);
          expect(confirm, findsNothing);
          expect((await receipts()).single.confirmedAt, receipt.confirmedAt);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }

  testWidgets('Original Task 1 cannot confirm after account switches in review',
      (tester) async {
    UserScope.instance.selectForTesting('writing-original-stale-a');
    await mountEntry(tester, 390, false, archivedFixture: true);
    await tester.enterText(find.byType(TextField), 'Community Centre');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final start = action('Luyện Task 1');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, List.filled(150, 'word').join(' '));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('writing-submit-essay')));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Xác nhận hoàn thành');
    final queued = tester.widget<FilledButton>(button).onPressed!;
    UserScope.instance.selectForTesting('writing-original-stale-b');
    await tester.pumpAndSettle();
    expect(button, findsNothing);
    expect(find.text('Phiên viết đã kết thúc'), findsOneWidget);
    // A stale queued dialog-action callback cannot save under the new scope.
    queued();
    await tester.pumpAndSettle();
    final b = WritingOriginalCompletionRepository(lease: UserScope.instance.capture());
    expect(await tester.runAsync(b.read), isEmpty);
    UserScope.instance.selectForTesting('writing-original-stale-a');
    final a = WritingOriginalCompletionRepository(lease: UserScope.instance.capture());
    expect(await tester.runAsync(a.read), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Original catalogue exact progress after confirmation and owner switch $width dark=$dark',
        (tester) async {
      final owner = 'writing-progress-$width-$dark';
      UserScope.instance.selectForTesting(owner);
      final shot = GlobalKey();
      await mountEntry(tester, width, dark, shot: shot, scale: 1.5, archivedFixture: true);
      await tester.ensureVisible(find.text('Task 1'));
      await tester.tap(find.text('Task 1'));
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('writing-original-progress-panel'));
      final bar = find.byKey(const ValueKey('writing-original-progress-bar'));
      await waitFor(tester, find.text('0/7 đề đã xác nhận trên thiết bị'));
      expect(tester.widget<LinearProgressIndicator>(bar).value, 0);
      final originalHeight = tester.getSize(panel).height;
      await tester.enterText(find.byType(TextField), 'Community Centre');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final status = find.byKey(ValueKey(
          'writing-original-completion-${originalWritingTask1.id}'));
      expect(tester.widget<Text>(status).data, 'Chưa xác nhận');
      final start = action('Luyện Task 1');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      const essay =
            'The bar chart presents the number of visits recorded at a fictional '
            'community centre during the first six months of the year. Overall, the '
            'number increased despite two noticeable declines, and May was the busiest '
            'month while March recorded the fewest visits. In January, the centre '
            'received 240 visits. This figure rose modestly to 270 in February before '
            'falling to 210 in March. The sharpest rise occurred between March and '
            'April, when visits increased by 110 to reach 320. The upward trend '
            'continued in May, with 390 visits, which was 150 higher than the January '
            'figure. Although the number declined to 360 in June, it remained above '
            'every month except May. Taken together, the figures show that the centre '
            'attracted considerably more visits in the final three months than in the '
            'first three months, with relatively small fluctuations between the fourth '
            'and sixth months after the substantial increase in April.';
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.enterText(field, essay);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('writing-submit-essay')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận hoàn thành'));
      await tester.pumpAndSettle();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rời bài'));
      await tester.pumpAndSettle();
      await waitFor(tester, find.text('1/7 đề đã xác nhận trên thiết bị'));
      expect(tester.widget<LinearProgressIndicator>(bar).value, closeTo(1 / 7, 0.0001));
      expect(tester.widget<Text>(status).data, 'Đã xác nhận');
      expect(tester.getSize(panel).height, originalHeight);
      await tester.ensureVisible(panel);
      await tester.pumpAndSettle();
      await originalFrame(tester, shot,
          'original-task1-progress-${width.toInt()}-${dark ? 'dark' : 'light'}');

      UserScope.instance.selectForTesting('$owner-other');
      // UserScope invalidates the lease synchronously but intentionally queues
      // listener notification in a microtask. Flush that microtask and then
      // test the first rebuilt frame; do not wait for the receipt read.
      await tester.pump();
      await tester.pump();
      expect(find.text('1/7 đề đã xác nhận trên thiết bị'), findsNothing,
          reason: 'first rebuilt frame cannot display former owner count');
      expect(tester.widget<Text>(status).data, isNot('Đã xác nhận'));
      await waitFor(tester, find.text('0/7 đề đã xác nhận trên thiết bị'));
      expect(tester.widget<Text>(status).data, 'Chưa xác nhận');
      expect(tester.getSize(panel).height, originalHeight);
      UserScope.instance.selectForTesting(owner);
      await waitFor(tester, find.text('1/7 đề đã xác nhận trên thiết bị'));
      expect(tester.widget<Text>(status).data, 'Đã xác nhận');
      UserScope.instance.selectForTesting(null);
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập để lưu tiến độ.'), findsOneWidget);
      expect(bar, findsNothing, reason: 'guest has no measured completion');
      expect(tester.getSize(panel).height, originalHeight);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Original catalogue failed receipt read is unknown and retryable',
      (tester) async {
    UserScope.instance.selectForTesting('writing-progress-corrupt-fixture');
    final storage = UserScopedStorage(scope: UserScope.instance);
    Future<void> setRaw(String raw) async {
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setString('writing.original_completion.v1', raw);
      });
    }
    await tester.runAsync(() => setRaw('{invalid'));
    await mountEntry(tester, 390, false, archivedFixture: true);
    await tester.ensureVisible(find.text('Task 1'));
    await tester.tap(find.text('Task 1'));
    await tester.pumpAndSettle();
    final unknown = find.text('Chưa đọc được tiến độ · Chạm để thử lại.');
    await waitFor(tester, unknown);
    final bar = find.byKey(const ValueKey('writing-original-progress-bar'));
    expect(bar, findsNothing);
    expect(find.text('0/7 đề đã xác nhận trên thiết bị'), findsNothing);
    final status = find.byKey(ValueKey(
        'writing-original-completion-${originalWritingTask1.id}'));
    expect(tester.widget<Text>(status).data, 'Chưa rõ tiến độ');
    final panel = find.byKey(const ValueKey('writing-original-progress-panel'));
    final height = tester.getSize(panel).height;
    await tester.runAsync(() => setRaw('[]'));
    await tester.ensureVisible(unknown);
    await tester.tap(unknown);
    await waitFor(tester, find.text('0/7 đề đã xác nhận trên thiết bị'));
    expect(tester.widget<LinearProgressIndicator>(bar).value, 0);
    expect(tester.widget<Text>(status).data, 'Chưa xác nhận');
    expect(tester.getSize(panel).height, height);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('Task 2 cloud failure is not search-empty; retry and scope $width dark=$dark x $scale',
            (tester) async {
          final owner = 'writing-task2-unavailable-$width-$dark-$scale';
          UserScope.instance.selectForTesting(owner);
          failCatalog = true;
          final shot = GlobalKey();
          await mountEntry(tester, width, dark, shot: shot, scale: scale,
              expectRemote: false, archivedFixture: true);
          Future<void> tapVisible(Finder target) async {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }
          final suffix = '${width.toInt()}-${dark ? 'dark' : 'light'}';
          final search = find.byType(TextField);
          final unavailable = find.text('Chưa tải được đề Task 2');
          final noMatch = find.text('Không tìm thấy đề thi phù hợp');
          await tapVisible(find.text('Task 2'));
          expect(unavailable, findsOneWidget);
          expect(noMatch, findsNothing);
          expect(find.text('Danh sách đề Task 2'), findsOneWidget);
          expect(find.text('Danh sách đề (0)'), findsNothing);
          expect(find.text('Thử lại'), findsOneWidget);
          await tester.ensureVisible(search);
          await tester.enterText(search, 'Unmatched token');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(unavailable, findsOneWidget,
              reason: 'a search cannot conclude no results until cloud loads');
          expect(noMatch, findsNothing);
          expect(find.text('Xóa bộ lọc'), findsNothing);
          if (scale == 1) {
            await tester.ensureVisible(unavailable);
            await tester.pumpAndSettle();
            await originalFrame(tester, shot, 'task2-cloud-error-$suffix');
          }

          await tapVisible(find.text('Task 1'));
          await tapVisible(find.byTooltip('Xóa tìm kiếm'));
          expect(find.text('Community Centre Visits'), findsOneWidget);
          expect(action('Luyện Task 1'), findsNWidgets(7));
          expect(find.textContaining('Chưa tải được đề Writing trực tuyến'),
              findsOneWidget);
          expect(unavailable, findsNothing);

          await tapVisible(find.text('Task 2'));
          await tester.ensureVisible(search);
          await tester.enterText(search, 'Unmatched token');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(unavailable, findsOneWidget);
          failCatalog = false;
          await tapVisible(find.text('Thử lại'));
          await waitFor(tester, noMatch);
          await tester.pumpAndSettle();
          expect(unavailable, findsNothing);
          expect(find.text('Danh sách đề (0)'), findsOneWidget);
          expect(find.text('Xóa bộ lọc'), findsOneWidget);
          if (scale == 1) {
            await tester.ensureVisible(noMatch);
            await tester.pumpAndSettle();
            await originalFrame(tester, shot, 'task2-valid-search-empty-$suffix');
          }

          await tapVisible(find.byTooltip('Xóa tìm kiếm'));
          expect(find.text('Education essay'), findsOneWidget);
          expect(find.text('Community Centre Visits'), findsNothing);
          final editor = action('Vào viết bài');
          expect(editor, findsOneWidget);
          if (scale == 1) {
            await tester.ensureVisible(editor);
            await tester.pumpAndSettle();
            await originalFrame(tester, shot, 'task2-recovered-catalogue-$suffix');
          }
          await tapVisible(editor);
          final practice = find.byType(WritingPracticeScreen);
          expect(tester.widget<WritingPracticeScreen>(practice).prompt.taskType,
              WritingTaskType.task2);
          final field = find.byType(TextField);
          await tester.ensureVisible(field);
          await tester.enterText(field, 'My local Task 2 draft.');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tapVisible(find.byKey(const ValueKey('writing-submit-essay')));
          expect(find.text('Xem lại bài viết'), findsOneWidget);
          expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
          await tapVisible(find.text('Sửa bài'));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tapVisible(find.text('Rời bài'));
          expect(find.text('Có bản nháp trong phiên'), findsOneWidget);

          UserScope.instance.selectForTesting('$owner-other');
          // The scope notification is deferred; inspect the first rebuilt frame.
          await tester.pump();
          await tester.pump();
          expect(find.text('Có bản nháp trong phiên'), findsNothing);
          await tapVisible(editor);
          expect(tester.widget<TextField>(field).controller!.text, isEmpty);
          expect(find.text('Chưa tải được đề Task 2'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final staleConfirm in [false, true]) {
        testWidgets(
          'Original Task 1 review stays on editor after queued dialog action $width $dark confirm=$staleConfirm',
          (tester) async {
            UserScope.instance.selectForTesting(
              'writing-review-dialog-$width-$dark-$staleConfirm',
            );
            await mountEntry(tester, width, dark, scale: 1.5, archivedFixture: true);
            final repo = WritingOriginalCompletionRepository(
              lease: UserScope.instance.capture(),
            );
            await tester.enterText(find.byType(TextField), 'Community Centre');
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            final start = action('Luyện Task 1');
            await tester.ensureVisible(start);
            await tester.tap(start);
            await tester.pumpAndSettle();
            final field = find.byType(TextField);
            final essay = List.filled(150, 'word').join(' ');
            await tester.ensureVisible(field);
            await tester.enterText(field, essay);
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            final submit = find.byKey(const ValueKey('writing-submit-essay'));
            await tester.tap(submit);
            await tester.pumpAndSettle();
            expect(find.text('Xem lại bài viết'), findsOneWidget);
            final edit = tester
                .widget<TextButton>(find.widgetWithText(TextButton, 'Sửa bài'))
                .onPressed!;
            final stale = staleConfirm
                ? tester
                      .widget<FilledButton>(
                        find.widgetWithText(
                          FilledButton,
                          'Xác nhận hoàn thành',
                        ),
                      )
                      .onPressed!
                : edit;
            // Two already-queued actions from the same dialog paint: only first wins.
            edit();
            stale();
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(
              find.byType(WritingPracticeScreen),
              findsOneWidget,
              reason: 'Sửa bài must not pop the editor',
            );
            expect(find.text('Xem lại bài viết'), findsNothing);
            expect(tester.widget<TextField>(field).controller!.text, essay);
            expect(await tester.runAsync(repo.read), isEmpty);
            // A deliberate new review may still confirm once; no draft loss.
            await tester.tap(submit);
            await tester.pumpAndSettle();
            final confirm = find.text('Xác nhận hoàn thành');
            await tester.ensureVisible(confirm);
            await tester.tap(confirm);
            await tester.pumpAndSettle();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
            await tester.pumpAndSettle();
            expect(
              (await tester.runAsync(repo.read))!.single.promptId,
              originalWritingTask1.id,
            );
            expect(tester.widget<TextField>(field).controller!.text, essay);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }
  }
}
