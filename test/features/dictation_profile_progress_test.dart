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

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile retained Dictation progress at $width dp',
        (tester) async {
      profileEntry = true;
      await tester.runAsync(() async {
        await DictationScoreRepository().record(_score('one', 'exercise', 1));
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final router = GoRouter(
          initialLocation: '/profile/progress', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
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
      expect(tester.takeException(), isNull);
    });
  }
}
