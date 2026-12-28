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
import 'package:studydeck_ai/features/profile/widgets/skill_evidence_panel.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_typed_original_practice.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';
import 'package:studydeck_ai/services/original_practice_profile_repository.dart';
import 'package:studydeck_ai/services/reading_typed_original_receipts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const captureKey = ValueKey('profile-typed-starter-capture');
  final date = DateTime.utc(2026, 12, 28);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('typed-starter-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  ReadingTypedOriginalReceipt attempt(String id, Iterable<int> indexes, int hour) {
    return ReadingTypedOriginalReceipt.fromAnswers(
      attemptId: id.padLeft(32, '0'),
      receivedAt: date.add(Duration(hours: hour)),
      answers: {
        for (final i in indexes)
          ReadingTypedOriginalPractice.questions[i].id:
              ReadingTypedOriginalPractice.questions[i].answer,
      },
    );
  }

  Future<void> seed() async {
    final typed = ReadingTypedOriginalReceipts();
    await typed.record(attempt('1', [0, 1, 5, 10], 1));
    await typed.record(attempt('2', [2], 2));
    final store = SpeakingCompletionStore(expectedLease: UserScope.instance.capture());
    const topic = StudyDeckSpeakingStarterData.topic;
    final question = topic.questions.first;
    expect(await store.record(topic: topic, question: question,
        typed: true, recorded: false, confirmedAt: date),
        SpeakingCompletionWrite.saved);
    expect(await store.record(topic: topic, question: question,
        typed: true, recorded: false, confirmedAt: date.add(const Duration(hours: 1))),
        SpeakingCompletionWrite.alreadySaved);
  }

  test('Typed Reading retained max single attempt and Starter are distinct', () async {
    await seed();
    final lease = UserScope.instance.capture();
    final repo = OriginalPracticeProfileRepository(lease: lease);
    final coverage = await repo.readCoverage();
    expect(coverage[OriginalPracticeSection.readingTyped]!.completed, 4);
    expect(coverage[OriginalPracticeSection.readingTyped]!.total, 15);
    expect(coverage[OriginalPracticeSection.reading]!.completed, 0);
    expect(coverage[OriginalPracticeSection.reading]!.total, 40);
    final rows = await repo.readHistory(OriginalPracticeSection.readingTyped);
    expect(rows, hasLength(2));
    expect(rows.first.correct, 1);
    expect(rows.first.blank, 14);
    expect(rows.last.correct, 4);
    expect(rows.last.blank, 11);
    expect(await repo.readHistory(OriginalPracticeSection.reading), isEmpty);
    final completion = await CompletionProfileRepository(lease: lease).read();
    expect(completion.speaking.completed, 0);
    expect(completion.starter.completed, 1);
    expect(completion.starter.total, StudyDeckSpeakingStarterData.topic.questions.length);
  });

  test('Malformed typed receipt affects only its source, owner switch fails closed', () async {
    await seed();
    final oldLease = UserScope.instance.capture();
    final repo = OriginalPracticeProfileRepository(lease: oldLease);
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
        ReadingTypedOriginalReceipts.key, 'malformed'));
    final data = await repo.readCoverage();
    expect(data[OriginalPracticeSection.readingTyped]!.state,
        RoadmapProgressState.readFailed);
    expect(data[OriginalPracticeSection.reading]!.completed, 0);
    await expectLater(repo.readHistory(OriginalPracticeSection.readingTyped),
        throwsA(isA<FormatException>()));
    expect((await CompletionProfileRepository(lease: oldLease).read()).starter.completed, 1);
    UserScope.instance.selectForTesting('typed-starter-b');
    await expectLater(repo.readCoverage(), throwsA(isA<UserScopeException>()));
    await expectLater(CompletionProfileRepository(lease: oldLease).read(),
        throwsA(isA<UserScopeException>()));
    final otherLease = UserScope.instance.capture();
    final other = await OriginalPracticeProfileRepository(lease: otherLease).readCoverage();
    expect(other[OriginalPracticeSection.readingTyped]!.completed, 0);
    final completion = await CompletionProfileRepository(lease: otherLease).read();
    expect(completion.starter.completed, 0);
    UserScope.instance.selectForTesting('typed-starter-a');
    await expectLater(repo.readCoverage(), throwsA(isA<UserScopeException>()));
  });

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('AUDIT_CAPTURE')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await Directory('/tmp/studydeck-profile-original').create(recursive: true);
      await File('${dir.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> mount(WidgetTester tester, double width, bool dark, GoRouter router) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: RepaintBoundary(key: captureKey, child: child!),
      ),
    ));
  }

  Future<void> waitFor(WidgetTester tester, Finder target) async {
    final elapsed = Stopwatch()..start();
    while (target.evaluate().isEmpty && elapsed.elapsed < const Duration(seconds: 6)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(target, findsOneWidget);
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      final suffix = '${width.toInt()}-${dark ? 'dark' : 'light'}';
      testWidgets('Current Profile excludes retired typed Reading and Starter $suffix', (tester) async {
        await tester.runAsync(seed);
        await mount(tester, width, dark,
            GoRouter(initialLocation: '/profile/progress', routes: userRoutes));
        final current = find.byKey(const ValueKey('learning-progress-Speaking'));
        await waitFor(tester, current);
        expect(current, findsOneWidget);
        expect(find.byKey(const ValueKey('learning-progress-Reading 15 câu')), findsNothing);
        expect(find.byKey(const ValueKey('learning-progress-Speaking tự luyện')), findsNothing);
        final legacy = await tester.runAsync(() => OriginalPracticeProfileRepository().readCoverage());
        expect(legacy?[OriginalPracticeSection.readingTyped]?.completed, 4);
        expect(legacy?[OriginalPracticeSection.readingTyped]?.total, 15);
        final completion = await tester.runAsync(() => CompletionProfileRepository(
          lease: UserScope.instance.capture()).read());
        expect(completion?.starter.completed, 1);
        expect(completion?.starter.total, StudyDeckSpeakingStarterData.topic.questions.length);
        expect(tester.takeException(), isNull);
      });
      testWidgets('Typed Reading has its own retained score history $suffix', (tester) async {
        await tester.runAsync(seed);
        await mount(tester, width, dark, GoRouter(initialLocation: '/local-profile', routes: [
          GoRoute(path: '/local-profile', builder: (context, state) => const Scaffold(
            body: SingleChildScrollView(
              child: SkillEvidencePanel(history: [], historyUnavailable: false),
            ),
          )),
        ]));
        final row = find.ancestor(of: find.text('Reading 15 câu StudyDeck'),
            matching: find.byType(Column)).first;
        final score = find.descendant(of: row, matching: find.text('1/15 câu đúng'));
        await waitFor(tester, score);
        expect(find.descendant(of: row, matching: find.text(
            'Đã trả lời 1/15 · Sai 0 · Bỏ trống 14')), findsOneWidget);
        final open = find.descendant(of: row, matching: find.text('Xem lịch sử'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        final heading = find.descendant(of: sheet, matching: find.text(
            'Lịch sử · Reading 15 câu StudyDeck'));
        await waitFor(tester, heading);
        expect(find.descendant(of: sheet, matching: find.textContaining(
            '4/15 câu đúng')), findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.textContaining(
            'Đã trả lời 4/15 · Sai 0 · Bỏ trống 11')), findsOneWidget);
        await capture(tester, '$suffix-typed-history');
        await tester.tap(find.descendant(of: sheet, matching: find.byType(CloseButton)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
