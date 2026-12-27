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
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  int reads = 0;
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

  Future<void> mountEntry(WidgetTester tester, double width, bool dark) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await waitFor(tester, find.text('Education essay'));
    await tester.pumpAndSettle();
  }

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
}
