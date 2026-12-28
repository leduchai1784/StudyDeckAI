import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise the real scoped transaction with a failing platform write.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_topics_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_practice_screen.dart';

import 'writing_translation_fixture.dart';

class _FailFirstWrite extends InMemorySharedPreferencesStore {
  _FailFirstWrite() : super.empty();

  final writes = <Object>[];
  final retry = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes.add(value);
    if (writes.length == 1) throw StateError('Storage unavailable');
    await retry.future;
    return super.setValue(valueType, key, value);
  }
}

double _contrast(Color foreground, Color background) {
  final f = foreground.computeLuminance() + 0.05;
  final b = background.computeLuminance() + 0.05;
  return f > b ? f / b : b / f;
}

void _readable(Color foreground, Color background, String label) {
  expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5),
      reason: '$label: $foreground on $background');
}

void main() {
  useWritingTranslationFixture();
  final boundary = GlobalKey();
  late List<WritingTranslationExercise> lessons;
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    lessons = await WritingTranslationRepository(useCloud: false)
        .getExercisesByStep(1);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('writing-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    Future<void> mount(WidgetTester t, Widget home,
        {ThemeMode mode = ThemeMode.light, double? textScale}) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: mode,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(textScale ?? (width == 320 ? 1.6 : 1))),
                  child: child!),
              home: home)));
    }

    Future<void> capture(WidgetTester t, String name) async {
      const dir = String.fromEnvironment('WRITING_PNG');
      if (dir.isEmpty || (width != 390 && !name.endsWith('-$width'))) return;
      await t.pump();
      await t.runAsync(() async {
        final image = await (boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(dir).create(recursive: true);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(WidgetTester t, String label) async {
      final target = find.text(label);
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      if (!const bool.fromEnvironment('USE_CLOUD_CATALOG',
          defaultValue: true)) {
        await t.pump();
        // Allow the fixture-backed catalog screen futures to settle.
        for (var i = 0; i < 100 && t.binding.hasScheduledFrame; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }
      await t.pumpAndSettle();
    }

    Future<void> submit(WidgetTester t, String value) async {
      final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
      await t.enterText(find.byType(TextField), value);
      await t.pumpAndSettle();
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      await t.tap(send);
      await t.tap(send);
      await t.pumpAndSettle();
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Original Task 1 review requires literal boundaries $width $mode',
          (t) async {
        await mount(t, WritingTestsListScreen(
          loadPrompts: () async => [originalWritingTask1],
        ), mode: mode, textScale: 1.5);
        await t.pumpAndSettle();
        await tap(t, 'Vào viết bài');
        final field = find.byType(TextField);
        await t.enterText(field, 'đ240 390ộ đJan chữvisits');
        await t.pumpAndSettle();
        await tap(t, 'Nộp bài');
        expect(find.text('Xem lại bài viết'), findsOneWidget);
        expect(find.text('Chưa thấy từ khóa hoặc số liệu khớp trực tiếp.'),
            findsOneWidget);
        expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
        await tap(t, 'Sửa bài');
        await t.enterText(field, 'In January, 240 visits.');
        await t.pumpAndSettle();
        await tap(t, 'Nộp bài');
        expect(find.text('Số liệu: 240'), findsOneWidget);
        expect(find.text('Nhãn / đối tượng: Jan'), findsOneWidget);
        expect(find.text('Đơn vị: visits'), findsOneWidget);
        expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
        await tap(t, 'Sửa bài');
        expect(t.widget<TextField>(field).controller!.text,
            'In January, 240 visits.');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('Translation hint, jump and comparison contrast $width $mode',
          (t) async {
        final exercise = WritingTranslationExercise.fromJson({
          'exercise_id': 'buoc1-theme-fixture',
          'title': 'Hai câu luyện viết',
          'sentences': [
            {'vi': 'Tôi học.', 'answer': 'I study.'},
            {'vi': 'Tôi đọc.', 'answer': 'I read.'},
          ],
        });
        await mount(t, WritingTranslationPracticeScreen(exercise: exercise),
            mode: mode);
        await t.pumpAndSettle();
        Color fill(Finder box) =>
            (t.widget<Container>(box).decoration! as BoxDecoration).color!;
        Color ink(Finder box) => t.widget<Text>(
            find.descendant(of: box, matching: find.byType(Text)).first
          ).style!.color!;
        final hint = find.byKey(const ValueKey('writing-hint-word-0'));
        expect(hint, findsOneWidget);
        _readable(ink(hint), fill(hint), 'masked hint');
        await t.ensureVisible(hint);
        await t.tap(hint);
        await t.pumpAndSettle();
        _readable(ink(hint), fill(hint), 'revealed hint');
        final maskedAgain = find.byKey(const ValueKey('writing-hint-word-1'));
        _readable(ink(maskedAgain), fill(maskedAgain), 'remaining masked hint');
        await tap(t, '1/2');
        final current = find.byKey(const ValueKey('writing-sentence-jump-0'));
        _readable(ink(current), fill(current), 'current sentence');
        await t.tap(current);
        await t.pumpAndSettle();
        // Non-matching response is only a comparison, not a failure score.
        await submit(t, 'A different translation.');
        expect(find.textContaining('Đối chiếu'), findsOneWidget);
        final reference = find.byType(SelectableText);
        expect(reference, findsOneWidget);
        final comparison = find.ancestor(
            of: reference,
            matching: find.byWidgetPredicate(
                (w) => w is Container && w.key is GlobalKey));
        expect(comparison, findsOneWidget);
        final referenceInk = t.widget<SelectableText>(reference).style!.color!;
        final referenceBackground = fill(comparison);
        _readable(referenceInk, referenceBackground, 'reference answer');
        _readable(
            t.widget<Text>(find.text('Bản dịch tham khảo')).style!.color!,
            referenceBackground, 'reference label');
        _readable(
            t.widget<Text>(find.descendant(
                of: comparison, matching: find.text('A different translation.')))
                .style!.color!,
            referenceBackground, 'typed comparison');
        await tap(t, 'Làm lại');
        await submit(t, exercise.sentences.first.answer);
        expect(find.textContaining('khớp bản dịch'), findsOneWidget);
        _readable(t.widget<SelectableText>(reference).style!.color!,
            fill(comparison), 'matching reference');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('Translation advances one sentence on rapid taps at $width',
        (t) async {
      final exercise = WritingTranslationExercise.fromJson({
        'id': 'buoc1-navigation-fixture',
        'exercise_id': 'buoc1-navigation-fixture',
        'title': 'Ba câu luyện viết',
        'topic': {
          'en': 'Daily practice',
          'question': 'Translate each sentence',
          'taskType': 'Bước 1',
        },
        'band_target': 'Bước 1',
        'sentences': [
          {'vi': 'Tôi học.', 'hint': 'study', 'answer': 'I study.'},
          {'vi': 'Tôi đọc.', 'hint': 'read', 'answer': 'I read.'},
          {'vi': 'Tôi viết.', 'hint': 'write', 'answer': 'I write.'},
        ],
        'order_index': 1,
      });
      await mount(t, WritingTranslationPracticeScreen(exercise: exercise));
      await t.pumpAndSettle();
      final input = find.byType(TextField);
      await t.enterText(input, 'A draft, not submitted');
      await t.pumpAndSettle();
      final next = find.text('Câu sau');
      await t.ensureVisible(next);
      await t.pumpAndSettle();
      final point = t.getCenter(next.hitTestable());
      await t.tapAt(point);
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(find.text('3/3'), findsNothing, reason: 'Cannot skip sentence 2');
      expect(find.text('2/3'), findsOneWidget);
      expect(t.widget<TextField>(input).controller!.text, isEmpty);
      await tap(t, 'Câu trước');
      expect(t.widget<TextField>(input).controller!.text,
          'A draft, not submitted');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    _FailFirstWrite installFailingStore() {
      final store = _FailFirstWrite();
      final original = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() {
        if (!store.retry.isCompleted) store.retry.complete();
        SharedPreferencesStorePlatform.instance = original;
      });
      return store;
    }

    testWidgets('Writing hub and dark editor at $width', (t) async {
      await mount(t, const WritingHubScreen());
      await t.pumpAndSettle();
      expect(find.text('Luyện Viết IELTS'), findsOneWidget);
      expect(find.text('Luyện Dịch IELTS'), findsOneWidget);
      expect(find.textContaining('1.700+'), findsNothing);
      await capture(t, 'writing-hub-$width');
      expect(t.takeException(), isNull);
      await mount(t, WritingPracticeScreen(
          prompt: WritingMockData.prompts.first,
          initialDraft: 'My own essay.'), mode: ThemeMode.dark);
      await t.pumpAndSettle();
      final action = find.byKey(const ValueKey('writing-submit-essay'));
      final button = t.widget<ElevatedButton>(action);
      expect(button.onPressed, isNotNull);
      final style = button.style!;
      _readable(style.foregroundColor!.resolve({})!,
          style.backgroundColor!.resolve({})!, 'dark essay action');
      await capture(t, 'essay-dark-$width');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });

    if (!const bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true)) {
      testWidgets('Writing hub to translation at $width', (t) async {
        final store = installFailingStore();
        final router =
            GoRouter(initialLocation: '/skill/writing', routes: userRoutes);
        addTearDown(router.dispose);
        await mount(t, Router.withConfig(config: router));
        await t.pumpAndSettle();
        await tap(t, 'Luyện Dịch IELTS');
        await tap(t, WritingTranslationStepMeta.allSteps.first.title);
        await tap(t, lessons.first.title);
        final answer = lessons.first.sentences.first.answer;
        await submit(t, answer);
        await t.ensureVisible(find.text('Thử lưu lại'));
        await t.pumpAndSettle();
        await capture(t, 'route-error-$width');
        await tap(t, 'Thử lưu lại');
        store.retry.complete();
        await t.pumpAndSettle();
        expect(store.writes, hasLength(2));
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
            answer);
        expect(find.text('Đã lưu khớp mẫu'), findsOneWidget);
        final count = lessons.first.sentences.length;

        await tap(t, '1/$count');
        await tap(t, '$count');
        expect(find.text(lessons.first.sentences.last.vi), findsOneWidget);
        await submit(t, 'My own translation.');
        await tap(t, 'Tổng kết');
        expect(find.text('Đã trả lời 2/$count câu'), findsOneWidget);
        expect(find.text('1/2 bản dịch khớp mẫu'), findsOneWidget);
        await capture(t, 'route-summary-$width');
      });
    }

    Future<(_FailFirstWrite, WritingTranslationExercise)> failFirstSave(
        WidgetTester t) async {
      final store = installFailingStore();
      final lesson = WritingTranslationExercise.fromJson({
        'exercise_id': 'buoc1-save',
        'title': 'Thói quen',
        'sentences': [
          {'vi': 'Tôi học.', 'answer': 'I study.'},
          {'vi': 'Tôi đi bộ.', 'answer': 'I walk.'},
        ],
      });
      await mount(
          t,
          WritingTranslationTopicsScreen(
            stepMeta: WritingTranslationStepMeta.allSteps.first,
            loadExercises: (_) async => [lesson],
          ));
      await t.pumpAndSettle();
      await tap(t, lesson.title);
      final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
      await submit(t, 'I STUDY!');
      expect(store.writes, hasLength(1));
      expect(find.textContaining('khớp bản dịch'), findsOneWidget);
      expect(find.text('Đã lưu khớp mẫu'), findsNothing);
      expect(t.widget<IconButton>(send).onPressed, isNull);
      expect(await store.getAll(), isEmpty);
      expect(find.text('Thử lưu lại'), findsOneWidget);
      return (store, lesson);
    }

    testWidgets('Stale Writing retry cannot save after sign-out at $width',
        (t) async {
      final (store, lesson) = await failFirstSave(t);
      final oldRetry = t.widget<TextButton>(
          find.widgetWithText(TextButton, 'Thử lưu lại')).onPressed!;
      UserScope.instance.selectForTesting('other-writer');
      await t.pumpAndSettle();
      expect(find.text('Phiên học đã kết thúc vì tài khoản thay đổi.'),
          findsOneWidget);
      expect(find.text('Thử lưu lại'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      oldRetry();
      await t.pumpAndSettle();
      expect(store.writes, hasLength(1));
      expect(
          await WritingTranslationRepository.instance
              .getCompletedSentenceIndices(lesson.exerciseId),
          isEmpty);
    });

    testWidgets('Retry a failed progress save without resubmitting at $width',
        (t) async {
      final (store, lesson) = await failFirstSave(t);
      expect(
          await WritingTranslationRepository.instance
              .getCompletedSentenceIndices(lesson.exerciseId),
          isEmpty);
      final retry = find.text('Thử lưu lại');
      await t.ensureVisible(retry);
      await t.pumpAndSettle();
      await capture(t, 'save-error-$width');
      await t.tap(retry);
      await t.tap(retry);
      await t.pumpAndSettle();
      expect(store.writes, [store.writes.first, store.writes.first]);
      expect(find.text('Đã lưu khớp mẫu'), findsNothing);
      expect(
          t
              .widget<TextButton>(
                  find.widgetWithText(TextButton, "Thử lưu lại"))
              .onPressed,
          isNull);
      await tap(t, 'Câu sau');
      await t.enterText(find.byType(TextField), 'I walk.');
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(store.writes, hasLength(2));
      expect(find.textContaining('khớp bản dịch'), findsNothing);
      store.retry.complete();
      await t.pumpAndSettle();
      expect(find.text("Đã hoàn thành"), findsNothing);
      await tap(t, "Câu trước");
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
          'I STUDY!');
      await capture(t, 'saved-$width');
      expect(find.text('Đã lưu khớp mẫu'), findsOneWidget);
      expect(find.text('Thử lưu lại'), findsNothing);
      await tap(t, 'Câu sau');
      await submit(t, 'Different translation.');
      expect(store.writes, hasLength(2));
      await tap(t, 'Tổng kết');
      expect(find.text('Đã trả lời 2/2 câu'), findsOneWidget);
      expect(find.text('1/2 bản dịch khớp mẫu'), findsOneWidget);
      expect(find.text('I STUDY!'), findsOneWidget);
      await capture(t, 'summary-$width');
      await t.scrollUntilVisible(find.text('Kết thúc lượt luyện'), 150,
          scrollable: find.byType(Scrollable).first);
      await tap(t, 'Kết thúc lượt luyện');
      await (await SharedPreferences.getInstance()).reload();
      await tap(t, lesson.title);
      expect(find.text('Đã lưu khớp mẫu'), findsOneWidget);
      expect(
          await WritingTranslationRepository.instance
              .getCompletedSentenceIndices(lesson.exerciseId),
          {0});
    });

    testWidgets('Translation retry, comparison and next at $width', (t) async {
      final pending = Completer<List<WritingTranslationExercise>>();
      var calls = 0;
      await mount(
          t,
          WritingTranslationTopicsScreen(
              stepMeta: WritingTranslationStepMeta.allSteps.first,
              loadExercises: (_) async {
                if (calls++ == 0) return pending.future;
                return lessons;
              }));
      await capture(t, '01-loading');
      pending.completeError(StateError('offline'));
      await t.pumpAndSettle();
      await capture(t, '02-retry');
      await tap(t, 'Thử lại');
      await capture(t, '03-lessons');
      final lesson = lessons.first;
      await tap(t, lesson.title);
      expect(find.text(lesson.sentences.first.vi), findsOneWidget);
      await capture(t, '04-prompt');
      final field = find.byType(TextField);
      final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
      expect(find.descendant(of: field, matching: send), findsOneWidget);
      expect(find.text('NỘP (ENTER)'), findsNothing);
      expect(t.widget<IconButton>(send).onPressed, isNull);
      await t.enterText(field, '   ');
      await t.pump();
      expect(t.widget<IconButton>(send).onPressed, isNull);
      expect(find.byType(SelectableText), findsNothing);
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.enterText(field, 'I practise English.');
      await t.pumpAndSettle();
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await capture(t, '05-input');
      await t.testTextInput.receiveAction(TextInputAction.done);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.textContaining('Đối chiếu'), findsOneWidget);
      await capture(t, '06-compare');
      await tap(t, 'Làm lại');
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.byType(SelectableText), findsNothing);
      await capture(t, '07-redo');
      await t.enterText(field, lesson.sentences.first.answer);
      await t.pumpAndSettle();
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      await t.tap(send);
      await t.pumpAndSettle();
      expect(find.textContaining('khớp bản dịch'), findsOneWidget);
      await capture(t, '08-match');
      await t.enterText(field, 'Edited');
      await t.pump();
      expect(find.byType(SelectableText), findsNothing);
      await tap(t, 'Câu sau');
      expect(find.text(lesson.sentences[1].vi), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await capture(t, '09-next');
      await tap(t, 'Câu trước');
      expect(find.text(lesson.sentences.first.vi), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text(lesson.title), findsOneWidget);
      await capture(t, '10-back');
      expect(t.takeException(), isNull);
    });
    testWidgets('Writing Task 1 missing chart is preview only at $width',
        (t) async {
      final chart =
          WritingMockData.prompts.firstWhere((p) => p.id == 'task1_001');
      await mount(t, WritingTestsListScreen(loadPrompts: () async => [chart]));
      await t.pumpAndSettle();
      await tap(t, 'Xem trước');
      expect(find.text(chart.promptText), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(chart.sampleEssayBand8), findsNothing);
      expect(find.byKey(const ValueKey('writing-elapsed-time')), findsNothing);
      expect(find.byKey(const ValueKey('writing-submit-essay')), findsNothing);
      await capture(t, '14-preview');
      await capture(t, 'essay-preview-$width');
    });
    testWidgets('Empty lessons at $width', (t) async {
      await mount(
          t,
          WritingTranslationTopicsScreen(
              stepMeta: WritingTranslationStepMeta.allSteps.first,
              loadExercises: (_) async => []));
      await t.pumpAndSettle();
      expect(find.text('Chưa có bài luyện dịch.'), findsOneWidget);
      await capture(t, '11-empty');
    });
    testWidgets('Essay draft and unavailable AI at $width', (t) async {
      await mount(
          t,
          WritingTestsListScreen(
              loadPrompts: () async => [WritingMockData.prompts.first]));
      await t.pumpAndSettle();
      await tap(t, 'Vào viết bài');
      expect(find.textContaining('Chấm chữa bằng AI hiện chưa khả dụng'),
          findsOneWidget);
      await capture(t, '12-essay');
      await capture(t, 'essay-editor-$width');
      await tap(t, 'Đính kèm tài liệu');
      expect(find.text('Word / PDF / TXT'), findsOneWidget);
      expect(find.text('Chụp ảnh'), findsNothing);
      await tap(t, 'Đính kèm tài liệu');
      final field = find.byType(TextField);
      final essay = 'City traffic ' * 26;
      expect(
        t.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Nộp bài'))
            .onPressed,
        isNull,
      );
      await t.enterText(field, essay);
      await t.pumpAndSettle();
      expect(find.text('Nhận góp ý AI'), findsNothing);
      final progress = find.byKey(const ValueKey('writing-word-progress'));
      expect(t.widget<LinearProgressIndicator>(progress).value,
          closeTo(52 / WritingMockData.prompts.first.minWords, 0.0001));
      final action = find.byKey(const ValueKey('writing-submit-essay'));
      final position = t.getTopLeft(action).dy;
      await t.drag(find.byType(SingleChildScrollView).last,
          const Offset(0, -120));
      await t.pumpAndSettle();
      expect(t.getTopLeft(action).dy, position);
      t.view.viewInsets = const FakeViewPadding(bottom: 180);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.getBottomLeft(action).dy,
          lessThanOrEqualTo((width == 320 ? 640 : 844) - 180));
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await capture(t, 'essay-filled-$width');
      await tap(t, 'Nộp bài');
      expect(find.text('Xem lại bài viết'), findsOneWidget);
      expect(find.text('52 từ · Mục tiêu ${WritingMockData.prompts.first.minWords} từ'),
          findsOneWidget);
      expect(find.text('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
      await capture(t, 'essay-review-$width');
      await tap(t, 'Sửa bài');
      expect(t.widget<TextField>(field).controller!.text, essay);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await capture(t, '13-draft');
      await capture(t, 'essay-draft-$width');
      await tap(t, 'Viết tiếp');
      expect(t.widget<TextField>(field).controller!.text, 'City traffic ' * 26);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Rời bài');
      expect(find.text('Vào viết bài'), findsOneWidget);
      expect(find.text('Có bản nháp trong phiên'), findsOneWidget);
      await tap(t, 'Vào viết bài');
      expect(t.widget<TextField>(field).controller!.text, essay);
      await tap(t, 'Nộp bài');
      expect(find.byType(SelectableText), findsOneWidget);
      UserScope.instance.selectForTesting('other-writing-fixture');
      await t.pumpAndSettle();
      expect(find.text('Xem lại bài viết'), findsNothing);
      expect(find.byType(SelectableText), findsNothing);
      await tap(t, 'Đóng');
      expect(find.text('Phiên viết đã kết thúc vì tài khoản thay đổi.'),
          findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Vào viết bài');
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    });

    if (width == 390) {
      testWidgets('Essay drafts do not follow other Writing prompts', (t) async {
        await mount(t, WritingTestsListScreen(
          loadPrompts: () async => WritingMockData.prompts.take(2).toList(),
        ));
        await t.pumpAndSettle();
        final search = find.byType(TextField);
        await t.enterText(search, 'Traffic Congestion');
        await t.pumpAndSettle();
        await tap(t, 'Vào viết bài');
        await t.enterText(find.byType(TextField), 'My first essay.');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await tap(t, 'Rời bài');
        await t.enterText(search, 'Competitive Sport');
        await t.pumpAndSettle();
        await tap(t, 'Vào viết bài');
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
            isEmpty);
        await t.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
