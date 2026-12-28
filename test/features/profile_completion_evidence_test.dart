import 'dart:convert';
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
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_shadowing_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_completion_store.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_completion.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';

class _SingleReadShadowingStore extends ShadowingCompletionStore {
  _SingleReadShadowingStore(UserLease lease) : super(expectedLease: lease);
  int reads = 0;

  @override
  Future<List<ShadowingCompletionReceipt>> read() {
    reads++;
    if (reads > 1) throw StateError('Unexpected second snapshot');
    return super.read();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const captureKey = ValueKey('profile-completion-capture');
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('completion-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  final date = DateTime.utc(2026, 12, 27);
  Future<int> currentShadowingTotal() async {
    final coverage = await ShadowingCompletionStore(
        expectedLease: UserScope.instance.capture()).readVerifiedCurrentCoverage();
    expect(coverage, isNotNull);
    return coverage!.total;
  }

  Future<void> seed() async {
    final lease = UserScope.instance.capture();
    final card = SpeakingMockData.rouletteCards.first;
    final question = SpeakingQuestion(
      id: card.id, part: card.part, questionText: card.question,
      ideaHints: card.cuePoints, usefulVocab: card.contextualVocab,
      sampleAnswerBand8: card.sampleAnswer,
    );
    final topic = SpeakingTopic(
      id: 'roulette_${card.id}', quarter: '', title: card.topicName,
      titleVi: card.topicName, categoryTag: 'daily_life', bandTarget: 'Tham khảo',
      questions: [question],
    );
    final speaking = SpeakingCompletionStore(expectedLease: lease);
    expect(await speaking.record(topic: topic, question: question,
      typed: true, recorded: false, confirmedAt: date),
      SpeakingCompletionWrite.saved);
    expect(await speaking.record(topic: topic, question: question,
      typed: true, recorded: false, confirmedAt: date.add(const Duration(hours: 1))),
      SpeakingCompletionWrite.alreadySaved);

    final exercise = SpeakingShadowingData.allExercises.first;
    final shadowing = ShadowingCompletionStore(expectedLease: lease);
    final sentenceIds = {exercise.sentences.first.id};
    expect(await shadowing.recordExercise(exercise: exercise,
      recordedSentenceIds: sentenceIds, confirmedAt: date), 1);
    expect(await shadowing.recordExercise(exercise: exercise,
      recordedSentenceIds: sentenceIds, confirmedAt: date.add(const Duration(hours: 1))), 1);

    final prompt = originalWritingTask1Prompts.first;
    final writing = WritingOriginalCompletionRepository(lease: lease, clock: () => date);
    await writing.confirm(prompt, achievedWords: prompt.minWords);
    await writing.confirm(prompt, achievedWords: prompt.minWords + 10);
  }

  Future<void> seedStarter(DateTime confirmedAt) async {
    const topic = StudyDeckSpeakingStarterData.topic;
    final store = SpeakingCompletionStore(
        expectedLease: UserScope.instance.capture());
    expect(await store.record(topic: topic, question: topic.questions.first,
      typed: true, recorded: false, confirmedAt: confirmedAt),
      SpeakingCompletionWrite.saved);
  }

  Future<void> seedFutureRoulette() async {
    final card = SpeakingMockData.rouletteCards[1];
    final question = SpeakingQuestion(
      id: card.id, part: card.part, questionText: card.question,
      ideaHints: card.cuePoints, usefulVocab: card.contextualVocab,
      sampleAnswerBand8: card.sampleAnswer,
    );
    final topic = SpeakingTopic(
      id: 'roulette_${card.id}', quarter: '', title: card.topicName,
      titleVi: card.topicName, categoryTag: 'daily_life', bandTarget: 'Tham khảo',
      questions: [question],
    );
    final store = SpeakingCompletionStore(
        expectedLease: UserScope.instance.capture());
    expect(await store.record(topic: topic, question: question,
      typed: true, recorded: false,
      confirmedAt: DateTime.now().toUtc().add(const Duration(days: 7))),
      SpeakingCompletionWrite.saved);
  }

  Future<String?> speakingBytes() async {
    final storage = UserScopedStorage();
    return storage.run(() async => (await storage.open())
        .getString(SpeakingCompletionStore.storageKey));
  }

  test('Future starter completion cannot create current progress or poison valid legacy cohorts',
      () async {
    await seed();
    await seedStarter(DateTime.now().toUtc().add(const Duration(days: 7)));
    final before = await speakingBytes();
    final repo = CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    expect(snapshot.starter.state, RoadmapProgressState.readFailed);
    expect(snapshot.starter.completed, isNull);
    expect(snapshot.starter.fraction, isNull);
    expect((await repo.readStarter()).state, RoadmapProgressState.readFailed);
    expect(snapshot.speaking.state, RoadmapProgressState.countOnly);
    expect(snapshot.speaking.completed, 1);
    expect(snapshot.roulette?.completed, 1);
    expect(snapshot.roulette?.total, SpeakingMockData.rouletteCards.length);
    expect(snapshot.shadowing.completed, 1);
    expect(snapshot.writing.completed, 1);
    expect(await speakingBytes(), before);
  });

  test('Future Roulette receipt invalidates legacy aggregate, not the valid independent starter',
      () async {
    await seed();
    await seedStarter(date);
    await seedFutureRoulette();
    final before = await speakingBytes();
    final repo = CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    expect(snapshot.speaking.state, RoadmapProgressState.readFailed);
    expect(snapshot.speaking.completed, isNull);
    expect(snapshot.roulette?.state, RoadmapProgressState.readFailed);
    expect(snapshot.roulette?.completed, isNull);
    expect(snapshot.starter.state, RoadmapProgressState.measured);
    expect(snapshot.starter.completed, 1);
    expect(snapshot.starter.total, StudyDeckSpeakingStarterData.topic.questions.length);
    final legacy = await repo.readSpeaking();
    expect(legacy.overall.state, RoadmapProgressState.readFailed);
    expect(legacy.roulette?.state, RoadmapProgressState.readFailed);
    expect(await speakingBytes(), before);
  });

  test('Completion-only Profile uses exact current subsets, no fabricated total',
      () async {
    await seed();
    final repo = CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    // No current Forecast is loaded in this fixture; Roulette is verified
    // separately and overall Speaking remains historical, not 1/580.
    expect(snapshot.speaking.state, RoadmapProgressState.countOnly);
    expect(snapshot.speaking.completed, 1);
    expect(snapshot.speaking.total, isNull);
    expect(snapshot.forecast, isNull);
    expect(snapshot.roulette?.completed, 1);
    expect(snapshot.roulette?.total, SpeakingMockData.rouletteCards.length);
    expect(snapshot.shadowing.completed, 1);
    expect(snapshot.shadowing.total, await currentShadowingTotal());
    expect(snapshot.writing.completed, 1);
    expect(snapshot.writing.total, currentOriginalWritingPromptFingerprints.length);
    final storage = UserScopedStorage();
    final raw = await storage.run(() async {
      final prefs = await storage.open();
      return prefs.getString('writing.original_completion.v1');
    });
    expect(raw, isNot(contains('achievedWords')));
    expect(raw, isNot(contains('score')));
  });

  test('Writing old fingerprint is historical count, malformed is error',
      () async {
    await seed();
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      final raw = jsonDecode(prefs.getString('writing.original_completion.v1')!) as List;
      (raw.single as Map)['contentFingerprint'] = List.filled(64, '0').join();
      await prefs.setString('writing.original_completion.v1', jsonEncode(raw));
    });
    final repo = CompletionProfileRepository(lease: UserScope.instance.capture());
    final stale = await repo.readWriting();
    expect(stale.state, RoadmapProgressState.countOnly);
    expect(stale.completed, 1);
    expect(stale.total, isNull);
    await storage.run(() async =>
      (await storage.open()).setString('writing.original_completion.v1', 'corrupt'));
    final malformed = await repo.read();
    expect(malformed.writing.state, RoadmapProgressState.readFailed);
    expect(malformed.writing.completed, isNull);
    expect(malformed.speaking.completed, 1);
    expect(malformed.shadowing.completed, 1);
  });

  Future<void> seedFutureWriting() async {
    final prompt = originalWritingTask1Prompts[1];
    final future = DateTime.now().toUtc().add(const Duration(days: 7));
    await WritingOriginalCompletionRepository(
            lease: UserScope.instance.capture(), clock: () => future)
        .confirm(prompt, achievedWords: prompt.minWords);
  }

  Future<void> seedFutureShadowing() async {
    final first = SpeakingShadowingData.allExercises.first;
    final exercise = SpeakingShadowingData.allExercises[1];
    expect(exercise.id, isNot(first.id));
    final future = DateTime.now().toUtc().add(const Duration(days: 7));
    expect(
      await ShadowingCompletionStore(expectedLease: UserScope.instance.capture())
          .recordExercise(
              exercise: exercise,
              recordedSentenceIds: {exercise.sentences.first.id},
              confirmedAt: future),
      1,
    );
  }

  Future<(String?, String?)> completionBytes() {
    final storage = UserScopedStorage();
    return storage.run(() async {
      final prefs = await storage.open();
      return (
        prefs.getString('writing.original_completion.v1'),
        prefs.getString(ShadowingCompletionStore.storageKey),
      );
    });
  }

  test('Future Writing receipt cannot create progress or poison Shadowing',
      () async {
    await seed();
    await seedFutureWriting();
    final before = await completionBytes();
    final repo =
        CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    expect(snapshot.writing.state, RoadmapProgressState.readFailed);
    expect(snapshot.writing.completed, isNull);
    expect(snapshot.writing.fraction, isNull);
    expect((await repo.readWriting()).state, RoadmapProgressState.readFailed);
    expect(snapshot.shadowing.completed, 1);
    expect(snapshot.shadowing.total, await currentShadowingTotal());
    expect(snapshot.speaking.completed, 1);
    expect(await completionBytes(), before);
  });

  test('Future Shadowing receipt cannot create progress or poison Writing',
      () async {
    await seed();
    await seedFutureShadowing();
    final before = await completionBytes();
    final repo =
        CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    expect(snapshot.shadowing.state, RoadmapProgressState.readFailed);
    expect(snapshot.shadowing.completed, isNull);
    expect(snapshot.shadowing.fraction, isNull);
    expect((await repo.readShadowing()).state, RoadmapProgressState.readFailed);
    expect(snapshot.writing.completed, 1);
    expect(snapshot.writing.total, currentOriginalWritingPromptFingerprints.length);
    expect(snapshot.speaking.completed, 1);
    expect(await completionBytes(), before);
  });

  test('Old Shadowing source keeps historical count without a current denominator',
      () async {
    await seed();
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      final raw = jsonDecode(prefs.getString(ShadowingCompletionStore.storageKey)!)
          as Map<String, dynamic>;
      final receipt = (raw['receipts'] as List).single as Map<String, dynamic>;
      receipt['sourceRelease'] =
          'studydeck.speaking.shadowing.local.v1@${List.filled(64, '0').join()}';
      await prefs.setString(ShadowingCompletionStore.storageKey, jsonEncode(raw));
    });
    final before = await completionBytes();
    final repo =
        CompletionProfileRepository(lease: UserScope.instance.capture());
    final snapshot = await repo.read();
    expect(snapshot.shadowing.state, RoadmapProgressState.countOnly);
    expect(snapshot.shadowing.completed, 1);
    expect(snapshot.shadowing.total, isNull);
    expect(snapshot.writing.completed, 1);
    final store = _SingleReadShadowingStore(UserScope.instance.capture());
    final sameSnapshot = await store.readProfileCoverage();
    expect(store.reads, 1);
    expect(sameSnapshot.retainedCount, 1);
    expect(sameSnapshot.current, isNull);
    expect(await completionBytes(), before);
  });

  test('Stale owner cannot publish completion evidence', () async {
    await seed();
    final old = CompletionProfileRepository(lease: UserScope.instance.capture());
    UserScope.instance.selectForTesting('completion-b');
    await expectLater(old.read(), throwsA(isA<UserScopeException>()));
    final other = await CompletionProfileRepository(lease: UserScope.instance.capture()).read();
    expect(other.speaking.completed, 0);
    expect(other.shadowing.completed, 0);
    expect(other.writing.completed, 0);
    UserScope.instance.selectForTesting('completion-a');
    await expectLater(old.read(), throwsA(isA<UserScopeException>()));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Future Speaking completion remains unavailable on actual Profile $width dark=$dark',
          (tester) async {
        await tester.runAsync(() async {
          await seed();
          await seedStarter(date);
          await seedFutureRoulette();
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final router = GoRouter(initialLocation: '/profile/progress', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        final starter = find.byKey(const ValueKey('learning-progress-Speaking tự luyện'));
        final elapsed = Stopwatch()..start();
        while (starter.evaluate().isEmpty && elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        for (final name in ['Speaking', 'Speaking Roulette']) {
          final row = find.byKey(ValueKey('learning-progress-$name'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(find.descendant(of: row, matching: find.text('Chưa đọc được dữ liệu')),
              findsOneWidget);
          expect(find.descendant(of: row, matching: find.byType(LinearProgressIndicator)),
              findsNothing);
        }
        await tester.ensureVisible(starter);
        await tester.pumpAndSettle();
        expect(find.descendant(of: starter, matching: find.text(
          '1/${StudyDeckSpeakingStarterData.topic.questions.length} câu trả lời StudyDeck đã xác nhận trên thiết bị',
        )), findsOneWidget);
        expect(find.descendant(of: starter,
            matching: find.byType(LinearProgressIndicator)), findsOneWidget);
        UserScope.instance.selectForTesting('completion-b');
        await tester.pumpAndSettle();
        expect(starter, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Future Writing and Shadowing remain unavailable on Profile $width dark=$dark',
          (tester) async {
        await tester.runAsync(() async {
          await seed();
          await seedFutureWriting();
          await seedFutureShadowing();
        });
        final before = await tester.runAsync(completionBytes);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final router = GoRouter(
            initialLocation: '/profile/progress', routes: userRoutes);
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
        final writing =
            find.byKey(const ValueKey('learning-progress-Writing tự luyện'));
        final elapsed = Stopwatch()..start();
        while (writing.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        for (final name in ['Shadowing', 'Writing tự luyện']) {
          final row = find.byKey(ValueKey('learning-progress-$name'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(
              find.descendant(
                  of: row, matching: find.text('Chưa đọc được dữ liệu')),
              findsOneWidget);
          expect(
              find.descendant(
                  of: row, matching: find.byType(LinearProgressIndicator)),
              findsNothing);
        }
        final roulette =
            find.byKey(const ValueKey('learning-progress-Speaking Roulette'));
        await tester.ensureVisible(roulette);
        await tester.pumpAndSettle();
        expect(
            find.descendant(
                of: roulette,
                matching: find.text(
                    '1/${SpeakingMockData.rouletteCards.length} câu Roulette hiện hành đã xác nhận')),
            findsOneWidget);
        expect(await tester.runAsync(completionBytes), before);
        UserScope.instance.selectForTesting('completion-b');
        await tester.pumpAndSettle();
        expect(writing, findsNothing);
        UserScope.instance.selectForTesting('completion-a');
        await tester.pumpAndSettle();
        expect(writing, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Completion-only rows on actual Profile at $width dark=$dark',
          (tester) async {
        await tester.runAsync(seed);
        final shadowingTotal = await tester.runAsync(currentShadowingTotal);
        expect(shadowingTotal, isNotNull);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final router = GoRouter(initialLocation: '/profile/progress', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
        ));
        final writing = find.byKey(const ValueKey('learning-progress-Writing tự luyện'));
        final elapsed = Stopwatch()..start();
        while (writing.evaluate().isEmpty && elapsed.elapsed < const Duration(seconds: 6)) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        for (final (label, expected) in [
          ('Speaking', '1 câu trả lời gốc đã xác nhận trên thiết bị · Chưa xác định tổng'),
          ('Speaking Roulette', '1/${SpeakingMockData.rouletteCards.length} câu Roulette hiện hành đã xác nhận'),
          ('Shadowing', '1/$shadowingTotal câu Shadowing đã xác nhận trên thiết bị'),
          ('Writing tự luyện', '1/${currentOriginalWritingPromptFingerprints.length} đề đã xác nhận hoàn thành trên thiết bị'),
        ]) {
          final row = find.byKey(ValueKey('learning-progress-$label'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(find.descendant(of: row, matching: find.text(expected)), findsOneWidget);
          if (label == 'Speaking Roulette') {
            await capture(tester, '${width.toInt()}-${dark ? 'dark' : 'light'}-speaking');
          }
          if (label == 'Shadowing') {
            await capture(tester, '${width.toInt()}-${dark ? 'dark' : 'light'}-shadowing');
          }
          if (label == 'Writing tự luyện') {
            await capture(tester, '${width.toInt()}-${dark ? 'dark' : 'light'}-writing');
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
