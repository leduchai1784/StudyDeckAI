import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_typed_original_practice.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/services/reading_typed_original_receipts.dart';
import 'cloud_reading_screen_test.dart' show FixtureReadingService;

final date = DateTime.utc(2026, 12, 27);
ReadingTypedOriginalReceipt receipt({String? id, DateTime? at,
    Map<String, String> answers = const {'head-a': 'h1', 'gap-days': 'Monday', 'mc-shelves': 'c'}}) =>
    ReadingTypedOriginalReceipt.fromAnswers(
      attemptId: id ?? ReadingTypedOriginalReceipt.newAttemptId(),
      receivedAt: at ?? date, answers: answers,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('reading-typed-A');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('15 independent questions, exact source evidence, final keys and three actual types', () {
    const items = ReadingTypedOriginalPractice.questions;
    expect(items, hasLength(15));
    expect(items.map((item) => item.id).toSet(), hasLength(15));
    for (final type in ReadingTypedKind.values) {
      expect(items.where((item) => item.kind == type), hasLength(5));
    }
    final headingAnswers = <String>{};
    for (final item in items) {
      expect(ReadingTypedOriginalPractice.paragraphs[item.paragraph],
        contains(item.evidence));
      expect(item.explanation, isNotEmpty);
      expect(item.isCorrect(item.answer), isTrue);
      if (item.kind == ReadingTypedKind.gapFill) {
        expect(item.evidence.toLowerCase(), contains(item.answer.toLowerCase()));
        expect(item.answer.split(' ').length, lessThanOrEqualTo(2));
        expect(item.isCorrect('  ${item.answer.toUpperCase()}  '.trim()), isTrue);
        expect(item.isCorrect('${item.answer} extra'), isFalse);
      } else {
        expect(item.options.map((option) => option.id).toSet(), hasLength(item.options.length));
        expect(item.options.where((option) => item.isCorrect(option.id)), hasLength(1));
        if (item.kind == ReadingTypedKind.heading) {
          expect(headingAnswers.add(item.answer), isTrue);
          expect(item.options, hasLength(7));
        }
      }
    }
    final all = receipt(answers: {for (final item in items) item.id: item.answer});
    expect(all.correct, 15);
    expect(all.wrong, 0);
    expect(all.blank, 0);
    expect(ReadingTypedOriginalReceipt.testId, isNot(ReadingOriginalReceipt.testId));
    expect(ReadingTypedOriginalReceipts.key, isNot(ReadingOriginalReceipts.key));
  });

  test('receipt preserves exact first answers, distinct score and owner generation', () async {
    final repo = ReadingTypedOriginalReceipts();
    final original = receipt();
    expect(original.correct, 2);
    expect(original.answered, 3);
    expect(original.wrong, 1);
    expect(original.blank, 12);
    expect(original.contentFingerprint, ReadingTypedOriginalReceipt.currentFingerprint);
    await repo.record(original);
    await repo.record(ReadingTypedOriginalReceipt.fromJson(original.toJson()));
    expect(await repo.read(), hasLength(1));
    expect((await repo.read()).single.answers, original.answers);
    final changed = receipt(id: original.attemptId,
      answers: const {'head-a': 'h1', 'gap-days': 'Tuesday', 'mc-shelves': 'c'});
    await expectLater(repo.record(changed), throwsA(isA<FormatException>()));
    await expectLater(repo.record(receipt(id: original.attemptId,
      at: date.add(const Duration(seconds: 1)))), throwsA(isA<FormatException>()));
    expect(() => ReadingTypedOriginalReceipt.fromJson({
      ...original.toJson(), 'contentFingerprint': 'changed'}), throwsA(isA<FormatException>()));
    expect(() => receipt(answers: const {'unknown': 'a'}), throwsA(isA<FormatException>()));
    expect(() => receipt(answers: const {'head-a': 'wrong key'}), throwsA(isA<FormatException>()));
    UserScope.instance.selectForTesting('reading-typed-B');
    expect(await ReadingTypedOriginalReceipts().read(), isEmpty);
    await expectLater(repo.read(), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting(null);
    final guest = ReadingTypedOriginalReceipts();
    await guest.record(receipt());
    expect(await guest.read(), isEmpty);
    UserScope.instance.selectForTesting('reading-typed-A');
    expect(await ReadingTypedOriginalReceipts().read(), hasLength(1));
    expect(await ReadingOriginalReceipts().read(), isEmpty);
  });

  test('bounded retained history is not lifetime progress', () async {
    final repo = ReadingTypedOriginalReceipts();
    for (var i = 0; i < ReadingTypedOriginalReceipts.historyLimit + 1; i++) {
      await repo.record(receipt(at: date.add(Duration(seconds: i))));
    }
    final rows = await repo.read();
    expect(rows, hasLength(ReadingTypedOriginalReceipts.historyLimit));
    expect(rows.first.receivedAt, date.add(const Duration(seconds: ReadingTypedOriginalReceipts.historyLimit)));
    expect(rows.last.receivedAt, date.add(const Duration(seconds: 1)));
  });

  testWidgets('actual Reading catalog exposes independent typed practice when Cloud fails',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: CloudReadingScreen(service: FixtureReadingService()..fail = true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách Reading.'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-original-typed-entry')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-original-extended-entry')), findsOneWidget);
  });
}
