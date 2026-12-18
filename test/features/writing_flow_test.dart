import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_topics_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';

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
      await t.pumpAndSettle();
    }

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
      expect(
          t
              .widget<ElevatedButton>(
                  find.widgetWithText(ElevatedButton, 'NỘP (ENTER)'))
              .onPressed,
          isNull);
      await t.enterText(field, '   ');
      await t.pump();
      await tap(t, 'NỘP (ENTER)');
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
      await tap(t, 'NỘP (ENTER)');
      expect(find.textContaining('khớp bản dịch'), findsOneWidget);
      await capture(t, '08-match');
      await t.enterText(field, 'Edited');
      await t.pump();
      expect(find.byType(SelectableText), findsNothing);
      await tap(t, 'Câu sau');
      expect(find.text(lesson.sentences[1].vi), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await capture(t, '09-next');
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
          WritingTestsListScreen(
              loadPrompts: () async => [WritingMockData.prompts.first]));
      await t.pumpAndSettle();
      await tap(t, 'Vào viết bài');
      expect(find.textContaining('Chấm chữa bằng AI hiện chưa khả dụng'),
          findsOneWidget);
      await capture(t, '12-essay');
      final field = find.byType(TextField);
      await t.enterText(field, 'City traffic ' * 26);
      await t.pumpAndSettle();
      expect(find.text('Nhận góp ý AI'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await capture(t, '13-draft');
      await tap(t, 'Viết tiếp');
      expect(t.widget<TextField>(field).controller!.text, 'City traffic ' * 26);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Rời bài');
      expect(find.text('Vào viết bài'), findsOneWidget);
    });
  }
}
