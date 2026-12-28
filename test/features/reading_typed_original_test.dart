import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_typed_original_screen.dart';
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
      home: CloudReadingScreen(archivedFixtureSizes: const {6, 15, 40}, service: FixtureReadingService()..fail = true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách Reading.'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-original-typed-entry')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-original-extended-entry')), findsOneWidget);
  });
  const captureKey = ValueKey('reading-typed-capture');
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('AUDIT_CAPTURE')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('/tmp/studydeck-reading-typed');
      await dir.create(recursive: true);
      await File('${dir.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> fonts(WidgetTester tester) async {
    // Production font metrics are the same in ordinary full CI and captured
    // viewport fixtures; still scroll to lazy targets rather than assume
    // they are mounted below the fold.
    await tester.runAsync(() async {
      final loader = FontLoader('BeVietnamPro');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
      }
      await loader.load();
      await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    // Render the actual scrolled position before pointer input. At 320 dp
    // and enlarged text, a lower MC choice can be under the fixed footer
    // until the scroll layout has painted.
    await tester.pumpAndSettle();
    if (target.hitTestable().evaluate().isEmpty) {
      await Scrollable.ensureVisible(tester.element(target),
          alignment: .5, duration: Duration.zero);
      await tester.pumpAndSettle();
    }
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target.hitTestable());
    await tester.pumpAndSettle();
  }

  Future<void> jump(WidgetTester tester, int index) async {
    await tap(tester, find.byKey(const ValueKey('reading-typed-jump')));
    await tap(tester, find.byKey(ValueKey('reading-typed-jump-$index')));
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('actual catalogue typed formats, keyboard, score and review $width $brightness',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        await fonts(tester);
        await tester.pumpWidget(MaterialApp(
          theme: brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme,
          home: CloudReadingScreen(archivedFixtureSizes: const {6, 15, 40}, service: FixtureReadingService()..fail = true),
          builder: (_, child) => MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
        ));
        await tester.pumpAndSettle();
        final name = '${width.toInt()}-${brightness.name}';
        final entry = find.byKey(const ValueKey('reading-original-typed-entry'));
        if (entry.evaluate().isEmpty || entry.hitTestable().evaluate().isEmpty) {
          await tester.scrollUntilVisible(entry, 120, scrollable: find.byType(Scrollable).first);
        }
        await tap(tester, entry);
        expect(find.byType(ReadingTypedOriginalScreen), findsOneWidget);
        expect(find.text(ReadingTypedOriginalPractice.title), findsOneWidget);
        expect(find.text('Bài luyện StudyDeck · Không phải đề IELTS'), findsOneWidget);
        await capture(tester, '$name-passage');
        final passageList = find.byKey(const ValueKey('reading-typed-passage-scroll'));
        await tester.drag(passageList, const Offset(0, -220));
        await tester.pumpAndSettle();
        final passageScrollable = find.descendant(of: passageList, matching: find.byType(Scrollable)).first;
        final offset = tester.state<ScrollableState>(passageScrollable).position.pixels;
        expect(offset, greaterThan(0));

        await tap(tester, find.text('Sang câu hỏi'));
        expect(find.textContaining('Ghép tiêu đề'), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('reading-typed-heading-bank')));
        expect(find.text('Tiêu đề đoạn A'), findsOneWidget);
        final bank = find.byKey(const ValueKey('reading-typed-heading-h1'));
        await tap(tester, bank);
        expect(find.text('A permanent place to share seeds'), findsOneWidget);
        await capture(tester, '$name-heading');

        await jump(tester, 5);
        final field = find.byKey(const ValueKey('reading-typed-gap-gap-days'));
        expect(field, findsOneWidget);
        await tester.ensureVisible(field);
        await tester.enterText(field, 'sATURDAYS');
        tester.view.viewInsets = const FakeViewPadding(bottom: 190);
        await tester.pumpAndSettle();
        await tester.ensureVisible(field);
        expect(field.hitTestable(), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Câu tiếp theo').hitTestable(), findsOneWidget);
        await capture(tester, '$name-typed-keyboard');
        tester.view.resetViewInsets();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        await tap(tester, find.byKey(const ValueKey('reading-typed-tab-passage')));
        expect(tester.state<ScrollableState>(passageScrollable).position.pixels,
          closeTo(offset, 1));
        await tap(tester, find.byKey(const ValueKey('reading-typed-tab-questions')));
        expect(tester.widget<TextField>(field).controller!.text, 'sATURDAYS');
        await tap(tester, find.widgetWithText(FilledButton, 'Câu tiếp theo'));
        final wrongGap = find.byKey(const ValueKey('reading-typed-gap-gap-package'));
        await tester.ensureVisible(wrongGap);
        await tester.enterText(wrongGap, 'paper bag');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        await jump(tester, 10);
        expect(find.textContaining('Trắc nghiệm'), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('reading-typed-choice-mc-shelves-c')));
        expect(find.textContaining('Đã trả lời 4/15'), findsOneWidget);
        final progress = tester.widget<LinearProgressIndicator>(
          find.byKey(const ValueKey('reading-typed-progress')));
        expect(progress.value, closeTo(4 / 15, .001));

        final submit = find.widgetWithText(TextButton, 'Nộp bài');
        await tester.tap(submit);
        // Same-frame second tap cannot make a second dialog.
        await tester.tap(submit, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.text('Còn 11 câu bỏ trống.'), findsOneWidget);
        await tap(tester, find.widgetWithText(FilledButton, 'Nộp bài'));
        expect(find.text('Điểm tự luyện 3/15'), findsOneWidget);
        expect(find.text('Đúng 3'), findsOneWidget);
        expect(find.text('Sai 1'), findsOneWidget);
        expect(find.text('Bỏ trống 11'), findsOneWidget);
        await tester.runAsync(() async {
          final saved = await ReadingTypedOriginalReceipts().read();
          expect(saved, hasLength(1));
          expect(saved.single.answers, const {
            'head-a': 'h1', 'gap-days': 'sATURDAYS', 'gap-package': 'paper bag',
            'mc-shelves': 'c',
          });
          expect(saved.single.correct, 3);
          expect(saved.single.wrong, 1);
          expect(saved.single.blank, 11);
          expect(await ReadingOriginalReceipts().read(), isEmpty);
        });
        await capture(tester, '$name-result');

        final wrongFilter = find.byKey(const ValueKey('reading-typed-review-wrong'));
        if (wrongFilter.evaluate().isEmpty || wrongFilter.hitTestable().evaluate().isEmpty) {
          await tester.scrollUntilVisible(wrongFilter, 120,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
        }
        await tap(tester, wrongFilter);
        final wrong = find.byKey(const ValueKey('reading-typed-review-gap-package'));
        if (wrong.evaluate().isEmpty || wrong.hitTestable().evaluate().isEmpty) {
          await tester.scrollUntilVisible(wrong, 120,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
        }
        await tap(tester, wrong);
        expect(find.text('Bạn trả lời: paper bag'), findsOneWidget);
        expect(find.text('Đáp án: paper envelopes'), findsOneWidget);
        expect(find.text('labelled paper envelopes'), findsOneWidget);
        await capture(tester, '$name-review');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('stale owner hides draft and cannot submit after A-B-A', (tester) async {
    final lease = UserScope.instance.capture();
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
      home: ReadingTypedOriginalScreen(ownerLease: lease)));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Sang câu hỏi'));
    await jump(tester, 5);
    final field = find.byKey(const ValueKey('reading-typed-gap-gap-days'));
    await tester.enterText(field, 'private draft');
    await tester.pumpAndSettle();
    UserScope.instance.selectForTesting('reading-typed-other');
    UserScope.instance.selectForTesting('reading-typed-A');
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
    expect(field, findsNothing);
    expect(find.text('private draft'), findsNothing);
    await tester.runAsync(() async {
      expect(await ReadingTypedOriginalReceipts().read(), isEmpty);
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest result and restart keep account receipts absent', (tester) async {
    UserScope.instance.selectForTesting(null);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
      home: ReadingTypedOriginalScreen(ownerLease: UserScope.instance.capture())));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Nộp bài'));
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Nộp bài'));
    expect(find.text('Điểm tự luyện 0/15'), findsOneWidget);
    expect(find.text('Bỏ trống 15'), findsOneWidget);
    expect(find.text('Lượt khách · Không lưu vào tài khoản.'), findsOneWidget);
    final restart = find.text('Làm lại bài');
    if (restart.evaluate().isEmpty || restart.hitTestable().evaluate().isEmpty) {
      await tester.scrollUntilVisible(restart, 180, scrollable: find.byType(Scrollable).first);
    }
    await tap(tester, restart);
    expect(find.text(ReadingTypedOriginalPractice.title), findsOneWidget);
    expect(find.text('Đã trả lời 0/15'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await ReadingTypedOriginalReceipts().read(), isEmpty);
    });
    expect(tester.takeException(), isNull);
  });
}
