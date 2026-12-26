import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_practice_questions.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';

EduWord word(int id, String title, String meaning) => EduWord(
      id: id,
      title: title,
      viword: meaning,
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'IELTS',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ielts-vocab');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  final words = [
    word(1, 'wetland', 'đất ngập nước'),
    word(2, 'drought', 'hạn hán'),
  ];

  test(
    'overlapping definitions and missing definitions never become distractors',
    () {
      final questions = buildIeltsPracticeQuestions([
        word(1, 'wetland', 'đất ngập nước; đầm lầy'),
        word(2, 'marsh', 'đầm lầy'),
        word(3, 'drought', 'hạn hán'),
        word(4, 'unused', ''),
      ], random: Random(4));
      expect(questions, hasLength(3));
      expect(
        questions.singleWhere((q) => q.word.id == 1).options,
        unorderedEquals(['đất ngập nước; đầm lầy', 'hạn hán']),
      );
      expect(buildIeltsPracticeQuestions([words.first]), isEmpty);
    },
  );

  for (final width in [320.0, 390.0]) {
    for (final firstCorrect in [true, false]) {
      testWidgets('IELTS locks submitted choice before rebuild at $width '
          '(correct=$firstCorrect)', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final questions = buildIeltsPracticeQuestions(words, random: Random(17));
        final first = questions.first;
        final second = questions.last;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: IeltsVocabularyPracticeScreen(
            deckTitle: 'Môi trường',
            deckId: 'environment-topic',
            words: words,
            random: Random(17),
          ),
        ));
        await tester.pumpAndSettle();
        final selectedIndex =
            firstCorrect ? first.correctIndex : 1 - first.correctIndex;
        final selected = find.text(first.options[selectedIndex]);
        final late = find.text(first.options[1 - selectedIndex]);
        final submit = find.text('Nộp đáp án');
        await tester.tap(selected);
        await tester.pumpAndSettle();
        expect(submit.hitTestable(), findsOneWidget);
        expect(late.hitTestable(), findsOneWidget);
        // Two real pointer taps before the next frame: the old option
        // callback must not change the already-checked answer.
        await tester.tap(submit);
        await tester.tap(late);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.cancel_outlined),
            firstCorrect ? findsNothing : findsOneWidget);
        expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
        await tester.tap(find.text('Tiếp tục'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(second.options[second.correctIndex]));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nộp đáp án'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tổng kết'));
        await tester.pumpAndSettle();
        expect(find.text('Đúng ${firstCorrect ? 2 : 1} / 2'), findsOneWidget);
        final saved = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(
                VocabularyPracticeKind.ielts));
        expect(saved!.single.correct, firstCorrect ? 2 : 1);
        expect(saved.single.total, 2);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'no feedback before submit, locked review and wrong-only retry $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 700 : 844);
        addTearDown(tester.view.reset);
        final questions = buildIeltsPracticeQuestions(
          words,
          random: Random(17),
        );
        final first = questions.first;
        final second = questions.last;
        final played = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: IeltsVocabularyPracticeScreen(
              deckTitle: 'Môi trường',
              deckId: 'environment-topic',
              words: words,
              random: Random(17),
              playWord: (value) async {
                played.add(value);
                if (width == 320 && played.length == 1) {
                  throw StateError('Fixture playback unavailable');
                }
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String label) async {
          final finder = find.text(label);
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        final correct = first.options[first.correctIndex];
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Nộp đáp án'),
              )
              .onPressed,
          isNull,
        );
        await tap(correct);
        await tap(first.options[1 - first.correctIndex]);
        final beforeCheckBottom = tester
            .getBottomLeft(find.widgetWithText(FilledButton, 'Nộp đáp án'))
            .dy;
        expect(find.byIcon(Icons.check_circle_outline), findsNothing);
        expect(find.byIcon(Icons.cancel_outlined), findsNothing);
        await tap('Nộp đáp án');
        expect(find.text('Nộp đáp án'), findsNothing);
        expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
        expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
        final afterCheckBottom = tester
            .getBottomLeft(find.widgetWithText(FilledButton, 'Tiếp tục'))
            .dy;
        expect(afterCheckBottom, closeTo(beforeCheckBottom, 1));
        expect(find.text('Tiếp tục').hitTestable(), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          .5,
        );
        await tap('Tiếp tục');
        await tap(second.options[second.correctIndex]);
        await tap('Nộp đáp án');
        expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
        await tap('Tổng kết');
        expect(find.text('Đúng 1 / 2'), findsOneWidget);
        expect(find.text('50% chính xác'), findsOneWidget);
        expect(find.text('Sai 1 câu'), findsOneWidget);
        expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'), findsOneWidget);
        final audio =
            find.byKey(ValueKey('ielts-review-audio-${first.word.id}'));
        await tester.ensureVisible(audio);
        await tester.pumpAndSettle();
        expect(audio.hitTestable(), findsOneWidget);
        expect(find.text(first.word.title), findsOneWidget);
        expect(find.text(correct), findsOneWidget);
        expect(find.text(second.word.title), findsNothing);
        await tester.tap(audio);
        await tester.pumpAndSettle();
        expect(played, [first.word.title]);
        if (width == 320) {
          expect(find.text('Chưa phát được âm thanh. Vui lòng thử lại.'),
              findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          await tester.ensureVisible(audio);
          await tester.pumpAndSettle();
          expect(audio.hitTestable(), findsOneWidget);
          await tester.tap(audio);
          await tester.pumpAndSettle();
          expect(played, [first.word.title, first.word.title]);
        }
        final original = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.ielts));
        expect(original!.single.deckId, 'environment-topic');
        expect(original.single.correct, 1);
        expect(original.single.total, 2);
        await tap('Ôn sai (1)');
        expect(find.text('Câu 1 / 1'), findsOneWidget);
        expect(find.text(first.word.title), findsOneWidget);
        expect(find.text(second.word.title), findsNothing);
        expect(find.textContaining('Đáp án:'), findsNothing);
        await tap(correct);
        await tap('Nộp đáp án');
        await tap('Tổng kết');
        expect(find.text('Đúng 1 / 1'), findsOneWidget);
        expect(find.text('100% chính xác'), findsOneWidget);
        expect(find.text('Sai 0 câu'), findsOneWidget);
        expect(find.text('Lượt đầu: 1 / 2'), findsOneWidget);
        final afterRetry = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.ielts));
        expect(afterRetry!.single.attemptId, original.single.attemptId);
        expect(afterRetry.single.correct, 1);

        // Học lại reuses the original questions, but remains a review.
        await tap('Học lại');
        expect(find.text('Câu 1 / 2'), findsOneWidget);
        expect(find.text(first.word.title), findsOneWidget);
        await tap(first.options[first.correctIndex]);
        await tap('Nộp đáp án');
        await tap('Tiếp tục');
        expect(find.text(second.word.title), findsOneWidget);
        await tap(second.options[second.correctIndex]);
        await tap('Nộp đáp án');
        await tap('Tổng kết');
        expect(find.text('Đúng 2 / 2'), findsOneWidget);
        expect(find.text('Lượt đầu: 1 / 2'), findsOneWidget);
        final afterAll = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.ielts));
        expect(afterAll!.single.toJson(), original.single.toJson());
        UserScope.instance.selectForTesting('other-learner');
        await tester.pumpAndSettle();
        expect(find.text('Phiên luyện đã kết thúc vì tài khoản thay đổi.'), findsOneWidget);
        expect(find.text('Lượt đầu: 1 / 2'), findsNothing);
        expect(find.textContaining('Ôn sai'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
