import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_original_practice.dart';
import 'package:studydeck_ai/features/profile/widgets/skill_evidence_panel.dart';
import 'package:studydeck_ai/features/profile/widgets/retained_history_sheet.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_original_practice.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_typed_original_practice.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/grammar_original_receipts.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/original_practice_profile_repository.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/services/reading_typed_original_receipts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const captureKey = ValueKey('profile-original-capture');
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('AUDIT_CAPTURE')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(captureKey));
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await Directory('/tmp/studydeck-profile-original')
          .create(recursive: true);
      await File('${dir.path}/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('original-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  final date = DateTime.utc(2026, 12, 26);
  const lesson = 'grm_01_word_forms';
  const firstSection = 'grm-word-forms_sub_1';
  const secondSection = 'grm-word-forms_sub_2';

  ReadingOriginalReceipt reading(String id, Iterable<int> indices, int hour) =>
      ReadingOriginalReceipt.fromAnswers(
        attemptId: id.padLeft(32, '0'),
        receivedAt: date.add(Duration(hours: hour)),
        answers: {
          for (final i in indices) i: ReadingOriginalExtended.questions[i].correct,
        },
      );

  GrammarOriginalReceipt grammar(String id, String section, bool full, int hour) {
    final questions = GrammarOriginalPractice.questionsFor(lesson, section);
    return GrammarOriginalReceipt.fromAnswers(
      attemptId: id.padLeft(32, '0'),
      lessonId: lesson,
      sectionId: section,
      receivedAt: date.add(Duration(hours: hour)),
      answers: {
        for (var i = 0; i < (full ? questions.length : 1); i++)
          i: questions[i].correctIndex,
      },
    );
  }

  Future<void> seed() async {
    final readingRepo = ReadingOriginalReceipts();
    await readingRepo.record(reading('1', [0, 1], 1));
    await readingRepo.record(reading('2', [2], 2));
    final firstListening = ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade({
        '0:0': 'fixture answer 1',
        '0:1': 'fixture answer 2',
        '0:2': 'fixture answer 3',
      }),
    );
    expect(await firstListening.saveFirst(UserScope.instance.capture()), isTrue);
    final retake = ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade({
        '0:0': 'fixture answer 1',
        '0:1': 'fixture answer 2',
        '0:2': 'fixture answer 3',
        '0:3': 'fixture answer 4',
      }),
    );
    expect(await retake.saveFirst(UserScope.instance.capture()), isTrue);
    final grammarRepo = GrammarOriginalReceipts();
    await grammarRepo.record(grammar('3', firstSection, true, 1));
    await grammarRepo.record(grammar('4', firstSection, true, 2));
    await grammarRepo.record(grammar('5', secondSection, false, 3));
  }

  Future<void> seedTyped() async {
    final first = ReadingTypedOriginalPractice.questions.first;
    await ReadingTypedOriginalReceipts().record(
      ReadingTypedOriginalReceipt.fromAnswers(
        attemptId: 'a'.padLeft(32, '0'),
        receivedAt: date,
        answers: {first.id: first.answer},
      ),
    );
  }

  // Structurally valid source receipts with an invalid future timestamp.
  // Simulate a changed device clock without altering production persistence.
  Future<String> seedFuture(OriginalPracticeSection section) async {
    final future = DateTime.now().toUtc().add(const Duration(days: 7));
    switch (section) {
      case OriginalPracticeSection.reading:
        await ReadingOriginalReceipts().record(
          ReadingOriginalReceipt.fromAnswers(
            attemptId: 'b'.padLeft(32, '0'),
            receivedAt: future,
            answers: {
              for (var i = 0; i < ReadingOriginalExtended.questions.length; i++)
                i: ReadingOriginalExtended.questions[i].correct,
            },
          ),
        );
        return ReadingOriginalReceipts.key;
      case OriginalPracticeSection.readingTyped:
        await ReadingTypedOriginalReceipts().record(
          ReadingTypedOriginalReceipt.fromAnswers(
            attemptId: 'c'.padLeft(32, '0'),
            receivedAt: future,
            answers: {
              for (final question in ReadingTypedOriginalPractice.questions)
                question.id: question.answer,
            },
          ),
        );
        return ReadingTypedOriginalReceipts.key;
      case OriginalPracticeSection.listening:
        const sourceId = ListeningOriginalPractice.secondId;
        final receipt = ListeningOriginalReceipt.fromItems(
            ListeningOriginalPractice.grade({'0:0': 'fixture answer'},
                sourceId: sourceId),
            sourceId: sourceId, now: () => future);
        await receipt.saveFirst(UserScope.instance.capture());
        return 'listening:$sourceId:first:v1';
      case OriginalPracticeSection.grammar:
        final questions = GrammarOriginalPractice.questionsFor(lesson, secondSection);
        await GrammarOriginalReceipts().record(
          GrammarOriginalReceipt.fromAnswers(
            attemptId: 'd'.padLeft(32, '0'),
            lessonId: lesson,
            sectionId: secondSection,
            receivedAt: future,
            answers: {
              for (var i = 0; i < questions.length; i++)
                i: questions[i].correctIndex,
            },
          ),
        );
        return GrammarOriginalReceipts.key;
    }
  }

  for (final section in OriginalPracticeSection.values) {
    test('future ${section.name} receipt cannot publish latest or measured progress',
        () async {
      await seed();
      await seedTyped();
      final key = await seedFuture(section);
      final storage = UserScopedStorage();
      Future<String?> raw() =>
          storage.run(() async => (await storage.open()).getString(key));
      final before = await raw();
      expect(before, isNotNull);

      final repo = OriginalPracticeProfileRepository();
      final result = await repo.readCoverage();
      final affected = result[section]!;
      expect(affected.state, RoadmapProgressState.readFailed);
      expect(affected.completed, isNull);
      expect(affected.fraction, isNull);
      await expectLater(repo.readHistory(section), throwsA(isA<FormatException>()));
      const expected = {
        OriginalPracticeSection.reading: 2,
        OriginalPracticeSection.readingTyped: 1,
        OriginalPracticeSection.listening: 3,
        OriginalPracticeSection.grammar: 1,
      };
      for (final other in OriginalPracticeSection.values) {
        if (other == section) continue;
        expect(result[other]!.state, RoadmapProgressState.measured);
        expect(result[other]!.completed, expected[other]);
        expect(await repo.readHistory(other), isNotEmpty);
      }
      expect(await raw(), before);
    });
  }

  test('future-only source is unavailable, not a confirmed zero', () async {
    await seedFuture(OriginalPracticeSection.reading);
    final repo = OriginalPracticeProfileRepository();
    final coverage = await repo.readCoverage();
    expect(coverage[OriginalPracticeSection.reading]!.state,
        RoadmapProgressState.readFailed);
    expect(coverage[OriginalPracticeSection.reading]!.completed, isNull);
    expect(coverage[OriginalPracticeSection.grammar]!.completed, 0);
    await expectLater(repo.readHistory(OriginalPracticeSection.reading),
        throwsA(isA<FormatException>()));
  });

  test('Original releases keep source-specific coverage and score history',
      () async {
    await seed();
    final repo = OriginalPracticeProfileRepository();
    final coverage = await repo.readCoverage();
    expect(coverage[OriginalPracticeSection.reading]!.completed, 2);
    expect(coverage[OriginalPracticeSection.reading]!.total, 40);
    expect(coverage[OriginalPracticeSection.listening]!.completed, 3);
    expect(coverage[OriginalPracticeSection.listening]!.total, 80);
    expect(coverage[OriginalPracticeSection.grammar]!.completed, 1);
    expect(coverage[OriginalPracticeSection.grammar]!.total, 162);
    final latest =
        await repo.readHistory(OriginalPracticeSection.reading);
    expect(latest, hasLength(2));
    expect(latest.first.correct, 1);
    expect(latest.first.blank, 39);
    expect(latest.last.correct, 2);
    final listening = await repo.readHistory(OriginalPracticeSection.listening);
    expect(listening.single.answered, 3);
    expect(listening.single.blank, 37);
    final grammarRows = await repo.readHistory(OriginalPracticeSection.grammar);
    expect(grammarRows, hasLength(3));
    expect(grammarRows.first.label,
        GrammarOriginalPractice.labelFor(lesson, secondSection));
    expect(grammarRows.first.answered, 1);

    // New local scores must not appear as authenticated IELTS evidence or
    // ordinary server Grammar progress.
    final summary = await MaterialProgressRepository(
      loadIpa: false, includeOriginalPractice: true,
    ).loadRoadmapProgress();
    expect(summary[RoadmapSection.reading].completed, 0);
    expect(summary[RoadmapSection.listening].state, RoadmapProgressState.notTracked);
    expect(summary[RoadmapSection.grammar].completed, 0);
    expect(summary.originalPractice[OriginalPracticeSection.grammar]!.completed, 1);
    final full = reading('6', Iterable<int>.generate(40), 3);
    await ReadingOriginalReceipts().record(full);
    await ReadingOriginalReceipts().record(reading('7', [0], 4));
    expect(
      (await repo.readCoverage())[OriginalPracticeSection.reading]!.completed,
      40,
    );
  });

  test('Second original Listening has independent first-answer coverage',
      () async {
    await seed();
    const sourceId = ListeningOriginalPractice.secondId;
    final second = ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade(
        {'0:0': 'second answer', '0:1': 'another answer'}, sourceId: sourceId,
      ),
      sourceId: sourceId,
    );
    expect(await second.saveFirst(UserScope.instance.capture()), isTrue);
    final repo = OriginalPracticeProfileRepository();
    final result = await repo.readCoverage();
    expect(result[OriginalPracticeSection.listening]!.completed, 5);
    expect(result[OriginalPracticeSection.listening]!.total, 80);
    final history = await repo.readHistory(OriginalPracticeSection.listening);
    expect(history, hasLength(2));
    expect(history.map((entry) => entry.label).toSet(),
        ListeningOriginalPractice.sourceTitles.values.toSet());
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
      'listening:$sourceId:first:v1', 'malformed',
    ));
    final corrupt = await repo.readCoverage();
    expect(corrupt[OriginalPracticeSection.listening]!.state,
        RoadmapProgressState.readFailed);
    expect(corrupt[OriginalPracticeSection.reading]!.completed, 2);
    expect(corrupt[OriginalPracticeSection.grammar]!.completed, 1);
  });

  test('Malformed original receipt is a source-specific error, not zero',
      () async {
    await seed();
    final storage = UserScopedStorage();
    const invalid = 'corrupt';
    await storage.run(() async =>
        (await storage.open()).setString(ReadingOriginalReceipts.key, invalid));
    final repo = OriginalPracticeProfileRepository();
    final result = await repo.readCoverage();
    expect(result[OriginalPracticeSection.reading]!.state,
        RoadmapProgressState.readFailed);
    expect(result[OriginalPracticeSection.reading]!.completed, isNull);
    expect(result[OriginalPracticeSection.listening]!.completed, 3);
    expect(result[OriginalPracticeSection.grammar]!.completed, 1);
    await expectLater(
        repo.readHistory(OriginalPracticeSection.reading), throwsA(isA<FormatException>()));
    expect(await storage.run(
      () async => (await storage.open()).getString(ReadingOriginalReceipts.key),
    ), invalid);
  });

  test('Owner switch and same-owner relogin cannot adopt original receipts',
      () async {
    await seed();
    final old = OriginalPracticeProfileRepository();
    UserScope.instance.selectForTesting('original-b');
    await expectLater(old.readCoverage(), throwsA(isA<UserScopeException>()));
    await expectLater(old.readHistory(OriginalPracticeSection.listening),
        throwsA(isA<UserScopeException>()));
    final other = OriginalPracticeProfileRepository();
    final noEvidence = await other.readCoverage();
    for (final progress in noEvidence.values) {
      expect(progress.state, RoadmapProgressState.measured);
      expect(progress.completed, 0);
    }
    expect(await other.readHistory(OriginalPracticeSection.grammar), isEmpty);
    UserScope.instance.selectForTesting('original-a');
    await expectLater(old.readCoverage(), throwsA(isA<UserScopeException>()));
    expect((await OriginalPracticeProfileRepository().readCoverage())[
        OriginalPracticeSection.grammar]!.completed, 1);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Profile future Reading coverage stays unavailable at $width dark=$dark',
          (tester) async {
        await tester.runAsync(() async {
          await seed();
          await seedFuture(OriginalPracticeSection.reading);
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final router = GoRouter(initialLocation: '/profile/progress',
            routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        final row = find.byKey(const ValueKey('learning-progress-Reading 40 câu'));
        final elapsed = Stopwatch()..start();
        while (row.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() =>
              Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expect(find.descendant(of: row,
            matching: find.text('Chưa đọc được dữ liệu')), findsOneWidget);
        expect(find.descendant(of: row,
            matching: find.byType(LinearProgressIndicator)), findsNothing);
        final grammarRow = find.byKey(
            const ValueKey('learning-progress-Ngữ pháp tự luyện'));
        expect(find.descendant(of: grammarRow,
            matching: find.text('1/162 phần đã làm đủ câu')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Profile opens actual original progress at $width dark=$dark',
          (tester) async {
        await tester.runAsync(seed);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final router = GoRouter(initialLocation: '/profile/progress',
            routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
        ));
        final last = find.byKey(const ValueKey('learning-progress-Ngữ pháp tự luyện'));
        final elapsed = Stopwatch()..start();
        while (last.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() =>
              Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(find.text('Bài tự luyện StudyDeck'), findsOneWidget);
        for (final (label, expected) in [
          ('Reading 40 câu', '2/40 câu đã trả lời ở lượt đầy đủ nhất còn lưu'),
          ('Listening tự luyện', '3/80 câu đã trả lời ở lượt đầu mỗi đề'),
          ('Ngữ pháp tự luyện', '1/162 phần đã làm đủ câu'),
        ]) {
          final row = find.byKey(ValueKey('learning-progress-$label'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(find.descendant(of: row, matching: find.text(expected)),
              findsOneWidget);
        }
        await capture(tester, '${width.toInt()}-${dark ? 'dark' : 'light'}-progress');
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Original score rows and private history at $width dark=$dark',
          (tester) async {
        await tester.runAsync(seed);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final router = GoRouter(initialLocation: '/local-profile', routes: [
          GoRoute(path: '/local-profile', builder: (context, state) => const Scaffold(
            body: SingleChildScrollView(
              child: SkillEvidencePanel(history: [], historyUnavailable: false),
            ),
          )),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
        ));
        final reading = find.ancestor(
          of: find.text('Reading tự luyện StudyDeck'),
          matching: find.byType(Column),
        ).first;
        final latest = find.descendant(
            of: reading, matching: find.text('1/40 câu đúng'));
        final elapsed = Stopwatch()..start();
        while (latest.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() =>
              Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(latest, findsOneWidget);
        expect(find.descendant(of: reading, matching: find.text(
            'Đã trả lời 1/40 · Sai 0 · Bỏ trống 39')), findsOneWidget);
        final listening = find.ancestor(
          of: find.text('Listening tự luyện StudyDeck'),
          matching: find.byType(Column),
        ).first;
        expect(find.descendant(of: listening, matching: find.text(
            '1 lượt còn lưu')), findsOneWidget);
        final grammarRow = find.ancestor(
          of: find.text('Ngữ pháp tự luyện StudyDeck'),
          matching: find.byType(Column),
        ).first;
        final label = GrammarOriginalPractice.labelFor(lesson, secondSection)!;
        expect(find.descendant(of: grammarRow, matching: find.text(label)),
            findsOneWidget);
        final historyButton = find.descendant(
          of: grammarRow, matching: find.text('Xem lịch sử'),
        );
        await tester.ensureVisible(historyButton);
        await tester.pumpAndSettle();
        await tester.tap(historyButton);
        await tester.pumpAndSettle();
        expect(find.text('Lịch sử · Ngữ pháp tự luyện StudyDeck'), findsOneWidget);
        final sheet = find.byType(RetainedHistorySheet);
        final result = find.descendant(
          of: sheet,
          matching: find.textContaining('Đã trả lời 1/2 · Sai 0 · Bỏ trống 1'),
        );
        final historyElapsed = Stopwatch()..start();
        while (result.evaluate().isEmpty &&
            historyElapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() =>
              Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(result, findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.textContaining(label)),
            findsOneWidget);
        await capture(tester, '${width.toInt()}-${dark ? 'dark' : 'light'}-history');
        UserScope.instance.selectForTesting('original-b');
        await tester.pumpAndSettle();
        expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
        expect(result, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
