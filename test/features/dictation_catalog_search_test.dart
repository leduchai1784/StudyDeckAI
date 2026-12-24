import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _CatalogFixture extends ListeningService {
  bool empty = false;
  bool denied = false;
  int reads = 0;
  int forcedReads = 0;

  @override
  Future<List<DictationExercise>> fetchDictationExercises({
    bool forceRefresh = false,
  }) async {
    reads++;
    if (forceRefresh) forcedReads++;
    if (denied) throw StateError('download failed');
    if (empty) return [];
    return const [
      DictationExercise(
        id: 'first',
        title: 'Long conversation',
        bandLevel: 'Band 5.0 - 6.0',
        sourceTopic: 'Speaking together',
        durationMinutes: 8,
        declaredTotalSentences: 6,
        category: 'conversations',
        sentences: [],
      ),
      DictationExercise(
        id: 'second',
        title: 'Short IELTS',
        bandLevel: 'Band 4.0 - 5.0',
        sourceTopic: 'Daily life',
        durationMinutes: 4,
        declaredTotalSentences: 3,
        category: 'ielts_speaking',
        sentences: [],
      ),
    ];
  }
}

void main() {
  late _CatalogFixture service;
  setUp(() {
    service = _CatalogFixture();
    ListeningService.overrideForTesting = service;
  });
  tearDown(() => ListeningService.overrideForTesting = null);

  Future<void> mount(WidgetTester tester, GlobalKey shot, double scale) async {
    final router = GoRouter(
      initialLocation: '/dictation',
      routes: [
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/dictation',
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
    await tester.pumpAndSettle();
    expect(find.byType(DictationLibraryScreen), findsOneWidget);
  }

  for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.5)]) {
    testWidgets('Actual dictation route clears search and filters $width x $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final shot = GlobalKey();
      // The same fonts in both regular CI and visual fixture CI.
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
      await mount(tester, shot, scale);

      Future<void> frame(String name) async {
        final capture = Platform.environment['DICTATION_LIBRARY_CAPTURE_DIR'];
        if (capture == null || scale != 1) return;
        final layer =
            shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-dictation-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      final first = find.text('Long conversation');
      final second = find.text('Short IELTS');
      final search = find.byType(TextField);
      expect(find.text('Thứ tự mặc định'), findsOneWidget);
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
      await frame('catalogue');
      await tester.enterText(search, 'Short IELTS');
      await tester.pumpAndSettle();
      expect(first, findsNothing);
      expect(second, findsOneWidget);
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);

      final conversation = find.text('Hội thoại');
      await tester.ensureVisible(conversation);
      await tester.tap(conversation);
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(second, findsNothing);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'not found');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy bài nghe phù hợp'), findsOneWidget);
      expect(find.text('Chưa có bài chép chính tả'), findsNothing);
      expect(tester.takeException(), isNull);
      final reset = find.text('Xóa bộ lọc');
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await frame('filtered-empty');
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(service.reads, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Empty catalogue reloads, but does not claim a search miss',
      (tester) async {
    service.empty = true;
    await mount(tester, GlobalKey(), 1);
    expect(find.text('Chưa có bài chép chính tả'), findsOneWidget);
    expect(find.text('Không tìm thấy bài nghe phù hợp'), findsNothing);
    service.empty = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Long conversation'), findsOneWidget);
    expect(service.forcedReads, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Download error stays distinct from a genuinely empty catalogue',
      (tester) async {
    service.denied = true;
    await mount(tester, GlobalKey(), 1);
    expect(find.text('Không thể tải danh sách chép chính tả từ máy chủ.'),
        findsOneWidget);
    expect(find.text('Chưa có bài chép chính tả'), findsNothing);
    service.denied = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Long conversation'), findsOneWidget);
    expect(service.forcedReads, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
