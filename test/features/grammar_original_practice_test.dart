import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_original_practice.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_original_practice_screen.dart';
import 'package:studydeck_ai/services/grammar_original_receipts.dart';
import 'package:studydeck_ai/services/grammar_remaining_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';

class _FailFirstGrammarWrite extends InMemorySharedPreferencesStore {
  _FailFirstGrammarWrite() : super.empty();
  final writes = <Object>[];

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key == 'flutter.user:grammar-pending:private:v1') {
      writes.add(value);
      if (writes.length == 1) return false;
    }
    return super.setValue(type, key, value);
  }
}

void main() {
  const captureKey = ValueKey('grammar-original-capture');
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('AUDIT_CAPTURE')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await Directory('/tmp/studydeck-grammar-original').create(recursive: true);
      await File('${dir.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));
  const lesson = 'grm_01_word_forms';
  const section = 'grm-word-forms_sub_1';

  test('original set covers exactly all remaining source sections independently', () {
    const manifest = GrammarOriginalPractice.lessonSections;
    const source = GrammarRemainingAssessmentService.sectionCounts;
    expect(manifest.keys.toSet(), source.keys.toSet());
    expect(manifest, hasLength(30));
    var sections = 0, individual = 0, mixed = 0;
    final authored = <String, String>{};
    for (final entry in manifest.entries) {
      expect(entry.value.toSet(), source[entry.key]!.keys.toSet());
      for (final sid in entry.value) {
        sections++;
        expect(GrammarOriginalPractice.labelFor(entry.key, sid), isNotEmpty);
        final items = GrammarOriginalPractice.questionsFor(entry.key, sid);
        expect(items.length, GrammarOriginalPractice.totalFor(entry.key, sid));
        expect(items.map((q) => q.id).toSet().length, items.length);
        if (items.length == 2) {
          individual++;
          for (final item in items) {
            expect(item.id.startsWith('studydeck-original-$sid-'), isTrue);
            expect(authored.containsKey(item.id), isFalse);
            authored[item.id] = item.questionText;
            expect(item.explanation.trim(), isNotEmpty);
            expect(item.options.toSet().length, 3);
            expect(item.hasAnswerKey, isTrue);
          }
        } else {
          mixed++;
          expect(GrammarOriginalPractice.labelFor(entry.key, sid), endsWith('Bài tập tổng hợp'));
          final expected = [
            for (final other in entry.value)
              if (other != sid)
                for (final q in GrammarOriginalPractice.questionsFor(
                    entry.key, other)) q.id,
          ];
          expect(items.map((q) => q.id), expected);
          expect(items.length, greaterThan(2));
        }
      }
    }
    expect(sections, 162);
    expect(individual, 139);
    expect(mixed, 23);
    expect(authored, hasLength(278));
    expect(authored.values.toSet(), hasLength(278));
    expect(GrammarOriginalPractice.questionsFor('grm_02_nouns', 'grm-nouns_sub_1'), isEmpty);
    expect(GrammarOriginalPractice.questionsFor('grm_06_tenses', section), isEmpty);
    final items = GrammarOriginalPractice.questionsFor(lesson, section);
    expect(items.first.options[items.first.correctIndex], 'accessible');
    expect(items.last.options[items.last.correctIndex], 'clearly');
  });

  test('every exact original section has a valid full/blank score receipt', () {
    for (final entry in GrammarOriginalPractice.lessonSections.entries) {
      for (final sid in entry.value) {
        final questions = GrammarOriginalPractice.questionsFor(entry.key, sid);
        final full = GrammarOriginalReceipt.fromAnswers(
          attemptId: GrammarOriginalReceipt.newAttemptId(),
          receivedAt: DateTime.utc(2026, 12, 28),
          lessonId: entry.key,
          sectionId: sid,
          answers: {
            for (var i = 0; i < questions.length; i++)
              i: questions[i].correctIndex,
          },
        );
        expect(full.correct, questions.length);
        expect(full.blank, 0);
        final blank = GrammarOriginalReceipt.fromAnswers(
          attemptId: GrammarOriginalReceipt.newAttemptId(),
          receivedAt: DateTime.utc(2026, 12, 28),
          lessonId: entry.key,
          sectionId: sid,
          answers: {},
        );
        expect(blank.correct, 0);
        expect(blank.wrong, 0);
        expect(blank.blank, questions.length);
        expect(GrammarOriginalReceipt.fromJson(full.toJson()).answers, full.answers);
        final tampered = full.toJson()..['contentFingerprint'] = 'invalid';
        expect(() => GrammarOriginalReceipt.fromJson(tampered), throwsFormatException);
      }
    }
  });

  test('original practice receipt replay is immutable and owner isolated', () async {
    final scope = UserScope.forTesting()..selectForTesting('gram-a');
    addTearDown(scope.dispose);
    final repository = GrammarOriginalReceipts(scope: scope);
    final id = GrammarOriginalReceipt.newAttemptId();
    GrammarOriginalReceipt make(Map<int,int> answers, int day,
        {String sid = section}) => GrammarOriginalReceipt.fromAnswers(
      attemptId: id, lessonId: lesson, sectionId: sid,
      receivedAt: DateTime.utc(2026, 12, day), answers: answers,
    );
    final first = make({0: 0}, 27);
    expect((first.correct, first.wrong, first.blank), (1, 0, 1));
    await repository.record(first);
    await repository.record(make({0: 0}, 28));
    expect((await repository.read()).single.receivedAt, first.receivedAt);
    await expectLater(repository.record(make({0: 1}, 28)), throwsFormatException);
    await expectLater(repository.record(make({0: 0}, 28,
        sid: 'grm-word-forms_sub_2')), throwsFormatException);
    expect(() => make({2: 0}, 28), throwsFormatException);
    scope.selectForTesting('gram-b');
    expect(await GrammarOriginalReceipts(scope: scope).read(), isEmpty);
    await expectLater(repository.record(first), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('gram-a');
    expect((await GrammarOriginalReceipts(scope: scope).read()).single.answers,
        first.answers);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('independent Grammar section scores/reviews at $width dark=$dark',
          (tester) async {
        final scope = UserScope.instance..selectForTesting('original-gram');
        addTearDown(() => scope.selectForTesting(null));
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        if (const bool.fromEnvironment('AUDIT_CAPTURE')) {
          await tester.runAsync(() async {
            final fonts = FontLoader('BeVietnamPro');
            for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
              fonts.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await fonts.load();
            final icons = FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
            await icons.load();
          });
        }
        final fixture = '${width.toInt()}-${dark ? "dark" : "light"}';
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: GrammarOriginalPracticeScreen(
            lessonId: lesson, sectionId: section,
            title: 'Noun ↔ Verb ↔ Adjective ↔ Adverb',
            lease: scope.capture(),
          ),
          builder: (_, child) => MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              textScaler: const TextScaler.linear(1.5),
            ),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
        ));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.pumpAndSettle();
          // Large text can put a built option below the fixed footer. Scroll
          // the active vertical list until the actual pointer can reach it.
          for (var attempt = 0;
              finder.hitTestable().evaluate().isEmpty && attempt < 12;
              attempt++) {
            if (find.byType(ListView).evaluate().isEmpty) break;
            await tester.drag(find.byType(ListView).last, const Offset(0, -120));
            await tester.pumpAndSettle();
          }
          expect(finder.hitTestable(), findsOneWidget);
          await tester.tap(finder.hitTestable());
          await tester.pumpAndSettle();
        }
        await tap(find.byKey(const ValueKey('grammar-original-answer-0-0')));
        await capture(tester, '$fixture-question');
        await tap(find.text('Câu tiếp'));
        await tap(find.text('Nộp bài'));
        expect(find.text('Còn 1 câu bỏ trống.'), findsOneWidget);
        await tap(find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);
        await capture(tester, '$fixture-result');
        expect((await GrammarOriginalReceipts().read()).single.blank, 1);
        expect(await GrammarScoreRepository().readHistory(), isEmpty);
        await tap(find.text('Ôn câu chưa đúng (1)'));
        expect(find.byKey(const ValueKey('grammar-original-review-1')), findsOneWidget);
        await capture(tester, '$fixture-review');
        await tap(find.text('Về tổng kết'));
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);
        scope.selectForTesting('other-grammar');
        await tester.pumpAndSettle();
        expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
        expect(await GrammarOriginalReceipts().read(), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      Future<void> openPractice(WidgetTester tester, UserScope scope) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (_, child) => MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              textScaler: const TextScaler.linear(1.5),
            ),
            child: child!,
          ),
          home: Builder(builder: (context) => Scaffold(
            body: Center(child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => GrammarOriginalPracticeScreen(
                  lessonId: lesson, sectionId: section, title: 'Word Forms',
                  lease: scope.capture(),
                ),
              )),
              child: const Text('Mở bài luyện'),
            )),
          )),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mở bài luyện'));
        await tester.pumpAndSettle();
      }

      Future<void> tap(WidgetTester tester, Finder finder) async {
        await tester.pumpAndSettle();
        for (var i = 0; finder.hitTestable().evaluate().isEmpty && i < 12; i++) {
          final lists = find.byType(ListView);
          if (lists.evaluate().isEmpty) break;
          await tester.drag(lists.last, const Offset(0, -110));
          await tester.pumpAndSettle();
        }
        expect(finder.hitTestable(), findsOneWidget);
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }

      Future<void> doubleDialogAction(WidgetTester tester, String label) async {
        final action = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, label),
        );
        expect(action, findsOneWidget);
        final callback = tester.widget<TextButton>(action).onPressed!;
        callback();
        callback();
        await tester.pumpAndSettle();
      }

      testWidgets('Grammar blank submit dialog resolves once at $width dark=$dark',
          (tester) async {
        final scope = UserScope.forTesting()..selectForTesting('grammar-dialog');
        addTearDown(scope.dispose);
        await openPractice(tester, scope);
        await tap(tester, find.byKey(const ValueKey('grammar-original-answer-0-0')));
        await tap(tester, find.text('Câu tiếp'));
        await tap(tester, find.text('Nộp bài'));
        expect(find.text('Còn 1 câu bỏ trống.'), findsOneWidget);
        await doubleDialogAction(tester, 'Làm tiếp');
        expect(find.text('Mở bài luyện'), findsNothing);
        expect(find.byKey(const ValueKey('grammar-original-question-1')), findsOneWidget);
        expect(await GrammarOriginalReceipts(scope: scope).read(), isEmpty);
        await tap(tester, find.text('Nộp bài'));
        await doubleDialogAction(tester, 'Nộp bài');
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);
        expect((await GrammarOriginalReceipts(scope: scope).read()).single.blank, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Grammar pending result survives cancel and retries receipt at $width dark=$dark',
          (tester) async {
        final scope = UserScope.forTesting()..selectForTesting('grammar-pending');
        addTearDown(scope.dispose);
        final original = SharedPreferencesStorePlatform.instance;
        final store = _FailFirstGrammarWrite();
        SharedPreferencesStorePlatform.instance = store;
        addTearDown(() => SharedPreferencesStorePlatform.instance = original);
        await openPractice(tester, scope);
        await tap(tester, find.byKey(const ValueKey('grammar-original-answer-0-0')));
        await tap(tester, find.text('Câu tiếp'));
        await tap(tester, find.text('Nộp bài'));
        await tap(tester, find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);
        expect(find.text('Chưa lưu được kết quả trên thiết bị.'), findsOneWidget);
        expect(store.writes, hasLength(1));
        expect(await GrammarOriginalReceipts(scope: scope).read(), isEmpty);

        await tap(tester, find.text('Luyện lại'));
        expect(find.text('Điểm chưa được lưu'), findsOneWidget);
        await doubleDialogAction(tester, 'Ở lại');
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);

        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('Điểm chưa được lưu'), findsOneWidget);
        await doubleDialogAction(tester, 'Ở lại');
        expect(find.text('Đúng 1/2 câu'), findsOneWidget);

        // After cancelling exits, explicit Retry writes the same receipt,
        // with the first attempt ID, timestamp and answers unmodified.
        expect(store.writes, hasLength(1));
        await tester.drag(find.byType(ListView).last, const Offset(0, 500));
        await tester.pumpAndSettle();
        await tap(tester, find.text('Thử lưu lại'));
        expect(find.text('Đã lưu kết quả trên thiết bị này.'), findsOneWidget);
        expect(store.writes, hasLength(2));
        expect(store.writes.last, store.writes.first);
        final retained = await GrammarOriginalReceipts(scope: scope).read();
        expect(retained, hasLength(1));
        expect((retained.single.correct, retained.single.blank), (1, 1));
        await tap(tester, find.text('Về bài học'));
        expect(find.text('Mở bài luyện'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('account change masks original Grammar submit dialog', (tester) async {
    final scope = UserScope.forTesting()..selectForTesting('a');
    addTearDown(scope.dispose);
    await tester.pumpWidget(MaterialApp(
      home: GrammarOriginalPracticeScreen(
        lessonId: lesson,
        sectionId: section,
        title: 'Word Forms',
        lease: scope.capture(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Câu tiếp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nộp bài'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 2 câu bỏ trống.'), findsOneWidget);
    scope.selectForTesting('b');
    await tester.pumpAndSettle();
    expect(find.text('Còn 2 câu bỏ trống.'), findsNothing);
    expect(find.text('Phiên học đã đổi tài khoản.'), findsOneWidget);
    expect(await GrammarOriginalReceipts(scope: scope).read(), isEmpty);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

}
