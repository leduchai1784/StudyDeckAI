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
}
