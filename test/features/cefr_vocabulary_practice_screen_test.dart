import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_practice_questions.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';

EduWord word(int id, String title, String gloss, {String example = ''}) =>
    EduWord(
      id: id,
      title: title,
      viword: gloss,
      description: '',
      videscription: '',
      transcription: '',
      example: example,
      level: 'A1',
    );

final words = [
  word(1, 'house', 'ngôi nhà', example: 'This is my house.'),
  word(2, 'apple', 'quả táo'),
  word(3, 'book', 'quyển sách'),
  word(4, 'swim', 'bơi'),
  word(5, 'blue', 'xanh dương'),
  word(6, 'green', 'xanh lá'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('cefr-vocab');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  test('caps at five questions and uses distinct existing glosses', () {
    final data = [
      ...words,
      word(7, 'residence', '  NGÔI    NHÀ  '),
      word(8, 'home', 'nhà; ngôi nhà'),
      word(9, 'blank', ''),
      word(10, 'house', 'căn nhà'),
    ];
    final questions = buildCefrPracticeQuestions(data, random: Random(3));
    expect(questions, hasLength(5));
    final meanings = data.map((item) => item.viword.trim()).toSet();
    for (final question in questions) {
      expect(question.options.length, inInclusiveRange(2, 4));
      expect(question.options, everyElement(isIn(meanings)));
      expect(
        question.options[question.correctIndex],
        question.word.viword.trim(),
      );
      final glossParts = question.options
          .expand((label) => label.split(RegExp(r'[;,/]')))
          .map(
            (part) => part.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '),
          )
          .toList();
      expect(glossParts.toSet(), hasLength(glossParts.length));
    }
  });

  test('does not fabricate choices when only one gloss is available', () {
    expect(
      buildCefrPracticeQuestions([
        word(1, 'home', 'nhà'),
        word(2, 'house', ' NHÀ '),
        word(3, 'land', ''),
      ]),
      isEmpty,
    );
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'select, check, retry missed and return to deck at ${width.toInt()}',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final questions = buildCefrPracticeQuestions(words, random: Random(3));
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CefrVocabularyPracticeScreen(
                        deckTitle: 'CEFR A1',
                        deckId: 'A1',
                        words: words,
                        random: Random(3),
                      ),
                    ),
                  ),
                  child: const Text('Bộ thẻ A1'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Bộ thẻ A1'));
        await tester.pumpAndSettle();
        expect(find.text('Câu 1/5'), findsOneWidget);
        final check = find.text('Kiểm tra');
        final initial = find.ancestor(
          of: check,
          matching: find.byType(FilledButton),
        );
        expect(tester.widget<FilledButton>(initial).onPressed, isNull);

        for (var i = 0; i < questions.length; i++) {
          final correct = questions[i].correctIndex;
          final index = i == 0
              ? (correct + 1) % questions[i].options.length
              : correct;
          final option = find.byKey(ValueKey('cefr-option-$index'));
          await tester.ensureVisible(option);
          final choice = tester.widget<OutlinedButton>(option);
          final label = questions[i].options[index];
          expect(
            (choice.child as Text).data,
            '${String.fromCharCode(65 + index)}.  ${label[0].toUpperCase()}${label.substring(1)}',
          );
          final before = choice.style!;
          await tester.tap(option);
          await tester.pumpAndSettle();
          final after = tester.widget<OutlinedButton>(option).style!;
          expect(
            after.backgroundColor!.resolve({}),
            before.backgroundColor!.resolve({}),
          );
          expect(after.side!.resolve({})!.width, 2);
          expect(find.text('Chưa đúng'), findsNothing);
          await tester.tap(find.text('Kiểm tra'));
          await tester.pumpAndSettle();
          expect(tester.widget<OutlinedButton>(option).onPressed, isNull);
          expect(
            find.text(i == 0 ? 'Chưa đúng' : 'Chính xác!'),
            findsOneWidget,
          );
          await tester.tap(find.text(i == 4 ? 'Xem kết quả' : 'Tiếp tục'));
          await tester.pumpAndSettle();
        }

        expect(find.text('4/5 câu đúng'), findsOneWidget);
        expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'), findsOneWidget);
        final initialScore = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.cefr));
        expect(initialScore!.single.deckId, 'A1');
        expect(initialScore.single.correct, 4);
        expect(initialScore.single.total, 5);
        expect(find.text('Làm lại từ đầu'), findsNothing);
        final missedGloss = questions.first.word.viword;
        final displayGloss = missedGloss[0].toUpperCase() + missedGloss.substring(1);
        expect(find.text(displayGloss), findsOneWidget);
        await tester.tap(find.text('Luyện lại từ sai'));
        await tester.pumpAndSettle();
        expect(find.text('Ôn lại · Câu 1/1'), findsOneWidget);
        final correct = find.byKey(
          ValueKey('cefr-option-${questions.first.correctIndex}'),
        );
        await tester.ensureVisible(correct);
        await tester.tap(correct);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kiểm tra'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem kết quả'));
        await tester.pumpAndSettle();
        expect(find.text('1/1 câu đúng'), findsOneWidget);
        expect(find.text('Lượt đầu: 4 / 5'), findsOneWidget);
        final afterRetry = await tester.runAsync(() =>
            VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.cefr));
        expect(afterRetry!.single.attemptId, initialScore.single.attemptId);
        expect(afterRetry.single.correct, 4);
        expect(find.text('Luyện lại từ sai'), findsNothing);
        expect(find.text('Làm lại từ đầu'), findsOneWidget);
        await tester.tap(find.text('Về bộ thẻ'));
        await tester.pumpAndSettle();
        expect(find.text('Bộ thẻ A1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'full restart and missed review retain the same first-round score at ${width.toInt()}',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final subset = words.take(3).toList();
        final questions =
            buildCefrPracticeQuestions(subset, random: Random(3));
        expect(questions, hasLength(3));
        await tester.pumpWidget(
          MaterialApp(
            home: CefrVocabularyPracticeScreen(
              deckTitle: 'CEFR A1',
              deckId: 'A1',
              words: subset,
              random: Random(3),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> answerRound(
          List<CefrPracticeQuestion> round, {
          Set<int> wrong = const {},
        }) async {
          for (var i = 0; i < round.length; i++) {
            final question = round[i];
            final index = wrong.contains(i)
                ? (question.correctIndex + 1) % question.options.length
                : question.correctIndex;
            final choice = find.byKey(ValueKey('cefr-option-$index'));
            await tester.ensureVisible(choice);
            await tester.tap(choice);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Kiểm tra'));
            await tester.pumpAndSettle();
            await tester.tap(find.text(
              i + 1 == round.length ? 'Xem kết quả' : 'Tiếp tục',
            ));
            await tester.pumpAndSettle();
          }
        }

        Future<List<VocabularyPracticeScore>> readHistory() async =>
            (await tester.runAsync(() => VocabularyPracticeScoreRepository()
                .readHistory(VocabularyPracticeKind.cefr)))!;

        await answerRound(questions);
        expect(find.text('3/3 câu đúng'), findsOneWidget);
        expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'), findsOneWidget);
        final original = (await readHistory()).single;
        expect((original.correct, original.total), (3, 3));

        // A restart on the same route is extra practice, not a new first round.
        final restart = find.text('Làm lại từ đầu');
        await tester.ensureVisible(restart);
        await tester.tap(restart);
        await tester.pumpAndSettle();
        await answerRound(questions, wrong: {0});
        expect(find.text('2/3 câu đúng'), findsOneWidget);
        final restartFirstRoundLabel =
            find.text('Lượt đầu: 3 / 3').evaluate().isNotEmpty;

        // Reviewing that missed word must still describe the very first round,
        // not the full restart's score or the later one-question result.
        await tester.tap(find.text('Luyện lại từ sai'));
        await tester.pumpAndSettle();
        await answerRound([questions.first]);
        expect(find.text('1/1 câu đúng'), findsOneWidget);
        expect(find.text('Lượt đầu: 3 / 3'), findsOneWidget);
        expect(find.text('Lượt đầu: 2 / 3'), findsNothing);
        expect(restartFirstRoundLabel, isTrue);
        final stored = (await readHistory()).single;
        expect(stored.toJson(), original.toJson());

        await tester.ensureVisible(restart);
        await tester.tap(restart);
        await tester.pumpAndSettle();
        await answerRound(questions);
        expect(find.text('3/3 câu đúng'), findsOneWidget);
        expect(find.text('Lượt đầu: 3 / 3'), findsOneWidget);
        expect((await readHistory()).single.toJson(), original.toJson());
        expect(tester.takeException(), isNull);
      },
    );
  }
}
