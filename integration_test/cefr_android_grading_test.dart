import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_practice_questions.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_practice_source.dart';

/// Static, synthetic catalog-shaped assessment corpus for software QA only.
/// The labels identify the six CEFR deck routes, not language-level evidence.
/// No production account/catalog calls or grade claims.
const _glosses = <String, List<(String, String)>>{
  'A1': [('house', 'ngôi nhà'), ('apple', 'quả táo'), ('book', 'quyển sách'),
    ('swim', 'bơi'), ('blue', 'xanh dương')],
  'A2': [('borrow', 'mượn'), ('journey', 'chuyến đi'), ('repair', 'sửa chữa'),
    ('quiet', 'yên tĩnh'), ('umbrella', 'cái ô')],
  'B1': [('achieve', 'đạt được'), ('convenient', 'thuận tiện'),
    ('evidence', 'bằng chứng'), ('improve', 'cải thiện'),
    ('responsible', 'có trách nhiệm')],
  'B2': [('assess', 'đánh giá'), ('commitment', 'sự cam kết'),
    ('efficient', 'hiệu quả'), ('maintain', 'duy trì'), ('reliable', 'đáng tin cậy')],
  'C1': [('allocate', 'phân bổ'), ('coherent', 'mạch lạc'),
    ('credible', 'đáng tin'), ('mitigate', 'giảm nhẹ'), ('substantial', 'đáng kể')],
  'C2': [('ambiguous', 'mơ hồ'), ('discrepancy', 'sự sai lệch'),
    ('exacerbate', 'làm trầm trọng'), ('meticulous', 'tỉ mỉ'),
    ('nuance', 'sắc thái')],
};
const _expectedCorrect = {'A1': 5, 'A2': 4, 'B1': 3, 'B2': 2, 'C1': 1, 'C2': 0};

String _capitalized(String text) =>
    text.substring(0, 1).toUpperCase() + text.substring(1);

typedef _Fixture = ({List<EduWord> words, VocabularyPracticeSourceBinding source,
    Map<int, String> oracle, int seed});

_Fixture _fixture(String level, int index) {
  final rows = _glosses[level]!;
  final words = [
    for (var i = 0; i < rows.length; i++)
      EduWord(id: (index + 1) * 100 + i + 1, title: rows[i].$1,
        viword: rows[i].$2, description: '', videscription: '',
        transcription: '', example: '', level: level),
  ];
  final payload = {
    'id': 'CEFR_$level',
    'title': 'CEFR $level',
    'catalog_collection': 'cefr',
    'catalog_course_id': 'android-fixture-cefr-course',
    'catalog_lesson_id': 'android-fixture-cefr-$level',
    'catalog_release_fingerprint': sha256.convert(
        utf8.encode(jsonEncode(['android-cefr-fixture-v1', level,
          for (final row in rows) [row.$1, row.$2]]))
    ).toString(),
    'catalog_preview': false,
    'review_status': 'approved',
    'words': [for (final word in words) {...word.toJson(), 'review_status': 'approved'}],
  };
  return (words: words, source: VocabularyPracticeSourceBinding.fromTopic(payload)!,
      oracle: {for (var i = 0; i < words.length; i++) words[i].id: rows[i].$2},
      seed: 42 + index);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android native CEFR grading evaluates 30 actual choices and receipts',
      (tester) async {
    expect(kIsWeb, isFalse);
    expect(Platform.isAndroid, isTrue,
        reason: 'This evaluation must not run on Web or a host fixture.');
    final scope = UserScope.instance;
    expect(scope.owner, isNull, reason: 'Fresh isolated Android test owner only.');
    scope.selectForTesting('cefr-android-fixture-${DateTime.now().microsecondsSinceEpoch}');
    final lease = scope.capture();
    final storage = UserScopedStorage();
    final repository = VocabularyPracticeScoreRepository();
    addTearDown(() async {
      if (lease.isCurrent) {
        await storage.run(() async => (await storage.open())
            .remove('vocabulary-meaning-score-receipts:cefr:v1'));
        scope.selectForTesting(null);
      }
    });
    expect(await repository.readHistory(VocabularyPracticeKind.cefr), isEmpty);
    final fixtures = [for (final entry in _glosses.keys.indexed)
      _fixture(entry.$2, entry.$1)];
    final levels = _glosses.keys.toList();
    final records = <Map<String, Object>>[];
    var interactionMatches = 0;
    var predictedCorrect = 0;
    var observedCorrect = 0;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Builder(builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Android QA · CEFR')),
        body: ListView(children: [
          for (var i = 0; i < levels.length; i++)
            TextButton(
              key: ValueKey('native-round-${levels[i]}'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => CefrVocabularyPracticeScreen(
                  deckTitle: 'CEFR ${levels[i]}', deckId: levels[i],
                  words: fixtures[i].words,
                  sourceBinding: fixtures[i].source,
                  sourceLease: lease, random: Random(fixtures[i].seed),
                )),
              ),
              child: Text('Bộ thẻ ${levels[i]}'),
            ),
        ]),
      )),
    ));
    await tester.pumpAndSettle();

    for (var round = 0; round < levels.length; round++) {
      final level = levels[round], data = fixtures[round];
      final expected = _expectedCorrect[level]!;
      final questions = buildCefrPracticeQuestions(data.words, random: Random(data.seed));
      expect(questions.length, 5);
      expect(questions.map((q) => q.word.id).toSet(), data.oracle.keys.toSet());
      await tester.tap(find.byKey(ValueKey('native-round-$level')));
      await tester.pumpAndSettle();
      var matched = 0;
      var correctFeedback = 0;
      for (var i = 0; i < questions.length; i++) {
        final question = questions[i];
        final expectedGloss = data.oracle[question.word.id]!;
        final shouldBeCorrect = i < expected;
        // Independent oracle: the predeclared gloss, not correctIndex or
        // the scoring widget. Confirm actual rendered query and choices.
        expect(find.text('Câu ${i + 1}/5'), findsOneWidget);
        expect(find.text(_capitalized(question.word.title)), findsOneWidget);
        final expectedIndex = question.options.indexOf(expectedGloss);
        expect(expectedIndex, greaterThanOrEqualTo(0));
        final selectedIndex = shouldBeCorrect ? expectedIndex
            : question.options.indexWhere((value) => value != expectedGloss);
        expect(selectedIndex, greaterThanOrEqualTo(0));
        final button = find.byKey(ValueKey('cefr-option-$selectedIndex'));
        await tester.ensureVisible(button);
        final actual = tester.widget<OutlinedButton>(button);
        expect((actual.child as Text).data,
            '${String.fromCharCode(65 + selectedIndex)}.  ${_capitalized(question.options[selectedIndex])}');
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kiểm tra'));
        await tester.pumpAndSettle();
        if (find.text('Chính xác!').evaluate().isNotEmpty) ++correctFeedback;
        expect(find.text(shouldBeCorrect ? 'Chính xác!' : 'Chưa đúng'), findsOneWidget);
        expect(find.text(shouldBeCorrect ? 'Chưa đúng' : 'Chính xác!'), findsNothing);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
        ++matched;
        await tester.tap(find.text(i == 4 ? 'Xem kết quả' : 'Tiếp tục'));
        await tester.pumpAndSettle();
      }
      expect(find.text('$expected/5 câu đúng'), findsOneWidget);
      expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'), findsOneWidget);
      final stored = await repository.readHistory(VocabularyPracticeKind.cefr);
      expect(stored.length, round + 1);
      final receipt = stored.singleWhere((entry) => entry.deckId == level);
      expect(receipt.correct, expected);
      expect(receipt.total, 5);
      expect(receipt.hasExactSource, isTrue);
      expect(receipt.sourceBinding!.sameSource(data.source), isTrue);
      expect(receipt.questionWordIds, questions.map((q) => q.word.id).toList());
      await tester.tap(find.text('Về bộ thẻ'));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('native-round-$level')), findsOneWidget);
      expect(tester.takeException(), isNull);
      final row = <String, Object>{
        'levelRoute': level, 'answered': 5, 'oracleCorrect': expected,
        'observedCorrectFeedback': correctFeedback, 'observedReceiptCorrect': receipt.correct,
        'classificationMatches': matched, 'receiptSourceMatch': true,
        'backRoutePassed': true,
      };
      records.add(row);
      interactionMatches += matched;
      predictedCorrect += expected;
      observedCorrect += correctFeedback;
      debugPrintSynchronously('CEFR_ANDROID_ROUND ${jsonEncode(row)}');
    }
    expect(interactionMatches, 30);
    expect(predictedCorrect, 15);
    expect(observedCorrect, 15);
    expect((await repository.readHistory(VocabularyPracticeKind.cefr)).length, 6);
    final report = <String, Object>{
      'environment': 'Android integration emulator',
      'platform': Platform.operatingSystem,
      'dataset': 'synthetic catalog-shaped fixture; software grading only',
      'rounds': records,
      'questionsChecked': 30,
      'expectedCorrectChoices': predictedCorrect,
      'observedCorrectFeedback': observedCorrect,
      'classificationMatches': interactionMatches,
      'scoreReceiptRouteChecks': 6,
      'learnerProficiencyMeasurement': false,
      'productionAccountUsed': false,
    };
    debugPrintSynchronously('CEFR_ANDROID_SUMMARY ${jsonEncode(report)}');
    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: const Timeout(Duration(minutes: 5)));
}
