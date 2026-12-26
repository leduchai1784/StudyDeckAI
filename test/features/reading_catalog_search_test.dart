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
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  bool empty = false;
  bool fullPage = false;
  int listReads = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://reading-catalog-fixture.invalid',
      publishableKey: 'fixture-public-key',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        // Only the production public list request is permitted by this fixture.
        expect(request.method, 'GET');
        expect(request.url.pathSegments.last, 'reading_tests');
        expect(request.url.queryParameters['category'],
            'eq.owner_reading_preview_v1');
        listReads++;
        final rows = empty
            ? <Object>[]
            : fullPage
                ? [
                    for (var i = 1; i <= 20; i++)
                      {
                        'id': 'fixture-page-$i',
                        'title': 'Fixture page $i',
                        'book_series': 15,
                        'test_number': i,
                        'total_questions': 40,
                      },
                  ]
                : [
                {
                  'id': 'fixture-reading-a',
                  'title': 'Fixture catalogue A',
                  'book_series': 15,
                  'test_number': 4,
                  'total_questions': 40,
                },
                {
                  'id': 'fixture-reading-b',
                  'title': 'Fixture catalogue B',
                  'book_series': 16,
                  'test_number': 1,
                  'total_questions': 40,
                },
              ];
        return http.Response(jsonEncode(rows), 200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    empty = false;
    fullPage = false;
    listReads = 0;
    UserScope.instance.selectForTesting('reading-catalog-search-fixture');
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

  Future<void> mount(WidgetTester tester, GlobalKey shot, double scale) async {
    final router = GoRouter(
      initialLocation: '/reading',
      routes: [
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/reading',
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
    expect(find.byType(CloudReadingScreen), findsOneWidget);
  }

  for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.5)]) {
    testWidgets('Real Reading catalogue route clears search at $width dp scale $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = Platform.environment['LEARNING_SEARCH_CAPTURE_DIR'];
      final shot = GlobalKey();
      if (capture != null && scale == 1) {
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
      }
      await mount(tester, shot, scale);
      final first = find.text('Cambridge IELTS 15');
      final second = find.text('Cambridge IELTS 16');
      await waitFor(tester, first);
      await tester.pumpAndSettle();
      expect(find.text('Đề thi Cambridge'),
          findsOneWidget);
      expect(find.textContaining('Chưa mở chấm bài'), findsNothing);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(listReads, 1);
      // ListView lazily mounts cards; large text can place the second below
      // the viewport. Verify it by scrolling, then return to the search.
      final catalogueScroll = find.byWidgetPredicate((widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down);
      expect(catalogueScroll, findsOneWidget);
      await tester.scrollUntilVisible(second, 150, scrollable: catalogueScroll);
      expect(second, findsOneWidget);
      await tester.scrollUntilVisible(find.byType(TextField), -150,
          scrollable: catalogueScroll);

      Future<void> frame(String name) async {
        if (capture == null || scale != 1) return;
        final layer =
            shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-reading-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'Cambridge 15');
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(second, findsNothing);
      await tester.enterText(search, 'not-in-fixture');
      await tester.pumpAndSettle();
      expect(find.text('Chưa có bài Reading phù hợp.'), findsOneWidget);
      expect(find.text('Chưa có đề Reading'), findsNothing);
      expect(tester.takeException(), isNull);
      await frame('empty-search');
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.byTooltip('Xóa tìm kiếm'), findsNothing);
      expect(first, findsOneWidget);
      expect(listReads, 1);
      expect(tester.takeException(), isNull);
      await frame('restored');
      await tester.scrollUntilVisible(second, 150, scrollable: catalogueScroll);
      expect(second, findsOneWidget);
      final controller = tester.widget<ListView>(find.byKey(
          const PageStorageKey('reading-cambridge-books'))).controller!;
      final offsetBeforeBook = controller.offset;
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(find.text('Test 1'), findsOneWidget);
      expect(find.text('Xem đề'), findsOneWidget);
      expect(find.text('Làm đề 40 câu'), findsNothing);
      await frame('book');
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(second, findsOneWidget);
      expect(controller.offset, closeTo(offsetBeforeBook, .5));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Actual empty catalogue has distinct reload state',
      (tester) async {
    empty = true;
    await mount(tester, GlobalKey(), 1);
    await waitFor(tester, find.text('Chưa có đề Reading'));
    expect(find.text('Chưa có bài Reading phù hợp.'), findsNothing);
    expect(find.text('Thử lại'), findsOneWidget);
    empty = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    await waitFor(tester, find.text('Cambridge IELTS 15'));
    expect(listReads, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Search of paged list makes loaded-only scope clear',
      (tester) async {
    fullPage = true;
    await mount(tester, GlobalKey(), 1);
    await waitFor(tester, find.text('Reading · Đã tải 20 đề'));
    await tester.enterText(find.byType(TextField), 'not-in-loaded-page');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài Reading phù hợp.'), findsOneWidget);
    expect(find.text('Tải thêm đề hoặc thử từ khóa khác.'), findsOneWidget);
    expect(find.text('Tải thêm'), findsOneWidget);
    expect(listReads, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

}
