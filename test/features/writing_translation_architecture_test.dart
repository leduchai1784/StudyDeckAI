import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_practice_screen.dart';

import 'writing_translation_fixture.dart';

const owner = 'translation-architecture-fixture';

void main() {
  useWritingTranslationFixture();
  setUpAll(() async {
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(owner);
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> submit(WidgetTester t, String answer) async {
    final field = find.byType(TextField);
    await t.enterText(field, answer);
    await t.pumpAndSettle();
    await tap(t, find.widgetWithIcon(IconButton, Icons.send_rounded));
  }

  for (final width in [320.0, 390.0]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Five actual translation steps, paragraph and privacy $width $mode',
          (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 844);
        addTearDown(t.view.reset);
        final shot = GlobalKey();
        final repo = WritingTranslationRepository(useCloud: false);
        final lessons = await repo.getExercisesByStep(3);
        // Load actual source outside the widget clock. Future reads use the
        // same explicit repository and do not substitute production content.
        final lesson = lessons.first;
        await t.pumpWidget(RepaintBoundary(
          key: shot,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
              child: child!,
            ),
            home: WritingTranslationHubScreen(repository: repo),
          ),
        ));
        await t.pumpAndSettle();

        Future<void> capture(String name) async {
          final dir = Platform.environment['WRITING_TRANSLATION_UI_CAPTURE_DIR'];
          if (dir == null) return;
          await t.runAsync(() async {
            final layer =
                shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await layer.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(dir).create(recursive: true);
            await File('$dir/${width.toInt()}-${mode.name}-$name.png')
                .writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }

        expect(find.text('51 chủ đề · 1713 mục dịch'), findsOneWidget);
        for (final meta in WritingTranslationStepMeta.allSteps) {
          expect(find.text(meta.title), findsOneWidget);
        }
        expect(find.text('15 chủ đề · 525 đoạn'), findsOneWidget);
        expect(find.text('3 chủ đề · 70 đoạn'), findsOneWidget);
        await capture('hub');
        await tap(t, find.text(WritingTranslationStepMeta.allSteps[2].title));
        expect(find.text('15/15 chủ đề'), findsOneWidget);
        await t.enterText(find.byType(TextField), 'zzzzzz');
        await t.pumpAndSettle();
        expect(find.text('0/15 chủ đề'), findsOneWidget);
        expect(find.text('Không tìm thấy chủ đề phù hợp.'), findsOneWidget);
        await tap(t, find.byTooltip('Xóa tìm kiếm'));
        expect(find.text(lesson.title), findsOneWidget);
        await capture('topics');
        await tap(t, find.text(lesson.title));

        final progress = find.byKey(
            const ValueKey('writing-translation-attempt-progress'));
        double? ratio() => t.widget<LinearProgressIndicator>(progress).value;
        expect(ratio(), 0);
        final field = find.byType(TextField);
        expect(t.widget<TextField>(field).minLines, 4);
        expect(t.widget<TextField>(field).textInputAction,
            TextInputAction.newline);
        expect(find.byKey(const ValueKey('writing-hint-word-0')), findsNothing);
        await capture('paragraph');
        await tap(t, find.text('Gợi ý từ'));
        expect(find.byKey(const ValueKey('writing-hint-word-0')), findsOneWidget);
        await tap(t, find.text('Thu gọn gợi ý'));
        expect(find.byKey(const ValueKey('writing-hint-word-0')), findsNothing);
        await submit(t, 'My own alternative.');
        expect(find.textContaining('Đối chiếu'), findsOneWidget);
        expect(ratio(), closeTo(1 / lesson.sentences.length, 0.0001));
        expect(await repo.getCompletedSentenceIndices(lesson.exerciseId), isEmpty);
        await capture('comparison');
        final total = lesson.sentences.length;
        await tap(t, find.text('1/$total'));
        await tap(t, find.byKey(ValueKey('writing-sentence-jump-${total - 1}')));
        expect(ratio(), closeTo(1 / total, 0.0001));
        await submit(t, lesson.sentences.last.answer);
        expect(find.text('Đã lưu khớp mẫu'), findsOneWidget);
        expect(await repo.getCompletedSentenceIndices(lesson.exerciseId),
            {total - 1});
        await tap(t, find.text('Tổng kết'));
        expect(find.text('Đã trả lời 2/$total đoạn'), findsOneWidget);
        expect(find.text('1/2 bản dịch khớp mẫu'), findsOneWidget);
        await capture('summary');
        expect(t.takeException(), isNull);
        UserScope.instance.selectForTesting('other-owner');
        await t.pumpAndSettle();
        expect(find.text('Phiên học đã kết thúc vì tài khoản thay đổi.'),
            findsOneWidget);
        expect(find.text('My own alternative.'), findsNothing);
        expect(find.text('1/2 bản dịch khớp mẫu'), findsNothing);
        await t.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Exact reference keeps apostrophe and missing reference is neutral',
      (t) async {
    final exercise = WritingTranslationExercise.fromJson({
      'exercise_id': 'buoc1-normalize',
      'title': 'Reference comparison',
      'sentences': [
        {'vi': 'Tôi không thể đi.', 'answer': "I can't go."},
        {'vi': 'Câu thiếu mẫu.', 'answer': ''},
      ],
    });
    await t.pumpWidget(MaterialApp(
        home: WritingTranslationPracticeScreen(exercise: exercise)));
    await t.pumpAndSettle();
    await submit(t, 'I cant go.');
    expect(find.textContaining('Đối chiếu'), findsOneWidget);
    expect(find.text('Đã lưu khớp mẫu'), findsNothing);
    await tap(t, find.text('Làm lại'));
    await submit(t, 'I can’t go!');
    expect(find.textContaining('khớp bản dịch'), findsOneWidget);
    expect(find.text('Đã lưu khớp mẫu'), findsOneWidget);
    await tap(t, find.text('Câu sau'));
    await submit(t, 'My translation.');
    expect(find.textContaining('Chưa có bản dịch tham khảo.'), findsWidgets);
    expect(find.text('Đã lưu khớp mẫu'), findsNothing);
    await tap(t, find.text('Tổng kết'));
    expect(find.text('1/1 bản dịch khớp mẫu'), findsOneWidget);
    expect(find.text('Đã trả lời 2/2 câu'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Guest compares real reference without false retry or saved progress',
      (t) async {
    UserScope.instance.selectForTesting(null);
    final exercise = WritingTranslationExercise.fromJson({
      'exercise_id': 'buoc1-guest',
      'title': 'Guest practice',
      'sentences': [
        {'vi': 'Tôi học.', 'answer': 'I study.'},
      ],
    });
    await t.pumpWidget(MaterialApp(
        home: WritingTranslationPracticeScreen(exercise: exercise)));
    await t.pumpAndSettle();
    await submit(t, 'I study!');
    expect(find.textContaining('khớp bản dịch'), findsOneWidget);
    expect(find.text('Đã lưu khớp mẫu'), findsNothing);
    expect(find.text('Thử lưu lại'), findsNothing);
    expect(find.text('Không lưu tiến độ ở chế độ khách'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await tap(t, find.text('Tổng kết'));
    expect(find.text('1/1 bản dịch khớp mẫu'), findsOneWidget);
    expect(find.text('Kết quả chỉ giữ trong lượt luyện.'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('Malformed progress cannot be silently replaced by a new match', () async {
    final key = 'user:$owner:private:v1';
    final value = jsonEncode({
      'schemaVersion': 1,
      'ownerId': owner,
      'values': <String, Object>{
        'writing_trans_progress_buoc1-malformed': ['not-an-index'],
      },
    });
    SharedPreferences.setMockInitialValues({key: value});
    final repo = WritingTranslationRepository(useCloud: false);
    await expectLater(repo.getCompletedSentenceIndices(
        'buoc1-malformed', strict: true), throwsFormatException);
    await expectLater(repo.markSentenceCompleted('buoc1-malformed', 0),
        throwsFormatException);
    expect((await SharedPreferences.getInstance()).getString(key), value);
  });
}
