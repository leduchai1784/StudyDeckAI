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
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/ipa_evidence_fixtures.dart';
import '../support/ipa_practice_fixtures.dart' show pair;

IpaPracticeAttempt _short() => IpaPracticeAttempt(
      id: 'short',
      categoryId: pair.id,
      questionIds: const ['q1'],
      answers: const {'q1': 'bed'},
      targetWords: const {'q1': 'bad'},
      cursor: 0,
      startedAt: DateTime.utc(2026, 1, 1),
      completedAt: DateTime.utc(2026, 1, 1, 1),
    );

Future<String> _seed(List<IpaPracticeAttempt> rows) async {
  final storage = UserScopedStorage();
  final raw = jsonEncode({
    'version': 1,
    'attempts': [for (final row in rows) entry(row)],
  });
  await storage.run(
      () async => (await storage.open()).setString('ipa_practice_v1', raw));
  return raw;
}

Future<MaterialModuleProgress> _listening(MaterialProgressRepository repo) async =>
    (await repo.load()).modules.singleWhere(
        (module) => module.module == MaterialModule.listening);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  var requests = 0;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('owner-a');
    requests = 0;
    client = SupabaseClient('https://ipa.invalid', 'fixture', httpClient:
        MockClient((_) async {
      requests++;
      return http.Response('{}', 503);
    }));
    ListeningService.overrideForTesting = ListeningService(client: client);
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
    await client.dispose();
    expect(requests, 0);
  });

  for (final full in [false, true]) {
    test('IPA original full=$full preserves score but cannot prove current coverage',
        () async {
      final row = full ? attempt('full', 1, zero: true) : _short();
      expect(row.matches(pair), isTrue);
      expect(row.questionIds.length == pair.questions.length, full);
      final raw = await _seed([row, attempt('review', 2, parentId: row.id)]);
      final repo = MaterialProgressRepository();
      final activity = (await _listening(repo)).activities.single;
      expect(activity.id, row.id);
      expect(activity.canOpen, isTrue);
      expect(activity.finished, isFalse);
      expect(activity.fraction, isNull);
      final ipa = (await repo.loadRoadmapProgress())[RoadmapSection.ipa];
      expect(ipa.state, RoadmapProgressState.notTracked);
      expect(ipa.completed, isNull);
      final history = IpaProgressService();
      addTearDown(history.dispose);
      await history.load(synchronize: false);
      expect(history.localPracticeHistory.single.correct, 0);
      expect(history.localPracticeHistory.single.total, row.questionIds.length);
      final storage = UserScopedStorage();
      expect(await storage.run(
          () async => (await storage.open()).getString('ipa_practice_v1')), raw);
    });
  }

  test('IPA unfinished original remains accessible, stale owner cannot read',
      () async {
    await _seed([attempt('draft', 3, completed: false)]);
    final repo = MaterialProgressRepository();
    final draft = (await repo.load()).continuing.single;
    expect(draft.id, 'draft');
    expect(draft.position, 1);
    expect(draft.canOpen, isTrue);
    UserScope.instance.selectForTesting('owner-b');
    await expectLater(repo.load(), throwsA(isA<UserScopeException>()));
    final other = MaterialProgressRepository();
    expect((await _listening(other)).activities, isEmpty);
    expect((await other.loadRoadmapProgress())[RoadmapSection.ipa].completed,
        isNull);
    UserScope.instance.selectForTesting('owner-a');
    await expectLater(repo.loadRoadmapProgress(), throwsA(isA<UserScopeException>()));
  });

  test('Malformed local IPA history remains a read error', () async {
    final storage = UserScopedStorage();
    await storage.run(
        () async => (await storage.open()).setString('ipa_practice_v1', '{'));
    final repo = MaterialProgressRepository();
    expect((await _listening(repo)).error, isNotNull);
    expect((await repo.loadRoadmapProgress())[RoadmapSection.ipa].state,
        RoadmapProgressState.readFailed);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('IPA Profile progress and historical detail at $width',
        (tester) async {
      await tester.runAsync(() => _seed([_short()]));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final router = GoRouter(initialLocation: '/profile/progress', routes: userRoutes);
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
      final row = find.byKey(const ValueKey('learning-progress-Phân biệt âm IPA'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(find.descendant(of: row,
          matching: find.text('Chưa theo dõi tiến độ tổng')), findsOneWidget);
      router.go('/profile/roadmap/listening/short');
      await tester.pumpAndSettle();
      expect(find.text('Phân biệt âm IPA · pair'), findsOneWidget);
      expect(find.text('100%'), findsNothing);
      expect(find.text('Hoàn thành'), findsNothing);
      expect(find.textContaining('1/1 câu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
