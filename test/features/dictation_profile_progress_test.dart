import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

DictationPracticeScore _score(String id, String exerciseId, int day,
        {bool complete = true}) =>
    DictationPracticeScore(
      attemptId: id,
      exerciseId: exerciseId,
      exactCount: 0,
      checkedCount: complete ? 2 : 1,
      totalCount: 2,
      wordMatchRatio: 0,
      completedAt: DateTime.utc(2026, 12, day),
    );

Future<RoadmapSectionProgress> _progress(MaterialProgressRepository repo) async =>
    (await repo.loadRoadmapProgress())[RoadmapSection.dictation];

DictationPracticeScore _originalScore(
  String id, DictationExercise exercise, int day, {
  required int checked,
  String? fingerprint,
  bool legacy = false,
  DateTime? at,
}) =>
    DictationPracticeScore(
      attemptId: id,
      exerciseId: exercise.id,
      exactCount: 0,
      checkedCount: checked,
      totalCount: exercise.sentences.length,
      wordMatchRatio: 0,
      completedAt: at ?? DateTime.utc(2026, 12, day),
      contentFingerprint: legacy
          ? null
          : fingerprint ?? dictationExerciseFingerprint(exercise),
    );

MaterialProgressRepository _authoredRepository() =>
    MaterialProgressRepository(loadIpa: false, includeOriginalPractice: true);

Future<ProfileCoverageEvidence> _authored(MaterialProgressRepository repo) async =>
    (await repo.loadRoadmapProgress()).authoredDictation!;

Future<String?> _raw() async {
  final storage = UserScopedStorage();
  return storage.run(
      () async => (await storage.open()).getString(DictationScoreRepository.key));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  final requests = <Uri>[];
  var profileEntry = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-progress-a');
    requests.clear();
    profileEntry = false;
    client = SupabaseClient('https://dictation.invalid', 'fixture', httpClient:
        MockClient((request) async {
      expect(request.method, 'GET');
      requests.add(request.url);
      return http.Response('{}', 503);
    }));
    ListeningService.overrideForTesting = ListeningService(client: client);
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
    await client.dispose();
    // The local Dictation count must never trigger its own catalog or sync.
    // Only the separate current IPA metadata is attempted on Profile.
    if (profileEntry) {
      expect(requests, hasLength(1));
      expect(requests.single.path, endsWith('/ipa_categories'));
      expect(requests.single.queryParameters['select'], 'id,total_questions');
      expect(requests.single.queryParameters['limit'], '65');
    } else {
      expect(requests, isEmpty);
    }
  });

  test('retained full first-check receipts count each exercise once, not scores',
      () async {
    final ledger = DictationScoreRepository();
    await ledger.record(_score('first', 'one', 1));
    await ledger.record(_score('retry', 'one', 2, complete: false));
    await ledger.record(_score('repeat', 'one', 3));
    await ledger.record(_score('other', 'two', 4));
    await ledger.record(_score('partial', 'three', 5, complete: false));
    final before = await _raw();
    final repo = MaterialProgressRepository();
    final result = await _progress(repo);
    expect(result.state, RoadmapProgressState.countOnly);
    expect(result.completed, 2);
    expect(result.fraction, isNull);
    expect(await _raw(), before);
  });

  test('bounded receipt history never implies lifetime or catalog progress',
      () async {
    final ledger = DictationScoreRepository();
    await ledger.record(_score('old-full', 'evicted', 1));
    for (var day = 2; day <= 21; day++) {
      await ledger.record(_score('partial-$day', 'partial-$day', day,
          complete: false));
    }
    expect(await ledger.readHistory(), hasLength(20));
    final repo = MaterialProgressRepository();
    final result = await _progress(repo);
    expect(result.state, RoadmapProgressState.countOnly);
    expect(result.completed, 0);
    expect(result.total, isNull);
    expect(result.fraction, isNull);
  });

  test('owner switch and malformed mixed receipt data cannot look like zero',
      () async {
    final ledger = DictationScoreRepository();
    await ledger.record(_score('full', 'one', 1));
    final repo = MaterialProgressRepository();
    expect((await _progress(repo)).completed, 1);
    UserScope.instance.selectForTesting('dictation-progress-b');
    await expectLater(_progress(repo), throwsA(isA<UserScopeException>()));
    expect((await _progress(MaterialProgressRepository())).completed, 0);
    UserScope.instance.selectForTesting('dictation-progress-a');
    await expectLater(_progress(repo), throwsA(isA<UserScopeException>()));
    final storage = UserScopedStorage();
    final mixed = jsonEncode([
      _score('valid', 'one', 1).toJson(),
      {..._score('bad', 'two', 2).toJson(), 'checkedCount': 3},
    ]);
    await storage.run(() async =>
        (await storage.open()).setString(DictationScoreRepository.key, mixed));
    final result = await _progress(MaterialProgressRepository());
    expect(result.state, RoadmapProgressState.readFailed);
    expect(result.completed, isNull);
    expect(await _raw(), mixed);
  });

  test('authored latest exact checks are separate from retained historical completions',
      () async {
    final exercises = DictationOriginalPractice.exercises;
    final ledger = DictationScoreRepository();
    await ledger.record(_originalScore('station-full', exercises[0], 1, checked: 5));
    await ledger.record(_originalScore('station-latest', exercises[0], 2, checked: 2));
    await ledger.record(_originalScore('campus', exercises[1], 3, checked: 3));
    await ledger.record(_score('historical', 'other', 4));
    final before = await _raw();
    final progress = await _authoredRepository().loadRoadmapProgress();
    final original = progress.authoredDictation!;
    expect(original.state, RoadmapProgressState.measured);
    expect(original.completed, 5);
    expect(original.total, 15);
    expect(original.fraction, 5 / 15);
    expect(progress[RoadmapSection.dictation].completed, 2);
    expect(progress[RoadmapSection.dictation].fraction, isNull);
    // Ordinary Home/Roadmap does not request the separate projection.
    expect((await MaterialProgressRepository(loadIpa: false)
        .loadRoadmapProgress()).authoredDictation, isNull);
    expect(await _raw(), before);
  });

  test('newer incompatible, tied and future receipts never synthesize coverage',
      () async {
    final exercises = DictationOriginalPractice.exercises;
    final ledger = DictationScoreRepository();
    await ledger.record(_originalScore('station-old', exercises[0], 1, checked: 5));
    await ledger.record(_originalScore('station-changed', exercises[0], 2,
        checked: 3, fingerprint: 'a' * 64));
    await ledger.record(_originalScore('market-a', exercises[2], 3, checked: 5));
    await ledger.record(_originalScore('market-b', exercises[2], 3, checked: 1));
    await ledger.record(_originalScore('campus-exact', exercises[1], 4, checked: 4));
    final before = await _raw();
    final repo = _authoredRepository();
    final lowerBound = await _authored(repo);
    expect(lowerBound.state, RoadmapProgressState.countOnly);
    expect(lowerBound.completed, 4);
    expect(lowerBound.total, isNull);
    expect(lowerBound.fraction, isNull);
    expect(await _raw(), before);
    await ledger.record(_originalScore('campus-future', exercises[1], 5,
        checked: 5, at: DateTime.now().toUtc().add(const Duration(days: 2))));
    final unknown = await _authored(repo);
    expect(unknown.state, RoadmapProgressState.notTracked);
    expect(unknown.completed, isNull);
    expect(unknown.fraction, isNull);
  });

  test('full retained cap cannot prove missing current themes are unstarted',
      () async {
    final exercises = DictationOriginalPractice.exercises;
    final ledger = DictationScoreRepository();
    for (var day = 1; day <= DictationScoreRepository.historyLimit; day++) {
      await ledger.record(_score('history-$day', 'old-$day', day,
          complete: false));
    }
    final repo = _authoredRepository();
    final unknown = await _authored(repo);
    expect(unknown.state, RoadmapProgressState.notTracked);
    expect(unknown.completed, isNull);
    expect(unknown.fraction, isNull);
    await ledger.record(_originalScore('station', exercises[0], 21, checked: 2));
    final lowerBound = await _authored(repo);
    expect(lowerBound.state, RoadmapProgressState.countOnly);
    expect(lowerBound.completed, 2);
    expect(lowerBound.fraction, isNull);
    await ledger.record(_originalScore('campus', exercises[1], 22, checked: 5));
    await ledger.record(_originalScore('market', exercises[2], 23, checked: 3));
    expect(await ledger.readHistory(), hasLength(DictationScoreRepository.historyLimit));
    final measured = await _authored(repo);
    expect(measured.state, RoadmapProgressState.measured);
    expect(measured.completed, 10);
    expect(measured.total, 15);
  });

  test('authored zero is measured only on readable non-full cache; stale and corrupt fail',
      () async {
    final repo = _authoredRepository();
    final empty = await _authored(repo);
    expect(empty.completed, 0);
    expect(empty.total, 15);
    expect(empty.fraction, 0);
    final exercise = DictationOriginalPractice.exercises.first;
    final ledger = DictationScoreRepository();
    await ledger.record(_originalScore('legacy', exercise, 1,
        checked: 5, legacy: true));
    final legacy = await _authored(repo);
    expect(legacy.state, RoadmapProgressState.notTracked);
    expect(legacy.completed, isNull);
    UserScope.instance.selectForTesting('dictation-progress-b');
    await expectLater(_authored(repo), throwsA(isA<UserScopeException>()));
    expect((await _authored(_authoredRepository())).completed, 0);
    UserScope.instance.selectForTesting('dictation-progress-a');
    await expectLater(_authored(repo), throwsA(isA<UserScopeException>()));
    final storage = UserScopedStorage();
    final mixed = jsonEncode([
      _originalScore('valid', exercise, 1, checked: 3).toJson(),
      {..._score('bad-original', 'old', 2).toJson(), 'checkedCount': 9},
    ]);
    await storage.run(() async =>
        (await storage.open()).setString(DictationScoreRepository.key, mixed));
    final invalid = await _authored(_authoredRepository());
    expect(invalid.state, RoadmapProgressState.readFailed);
    expect(invalid.completed, isNull);
    expect(await _raw(), mixed);
  });

  for (final hasKnown in [false, true]) {
    testWidgets('Profile authored uncertain coverage stays without bar known=$hasKnown',
        (tester) async {
      profileEntry = true;
      final exercises = DictationOriginalPractice.exercises;
      await tester.runAsync(() async {
        final ledger = DictationScoreRepository();
        await ledger.record(_originalScore('changed', exercises[0], 2,
            checked: 5, fingerprint: 'a' * 64));
        if (hasKnown) {
          await ledger.record(_originalScore('known', exercises[1], 3, checked: 2));
        }
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 844);
      addTearDown(tester.view.reset);
      final router = GoRouter(
          initialLocation: '/profile/progress', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      final authored = find.byKey(const ValueKey('learning-progress-Chép chính tả tự luyện'));
      await tester.ensureVisible(authored);
      await tester.pumpAndSettle();
      expect(find.descendant(of: authored, matching: find.text(
        hasKnown
            ? '2 câu đã kiểm tra ở lượt gần nhất còn lưu mỗi chủ đề · Chưa đủ dữ liệu để tính tiến độ'
            : 'Chưa đủ dữ liệu lượt còn lưu để tính tiến độ',
      )), findsOneWidget);
      expect(find.descendant(of: authored,
          matching: find.byType(LinearProgressIndicator)), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
    testWidgets('Profile retained and authored Dictation progress at $width $brightness',
        (tester) async {
      profileEntry = true;
      await tester.runAsync(() async {
        final ledger = DictationScoreRepository();
        await ledger.record(_score('one', 'exercise', 1));
        await ledger.record(_originalScore('current',
            DictationOriginalPractice.exercises.first, 2, checked: 2));
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final router = GoRouter(
          initialLocation: '/profile/progress', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: brightness == Brightness.light
            ? AppTheme.lightTheme : AppTheme.darkTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('learning-progress-Chép chính tả'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(find.descendant(of: row, matching: find.text(
        '1 bài đã kiểm đủ câu trong tối đa 20 lượt còn lưu · Chưa xác định tổng',
      )), findsOneWidget);
      expect(find.descendant(of: row,
          matching: find.byType(LinearProgressIndicator)), findsNothing);
      final authored = find.byKey(const ValueKey('learning-progress-Chép chính tả tự luyện'));
      await tester.ensureVisible(authored);
      await tester.pumpAndSettle();
      expect(find.descendant(of: authored, matching: find.text(
        '2/15 câu đã kiểm tra ở lượt gần nhất còn lưu mỗi chủ đề',
      )), findsOneWidget);
      final bar = find.descendant(of: authored,
          matching: find.byType(LinearProgressIndicator));
      expect(tester.widget<LinearProgressIndicator>(bar).value, 2 / 15);
      UserScope.instance.selectForTesting('dictation-progress-b');
      await tester.pumpAndSettle();
      expect(authored, findsNothing);
      expect(row, findsNothing);
      expect(tester.takeException(), isNull);
    });
    }
  }
}
