import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _CatalogFixture extends ListeningService {
  bool empty = false;
  bool denied = false;
  bool contrastCases = false;
  bool mixedScaleCases = false;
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
    return [
      const DictationExercise(
        id: 'first',
        title: 'Long conversation',
        bandLevel: 'Band 5.0 - 6.0',
        sourceTopic: 'Speaking together',
        durationMinutes: 8,
        declaredTotalSentences: 6,
        category: 'conversations',
        sentences: [],
      ),
      const DictationExercise(
        id: 'second',
        title: 'Short IELTS',
        bandLevel: 'Band 4.0 - 5.0',
        sourceTopic: 'Daily life',
        durationMinutes: 4,
        declaredTotalSentences: 3,
        category: 'ielts_speaking',
        sentences: [],
      ),
      if (mixedScaleCases) ...const [
        DictationExercise(id: 'high-band', title: 'Upper IELTS fixture',
          bandLevel: 'Band 7.5 - 8.5', sourceTopic: '', durationMinutes: 6,
          declaredTotalSentences: 1, category: 'ielts_speaking', sentences: []),
        DictationExercise(id: 'cefr-a2', title: 'CEFR A2 fixture',
          bandLevel: 'A2', sourceTopic: '', durationMinutes: 3,
          declaredTotalSentences: 1, category: 'easy_english', sentences: []),
        DictationExercise(id: 'cefr-c1', title: 'CEFR C1 fixture',
          bandLevel: 'C1', sourceTopic: '', durationMinutes: 3,
          declaredTotalSentences: 1, category: 'easy_english', sentences: []),
        DictationExercise(id: 'unclassified', title: 'Unknown fixture',
          bandLevel: 'Unclassified', sourceTopic: '', durationMinutes: 3,
          declaredTotalSentences: 1, category: 'conversations', sentences: []),
      ],
      if (contrastCases) ...const [
        DictationExercise(
          id: 'bbc', title: 'News', bandLevel: 'Band 6.0',
          sourceTopic: '', durationMinutes: 10, declaredTotalSentences: 25,
          category: 'bbc_english', sentences: [],
        ),
        DictationExercise(
          id: 'ted', title: 'Talk', bandLevel: 'Band 7.0',
          sourceTopic: '', durationMinutes: 12, declaredTotalSentences: 40,
          category: 'ted_ed', sentences: [],
        ),
      ],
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

  Future<void> mount(WidgetTester tester, GlobalKey shot, double scale,
      {ThemeData? theme}) async {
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
      theme: theme ?? AppTheme.lightTheme,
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


  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Actual Dictation mixed-scale sort keeps IELTS and CEFR separate $width $brightness',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        service.mixedScaleCases = true;
        await mount(tester, GlobalKey(), 1.5,
            theme: brightness == Brightness.dark ? AppTheme.darkTheme : AppTheme.lightTheme);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        void expectOrder(List<String> ids) {
          final offsets = ids.map((id) => tester.getTopLeft(
              find.byKey(ValueKey('dictation-start-$id'))).dy).toList();
          for (var i = 1; i < offsets.length; i++) {
            expect(offsets[i - 1], lessThan(offsets[i]),
                reason: '${ids[i - 1]} before ${ids[i]}');
          }
        }
        await tap(find.text('Thứ tự mặc định'));
        await tap(find.text('Band điểm giảm dần'));
        expectOrder(['high-band', 'first', 'second', 'cefr-c1', 'cefr-a2', 'unclassified']);
        expect(find.text('IELTS Band'), findsOneWidget);
        expect(find.text('CEFR'), findsOneWidget);
        expect(find.text('Khác / Chưa xác định'), findsOneWidget);
        await tap(find.text('Band điểm giảm dần'));
        await tap(find.text('Band điểm tăng dần'));
        expectOrder(['second', 'first', 'high-band', 'cefr-a2', 'cefr-c1', 'unclassified']);
        expect(service.reads, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Actual dictation library contrast $width $brightness',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        service.contrastCases = true;
        await mount(tester, GlobalKey(), width == 320 ? 1.5 : 1,
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme : AppTheme.lightTheme);
        void readable(Finder box, String label) {
          expect(box, findsOneWidget);
          final background =
              (tester.widget<Container>(box).decoration! as BoxDecoration).color!;
          final text = tester.widget<Text>(
              find.descendant(of: box, matching: find.byType(Text)).first);
          final luminances = [background.computeLuminance(),
              text.style!.color!.computeLuminance()]..sort();
          expect((luminances.last + 0.05) / (luminances.first + 0.05),
              greaterThanOrEqualTo(4.5), reason: label);
        }
        readable(find.byKey(const ValueKey('dictation-category-tab-0')),
            'active category tab');
        readable(find.byKey(const ValueKey('dictation-category-tab-1')),
            'inactive category tab');
        for (final id in ['first', 'second', 'bbc', 'ted']) {
          readable(find.byKey(ValueKey('dictation-category-$id')), 'category $id');
          readable(find.byKey(ValueKey('dictation-difficulty-$id')), 'difficulty $id');
          readable(find.byKey(ValueKey('dictation-start-$id')), 'start $id');
        }
        final conversation = find.text('Hội thoại');
        await tester.ensureVisible(conversation);
        await tester.tap(conversation);
        await tester.pumpAndSettle();
        expect(find.text('Long conversation'), findsOneWidget);
        expect(find.text('News'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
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
      expect(find.text('Luyện tập'), findsNothing);
      expect(find.text('IELTS'), findsWidgets);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
      await frame('catalogue');
      await tester.enterText(search, 'Short');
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

  testWidgets('Catalogue displays only real account-scoped previous receipts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-history-owner');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await tester.runAsync(() => DictationScoreRepository().record(
      DictationPracticeScore(
        attemptId: 'prior', exerciseId: 'first', exactCount: 1,
        checkedCount: 2, totalCount: 6, wordMatchRatio: .75,
        completedAt: DateTime.utc(2026, 12, 26),
      ),
    ));
    await mount(tester, GlobalKey(), 1);
    for (var attempt = 0; attempt < 15; attempt++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      if (find.text('Lượt trước trên máy: 2/6 câu đã kiểm tra').evaluate().isNotEmpty) break;
    }
    expect(find.text('Lượt trước trên máy: 2/6 câu đã kiểm tra'), findsOneWidget);
    final bar = find.byWidgetPredicate((widget) =>
        widget is LinearProgressIndicator &&
        widget.semanticsLabel == 'Tiến độ lượt trước trên máy');
    expect(tester.widget<LinearProgressIndicator>(bar).value, closeTo(2 / 6, .001));
    expect(find.text('Lượt trước trên máy: 0/3 câu đã kiểm tra'), findsNothing);
    UserScope.instance.selectForTesting('dictation-history-other');
    await tester.pumpAndSettle();
    expect(find.text('Lượt trước trên máy: 2/6 câu đã kiểm tra'), findsNothing);
    expect(bar, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
