import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_practice_questions.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_practice_questions.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_practice_source.dart';

class _ReceiptStore extends InMemorySharedPreferencesStore {
  _ReceiptStore(this.failures) : super.empty();
  int failures;
  final attemptedIds = <String>[];
  int get receiptWrites => attemptedIds.length;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (value is String &&
        value.contains('vocabulary-meaning-score-receipts:')) {
      final envelope = jsonDecode(value) as Map<String, dynamic>;
      final values = envelope['values'] as Map<String, dynamic>;
      final receipt = values.entries.singleWhere((entry) =>
          entry.key.startsWith('vocabulary-meaning-score-receipts:'));
      attemptedIds.add((jsonDecode(receipt.value as String) as List)
          .single['attemptId'] as String);
      if (failures > 0) {
        failures--;
        return false;
      }
    }
    return super.setValue(type, key, value);
  }
}

EduWord _word(int id, String title, String gloss) => EduWord(
      id: id,
      title: title,
      viword: gloss,
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'A1',
    );
final _words = [_word(1, 'house', 'ngôi nhà'), _word(2, 'book', 'quyển sách')];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!const bool.fromEnvironment('CAPTURE_VOCAB_RECEIPT')) return;
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('fixture-vocab-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final kind in VocabularyPracticeKind.values) {
      testWidgets('$kind exact sample receipt at $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final cefr = kind == VocabularyPracticeKind.cefr;
        final deck = cefr ? 'A1' : 'fixture-deck';
        final binding = VocabularyPracticeSourceBinding.fromTopic({
          'id': deck,
          'catalog_collection': cefr ? 'cefr' : 'ieltsLegacy',
          'catalog_course_id': 'fixture-course',
          'catalog_lesson_id': 'fixture-topic',
          'catalog_release_fingerprint': 'a' * 64,
          'words': _words.map((word) => word.toJson()).toList(),
        })!;
        final lease = UserScope.instance.capture();
        final qs = cefr
            ? buildCefrPracticeQuestions(_words, random: Random(17))
                .map((q) => (q.word.id, q.options, q.correctIndex)).toList()
            : buildIeltsPracticeQuestions(_words, random: Random(17))
                .map((q) => (q.word.id, q.options, q.correctIndex)).toList();
        await tester.pumpWidget(MaterialApp(
          theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: cefr
              ? CefrVocabularyPracticeScreen(
                  deckTitle: 'Fixture', deckId: deck, words: _words,
                  sourceBinding: binding, sourceLease: lease, random: Random(17))
              : IeltsVocabularyPracticeScreen(
                  deckTitle: 'Fixture', deckId: deck, words: _words,
                  sourceBinding: binding, sourceLease: lease, random: Random(17)),
        ));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }
        for (var i = 0; i < qs.length; i++) {
          final (_, options, correct) = qs[i];
          final choice = i == 0 ? 1 - correct : correct;
          await tap(cefr
              ? find.byKey(ValueKey('cefr-option-$choice'))
              : find.text(options[choice]));
          await tap(find.text(cefr ? 'Kiểm tra' : 'Nộp đáp án'));
          await tap(find.text(i == 0
              ? 'Tiếp tục' : cefr ? 'Xem kết quả' : 'Tổng kết'));
        }
        final history = await tester.runAsync(
            () => VocabularyPracticeScoreRepository().readHistory(kind));
        final receipt = history!.single;
        expect(receipt.correct, 1);
        expect(receipt.total, 2);
        expect(receipt.sourceBinding!.sameSource(binding), isTrue);
        expect(receipt.questionWordIds, qs.map((q) => q.$1));
        expect(tester.takeException(), isNull);
      });
    }

    for (final kind in VocabularyPracticeKind.values) {
      for (final mode in [
        'button',
        'system',
        'same-frame',
        'unfinished',
        'account-switch',
        'discard',
        'repeat-stay',
        'stay-then-discard'
      ]) {
        testWidgets('$kind failed receipt survives $mode Back at $width', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          final platform = SharedPreferencesStorePlatform.instance;
          final repeatsDialog = mode == 'repeat-stay' ||
              mode == 'stay-then-discard';
          final store = _ReceiptStore(
              mode == 'system' || mode == 'discard' || repeatsDialog ? 2 : 1);
          SharedPreferencesStorePlatform.instance = store;
          addTearDown(() => SharedPreferencesStorePlatform.instance = platform);
          final cefr = kind == VocabularyPracticeKind.cefr;
          final boundary = GlobalKey();
          Future<void> capture() async {
            if (!const bool.fromEnvironment('CAPTURE_VOCAB_RECEIPT')) return;
            await tester.runAsync(() async {
              final picture = await (boundary.currentContext!
                      .findRenderObject()! as RenderRepaintBoundary)
                  .toImage();
              final bytes =
                  await picture.toByteData(format: ui.ImageByteFormat.png);
              await Directory('scratch').create(recursive: true);
              await File(
                      'scratch/vocab-${kind.name}-${width.toInt()}-receipt-retry.png')
                  .writeAsBytes(bytes!.buffer.asUint8List());
              picture.dispose();
            });
          }

          final qs = cefr
              ? buildCefrPracticeQuestions(
                  _words,
                  random: Random(17),
                ).map((q) => (q.options, q.correctIndex)).toList()
              : buildIeltsPracticeQuestions(
                  _words,
                  random: Random(17),
                ).map((q) => (q.options, q.correctIndex)).toList();
          expect(qs, hasLength(2));
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => RepaintBoundary(
                key: boundary,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler:
                          TextScaler.linear(mode == 'system' ? 1.3 : 1)),
                  child: child!,
                ),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => cefr
                            ? CefrVocabularyPracticeScreen(
                                deckTitle: 'Fixture',
                                deckId: 'fixture-deck',
                                words: _words,
                                random: Random(17),
                              )
                            : IeltsVocabularyPracticeScreen(
                                deckTitle: 'Fixture',
                                deckId: 'fixture-deck',
                                words: _words,
                                random: Random(17),
                              ),
                      ),
                    ),
                    child: const Text('Mở bộ thẻ'),
                  ),
                ),
              ),
            ),
          );
          Future<void> tap(Finder finder) async {
            await tester.ensureVisible(finder);
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }

          await tap(find.text('Mở bộ thẻ'));
          for (var i = 0; i < qs.length; i++) {
            final (options, correct) = qs[i];
            final choice = i == 0 ? 1 - correct : correct;
            await tap(
              cefr
                  ? find.byKey(ValueKey('cefr-option-$choice'))
                  : find.text(options[choice]),
            );
            await tap(find.text(cefr ? 'Kiểm tra' : 'Nộp đáp án'));
            if (i == qs.length - 1 && mode == 'unfinished') {
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              expect(find.text('Mở bộ thẻ'), findsOneWidget);
              expect(store.receiptWrites, 0);
              final history = await tester.runAsync(
                  () => VocabularyPracticeScoreRepository().readHistory(kind));
              expect(history, isEmpty);
              expect(tester.takeException(), isNull);
              return;
            }
            final advance = find.text(i == 0
                ? 'Tiếp tục'
                : cefr
                    ? 'Xem kết quả'
                    : 'Tổng kết');
            if (i == qs.length - 1 && mode == 'same-frame') {
              await tester.ensureVisible(advance);
              await tester.tap(advance);
              // Platform Back arrives before the summary has been rendered.
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            } else {
              await tap(advance);
            }
          }
          if (mode == 'account-switch') {
            expect(find.text('Chưa lưu được điểm lượt đầu.'), findsOneWidget);
            UserScope.instance.selectForTesting('fixture-other-owner');
            await tester.pumpAndSettle();
            expect(find.text('Phiên luyện đã kết thúc vì tài khoản thay đổi.'),
                findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.text('Mở bộ thẻ'), findsOneWidget);
            expect(store.receiptWrites, 1);
            final other = await tester.runAsync(
                () => VocabularyPracticeScoreRepository().readHistory(kind));
            expect(other, isEmpty);
            UserScope.instance.selectForTesting('fixture-vocab-owner');
            final old = await tester.runAsync(
                () => VocabularyPracticeScoreRepository().readHistory(kind));
            expect(old, isEmpty);
            expect(tester.takeException(), isNull);
            return;
          }
          // A same-frame Back may already have retried the failed write;
          // otherwise the original summary must still expose the retry.
          final immediate = await tester.runAsync(
            () => VocabularyPracticeScoreRepository().readHistory(kind),
          );
          if (mode == 'same-frame' && immediate!.isNotEmpty) {
            expect(store.receiptWrites, 2);
          } else {
            expect(find.text('Chưa lưu được điểm lượt đầu.'), findsOneWidget);
            expect(store.receiptWrites, 1);
            expect(immediate, isEmpty);
            if (mode == 'system' || mode == 'discard' || repeatsDialog) {
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              expect(find.text('Chưa lưu được điểm lượt đầu'), findsOneWidget);
              expect(
                  find.text(
                      'Nếu rời bài lúc này, điểm lượt đầu chưa lưu sẽ bị mất. Bạn có thể ở lại để thử lưu lại.'),
                  findsOneWidget);
              if (mode == 'system') await capture();
              if (mode == 'discard') {
                await tap(find.text('Rời bài'));
                expect(find.text('Mở bộ thẻ'), findsOneWidget);
                final history = await tester.runAsync(() =>
                    VocabularyPracticeScoreRepository().readHistory(kind));
                expect(history, isEmpty);
                expect(store.receiptWrites, 2);
                expect(store.attemptedIds.toSet(), hasLength(1));
                expect(tester.takeException(), isNull);
                return;
              }
              if (repeatsDialog) {
                final stay = tester.widget<TextButton>(
                    find.widgetWithText(TextButton, 'Ở lại')).onPressed!;
                final stale = mode == 'repeat-stay'
                    ? stay
                    : tester.widget<TextButton>(
                        find.widgetWithText(TextButton, 'Rời bài')).onPressed!;
                stay();
                stale();
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
              } else {
                await tap(find.text('Ở lại'));
              }
              expect(find.text('Thử lưu lại'), findsOneWidget,
                  reason: 'Staying must not pop the underlying practice page.');
              expect(store.receiptWrites, 2);
              await tap(find.text('Thử lưu lại'));
              expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'),
                  findsOneWidget);
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            } else {
              await tap(find.text(cefr ? 'Về bộ thẻ' : 'Về chủ đề'));
            }
          }
          expect(find.text('Mở bộ thẻ'), findsOneWidget);
          final history = await tester.runAsync(
            () => VocabularyPracticeScoreRepository().readHistory(kind),
          );
          expect(history!.single.correct, 1);
          expect(history.single.total, 2);
          expect(store.receiptWrites, mode == 'system' || repeatsDialog ? 3 : 2);
          expect(store.attemptedIds.toSet(), {history.single.attemptId});
          // Reopening without submitting again must not create another receipt.
          await tap(find.text('Mở bộ thẻ'));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final reopened = await tester.runAsync(
            () => VocabularyPracticeScoreRepository().readHistory(kind),
          );
          expect(reopened!.single.toJson(), history.single.toJson());
          expect(tester.takeException(), isNull);
        });
      }
    }
    testWidgets('CEFR check locks selected choice before rebuild at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final q = buildCefrPracticeQuestions(_words, random: Random(17)).first;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: CefrVocabularyPracticeScreen(
            deckTitle: 'Fixture',
            deckId: 'fixture-deck',
            words: _words,
            random: Random(17),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final correct = find.byKey(ValueKey('cefr-option-${q.correctIndex}'));
      final wrong = find.byKey(ValueKey('cefr-option-${1 - q.correctIndex}'));
      await tester.ensureVisible(wrong);
      await tester.tap(wrong);
      await tester.pumpAndSettle();
      expect(correct.hitTestable(), findsOneWidget);
      await tester.tap(find.text('Kiểm tra'));
      await tester.tap(correct);
      await tester.pumpAndSettle();
      expect(find.text('Chưa đúng'), findsOneWidget);
      expect(find.text('Chính xác!'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
