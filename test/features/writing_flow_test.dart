import 'package:studydeck_ai/features/skills/writing/screens/writing_hub_screen.dart';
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
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_topics_screen.dart';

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

void main() {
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
    Future<void> mount(WidgetTester t, Widget home) async {
      // Cached futures from another widget test belong to its fake clock.
      for (final step in WritingTranslationStepMeta.allSteps) {
        rootBundle
            .evict('assets/data/writing_translation_buoc${step.step}.json');
      }
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
                  child: child!),
              home: home)));
    }

    Future<void> capture(WidgetTester t, String name) async {
      const dir = String.fromEnvironment('WRITING_PNG');
      if (dir.isEmpty || width != 390) return;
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
        // Allow real asset decoding between frames while loading the offline catalog.
        for (var i = 0; i < 100 && t.binding.hasScheduledFrame; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }
      await t.pumpAndSettle();
    }

    if (!const bool.fromEnvironment('USE_CLOUD_CATALOG', defaultValue: true)) {
      testWidgets('Writing hub to translation at $width', (t) async {
        final router =
            GoRouter(initialLocation: '/skill/writing', routes: userRoutes);
        addTearDown(router.dispose);
        await mount(t, Router.withConfig(config: router));
        await t.pumpAndSettle();
        await tap(t, 'Luyện Dịch IELTS');
        await tap(t, WritingTranslationStepMeta.allSteps.first.title);
        await tap(t, lessons.first.title);
        final send = find.byTooltip('Gửi bản dịch');
        final count = lessons.first.sentences.length;
        expect(send, findsOneWidget);
        await tap(t, '1/$count');
        await tap(t, '$count');
        expect(find.text(lessons.first.sentences.last.vi), findsOneWidget);
        await t.enterText(find.byType(TextField), 'My own translation.');
        await t.pumpAndSettle();
        await t.ensureVisible(send);
        await t.pumpAndSettle();
        await t.tap(send);
        await t.pumpAndSettle();
        await tap(t, 'Tổng kết');
        expect(find.text('Đã trả lời 1/$count câu'), findsOneWidget);
        expect(find.text('0/1 bản dịch khớp mẫu'), findsOneWidget);
      });
    }

    Future<void> submit(WidgetTester t, String value) async {
      final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
      await t.enterText(find.byType(TextField), value);
      await t.pumpAndSettle();
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      await t.tap(send);
      await t.pumpAndSettle();
    }

    Future<(_FailFirstWrite, WritingTranslationExercise)> failFirstSave(
        WidgetTester t) async {
      final store = _FailFirstWrite();
      final original = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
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
      expect(find.text('Đã khớp mẫu'), findsNothing);
      expect(t.widget<IconButton>(send).onPressed, isNull);
      expect(await store.getAll(), isEmpty);
      expect(find.text('Thử lưu lại'), findsOneWidget);
      return (store, lesson);
    }

    testWidgets('Stale Writing retry cannot save after sign-out at $width',
        (t) async {
      final (store, lesson) = await failFirstSave(t);
      UserScope.instance.selectForTesting('other-writer');
      await tap(t, 'Thử lưu lại');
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
      await tap(t, 'Thử lưu lại');
      expect(store.writes, [store.writes.first, store.writes.first]);
      expect(find.text('Đã khớp mẫu'), findsNothing);
      expect(
          t
              .widget<TextButton>(
                  find.widgetWithText(TextButton, "Thử lưu lại"))
              .onPressed,
          isNull);
      await tap(t, "Câu sau");
      store.retry.complete();
      await t.pumpAndSettle();
      expect(find.text("Đã khớp mẫu"), findsNothing);
      await tap(t, "Câu trước");
      expect(find.text('Đã khớp mẫu'), findsOneWidget);
      expect(find.text('Thử lưu lại'), findsNothing);
      await tap(t, 'Câu sau');
      await submit(t, 'Different translation.');
      expect(store.writes, hasLength(2));
      await tap(t, 'Tổng kết');
      expect(find.text('Đã trả lời 2/2 câu'), findsOneWidget);
      expect(find.text('1/2 bản dịch khớp mẫu'), findsOneWidget);
      expect(find.text('I STUDY!'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Kết thúc lượt luyện'), 150,
          scrollable: find.byType(Scrollable).first);
      await tap(t, 'Kết thúc lượt luyện');
      await (await SharedPreferences.getInstance()).reload();
      await tap(t, lesson.title);
      expect(find.text('Đã khớp mẫu'), findsOneWidget);
      expect(
          await WritingTranslationRepository.instance
              .getCompletedSentenceIndices(lesson.exerciseId),
          {0});
    });

    testWidgets('Translation retry, comparison and next at $width', (t) async {
      final lesson = WritingTranslationExercise.fromJson({
        'exercise_id': 'buoc1-test',
        'title': 'Thói quen',
        'sentences': [
          {
            'vi': 'Tôi học tiếng Anh mỗi ngày.',
            'answer': 'I study English every day.'
          },
          {'vi': 'Cô ấy đi bộ đến trường.', 'answer': 'She walks to school.'},
        ],
      });
      final pending = Completer<List<WritingTranslationExercise>>();
      var calls = 0;
      await mount(
          t,
          WritingTranslationTopicsScreen(
              stepMeta: WritingTranslationStepMeta.allSteps.first,
              loadExercises: (_) async {
                if (calls++ == 0) return pending.future;
                return [lesson];
              }));
      await capture(t, '01-loading');
      pending.completeError(StateError('offline'));
      await t.pumpAndSettle();
      await capture(t, '02-retry');
      await tap(t, 'Thử lại');
      await capture(t, '03-lessons');

      await tap(t, lesson.title);
      expect(find.text(lesson.sentences.first.vi), findsOneWidget);
      await capture(t, '04-prompt');
      await tap(t, 'Gợi ý');
      expect(find.text('I study …'), findsOneWidget);
      expect(find.text(lesson.sentences.first.answer), findsNothing);
      await tap(t, 'Ẩn gợi ý');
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
      await t.enterText(field, 'I learn English\nevery day.');
      await t.pumpAndSettle();
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await capture(t, '05-input');
      expect(
          t.widget<TextField>(field).textInputAction, TextInputAction.newline);
      await t.testTextInput.receiveAction(TextInputAction.newline);
      await t.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
      expect(t.widget<TextField>(field).controller!.text, contains('\n'));
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      await t.tap(send);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.textContaining('Đối chiếu'), findsOneWidget);
      final repository = WritingTranslationRepository(useCloud: false);
      expect(await repository.getCompletedSentenceIndices(lesson.exerciseId),
          isEmpty);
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

      await tap(t, 'Câu sau');
      expect(find.text(lesson.sentences[1].vi), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await capture(t, '09-next');
      await tap(t, 'Câu trước');
      expect(find.text(lesson.sentences.first.vi), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text,
          lesson.sentences.first.answer);
      await tap(t, 'Câu sau');
      await t.enterText(field, 'She goes to school on foot.');
      await t.pumpAndSettle();
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      await t.tap(send);
      await t.pumpAndSettle();
      await capture(t, '09-second-feedback');
      await tap(t, 'Tổng kết');
      expect(find.text('Đã trả lời 2/2 câu'), findsOneWidget);
      expect(find.text('1/2 bản dịch khớp mẫu'), findsOneWidget);
      expect(
          await repository.getCompletedSentenceIndices(lesson.exerciseId), {0});
      await capture(t, '10-summary');
      await t.scrollUntilVisible(find.text('Kết thúc lượt luyện'), 150,
          scrollable: find.byType(Scrollable).first);
      await tap(t, 'Kết thúc lượt luyện');
      expect(find.text(lesson.title), findsOneWidget);

      expect(t.takeException(), isNull);
    });
    testWidgets('Writing Task 1 missing chart is preview only at $width',
        (t) async {
      final chart =
          WritingMockData.prompts.firstWhere((p) => p.id == 'task1_001');
      await mount(t, WritingHubScreen(loadPrompts: () async => [chart]));
      await tap(t, 'Luyện Viết IELTS');
      await t.pumpAndSettle();
      await tap(t, 'Xem trước');
      expect(find.text(chart.promptText), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(chart.sampleEssayBand8), findsNothing);
      await capture(t, '14-preview');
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
          WritingHubScreen(
              loadPrompts: () async => [WritingMockData.prompts.first]));
      await tap(t, 'Luyện Viết IELTS');
      await t.pumpAndSettle();
      await tap(t, 'Vào viết bài');
      expect(find.textContaining('Chấm chữa bằng AI hiện chưa khả dụng'),
          findsOneWidget);
      await capture(t, '12-essay');
      await tap(t, 'Đính kèm tài liệu');
      expect(find.text('Word / PDF / TXT'), findsOneWidget);
      expect(find.text('Chụp ảnh'), findsNothing);
      await tap(t, 'Đính kèm tài liệu');
      final field = find.byType(TextField);
      final submit = find.widgetWithText(ElevatedButton, 'Nộp bài');
      await t.enterText(field, '   ');
      await t.pump();
      expect(t.widget<ElevatedButton>(submit).onPressed, isNull);
      const draft =
          'Affordable public transport can reduce traffic in cities. Frequent buses give commuters a practical alternative to driving.';
      await t.enterText(field, draft);
      await t.pumpAndSettle();
      await t.ensureVisible(submit);
      await t.pumpAndSettle();
      await capture(t, '13-essay-input');
      await tap(t, 'Nộp bài');
      expect(find.text('Xem lại bài viết'), findsOneWidget);
      expect(find.textContaining('Chấm chữa bằng AI hiện chưa khả dụng'),
          findsWidgets);
      await capture(t, '14-essay-review');
      await tap(t, 'Sửa bài');
      await t.pumpAndSettle();
      expect(find.text('Nhận góp ý AI'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await capture(t, '13-draft');
      await tap(t, 'Viết tiếp');
      expect(t.widget<TextField>(field).controller!.text, draft);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Rời bài');
      await tap(t, 'Vào viết bài');
      expect(t.widget<TextField>(field).controller!.text, draft);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Rời bài');
      UserScope.instance.selectForTesting('another-writer');
      await tap(t, 'Vào viết bài');
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
    });
  }
}
