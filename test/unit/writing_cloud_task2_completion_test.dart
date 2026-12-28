import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_task2_completion.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';

const _key = 'writing.cloud_task2_completion.v1';
const _id = 'task2-fixture';
Map<String, dynamic> _source(String promptText) => {
      'id': _id,
      'taskType': 'task2',
      'category': 'opinion',
      'categoryLabel': 'Opinion',
      'title': 'Task 2 fixture',
      'promptText': promptText,
      'minWords': 250,
      'timeMinutes': 40,
      'sampleEssayBand8': '',
      'usefulVocab': [],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late SupabaseClient client;
  late WritingCatalogRepository catalog;
  late WritingTask2CompletionRepository repository;
  late String source;
  late bool offline;
  late bool changePublicationDuringLessons;
  late bool releaseReady;
  late DateTime now;
  final essay = List.filled(250, 'English').join(' ');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('writer-a');
    source = 'Exact source prompt.';
    offline = false;
    changePublicationDuringLessons = false;
    releaseReady = true;
    now = DateTime.utc(2026, 12, 28, 15);
    client = SupabaseClient('https://task2-fixture.invalid', 'test-public',
        httpClient: MockClient((request) async {
      if (offline) {
        return http.Response('{"message":"offline"}', 503,
            request: request, headers: {'content-type': 'application/json'});
      }
      final Object body;
      if (request.url.path.endsWith('/courses')) {
        body = [{
          'id': 'fixture',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': releaseReady ? 'ready' : 'revoked',
            'usage': 'reference_study',
            'lesson_count': 1,
          }),
        }];
      } else {
        if (changePublicationDuringLessons) releaseReady = false;
        body = [{
          'id': 'row',
          'order_index': 0,
          'content': jsonEncode({
            'format': 'studydeck.catalog.lesson.v1',
            'kind': 'writing_prompts',
            'external_id': _id,
            'payload': _source(source),
          }),
        }];
      }
      return http.Response(jsonEncode(body), 200, request: request,
          headers: {'content-type': 'application/json'});
    }));
    catalog = WritingCatalogRepository(client: client);
    repository = WritingTask2CompletionRepository(
        lease: scope.capture(), catalogue: catalog, clock: () => now);
  });
  tearDown(() async {
    scope.dispose();
    await client.dispose();
  });


  test('Profile counts exact current Task 2 confirmations, not retired versions',
      () async {
    now = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    final profile = CompletionProfileRepository(lease: scope.capture());
    Future<ProfileCoverageEvidence> coverage() =>
        profile.readCurrentWritingTask2(repository: repository);
    var current = await coverage();
    expect(current.state, RoadmapProgressState.measured);
    expect(current.completed, 0);
    expect(current.total, 1);
    expect(current.fraction, 0);
    final before = WritingPrompt.fromJson(_source(source));
    await repository.confirm(before, essay: essay);
    current = await coverage();
    expect(current.completed, 1);
    expect(current.total, 1);
    // A fresh read sees the revision even if the screen cached the old prompt.
    await repository.verifiedFingerprint(before);
    source = 'New current prompt version.';
    current = await coverage();
    expect(current.completed, 0);
    expect(current.total, 1);
    expect(await repository.read(), hasLength(1));
    final revised = WritingPrompt.fromJson(_source(source));
    await repository.confirm(revised, essay: essay);
    current = await coverage();
    expect(current.completed, 1);
    expect(current.total, 1);
    expect(await repository.read(), hasLength(2));
    releaseReady = false;
    current = await coverage();
    expect(current.state, RoadmapProgressState.readFailed);
    expect(current.total, isNull);
    expect(current.fraction, isNull);
    expect(await repository.read(), hasLength(2));
    scope.selectForTesting('writer-b');
    scope.selectForTesting('writer-a');
    await expectLater(coverage(), throwsA(isA<UserScopeException>()));
  });

  test('Future current Task 2 receipt is not measured progress', () async {
    now = DateTime.now().toUtc().add(const Duration(days: 1));
    await repository.confirm(WritingPrompt.fromJson(_source(source)), essay: essay);
    final profile = CompletionProfileRepository(lease: scope.capture());
    final current = await profile.readCurrentWritingTask2(repository: repository);
    expect(current.state, RoadmapProgressState.readFailed);
    expect(current.completed, isNull);
    expect(current.fraction, isNull);
  });

  test('practice word eligibility ignores punctuation and digit-only tokens', () {
    expect(countCloudTask2PracticeWords(' ... 123 !! '), 0);
    expect(countCloudTask2PracticeWords("One can't well-known tiếng 3.14"), 4);
  });

  test('published exact prompt only, immutable first receipt and no draft/grade', () async {
    final canonical = WritingPrompt.fromJson(_source(source));
    final altered = WritingPrompt.fromJson(_source('Other prompt.'));
    expect(await repository.verifiedFingerprint(altered), isNull);
    expect(await repository.verifiedFingerprint(canonical),
        writingTask2PromptFingerprint(canonical));
    await expectLater(repository.confirm(altered, essay: essay),
        throwsA(isA<WritingTask2SourceUnavailable>()));
    await expectLater(repository.confirm(canonical, essay: List.filled(260, '!').join(' ')),
        throwsArgumentError);
    expect(await repository.read(), isEmpty);
    final first = await repository.confirm(canonical, essay: essay);
    now = now.add(const Duration(minutes: 10));
    final duplicate = await repository.confirm(canonical, essay: essay);
    expect(duplicate.confirmedAt, first.confirmedAt);
    expect((await repository.read()).length, 1);
    final storage = UserScopedStorage(scope: scope);
    final raw = await storage.run(() async => (await storage.open()).getString(_key));
    final row = (jsonDecode(raw!) as List).single as Map;
    expect(row.keys.toSet(), {'origin','promptId','contentFingerprint','confirmedAt'});
    expect(row['origin'], 'cloud_task2_local_completion_v1');
    expect(raw, isNot(contains(essay)));
  });

  test('changed catalogue prompt retires old current identity but preserves its receipt', () async {
    final before = WritingPrompt.fromJson(_source(source));
    // Populate the regular screen cache explicitly; fresh confirm never does.
    expect(await repository.verifiedFingerprint(before),
        writingTask2PromptFingerprint(before));
    final old = await repository.confirm(before, essay: essay);
    source = 'Revised current prompt.';
    // Do not clear the shared screen catalogue cache.
    expect(await repository.verifiedFingerprint(before), old.contentFingerprint);
    await expectLater(repository.confirm(before, essay: essay),
        throwsA(isA<WritingTask2SourceUnavailable>()));
    final after = WritingPrompt.fromJson(_source(source));
    final current = await repository.currentCatalogueFingerprints(refresh: true);
    expect(current[_id], isNot(old.contentFingerprint));
    expect(await repository.read(), hasLength(1));
    final updated = await repository.confirm(after, essay: essay);
    expect(updated.contentFingerprint, current[_id]);
    expect(await repository.read(), hasLength(2));
  });

  test('unavailable catalogue and owner generation changes do not write', () async {
    final canonical = WritingPrompt.fromJson(_source(source));
    offline = true;
    await expectLater(repository.confirm(canonical, essay: essay),
        throwsA(isA<WritingTask2SourceUnavailable>()));
    expect(await repository.read(), isEmpty);
    offline = false;
    scope.selectForTesting('writer-b');
    await expectLater(repository.confirm(canonical, essay: essay),
        throwsA(isA<UserScopeException>()));
    final other = WritingTask2CompletionRepository(
        lease: scope.capture(), catalogue: catalog);
    expect(await other.read(), isEmpty);
    scope.selectForTesting('writer-a');
    await expectLater(repository.read(), throwsA(isA<UserScopeException>()));
    expect(await WritingTask2CompletionRepository(
      lease: scope.capture(), catalogue: catalog,
    ).read(), isEmpty);
    scope.selectForTesting(null);
    final guest = WritingTask2CompletionRepository(
      lease: scope.capture(), catalogue: catalog,
    );
    await expectLater(guest.confirm(canonical, essay: essay),
        throwsA(isA<UserScopeException>()));
  });

  test('fresh publication changes during paged read cannot leave a receipt', () async {
    final canonical = WritingPrompt.fromJson(_source(source));
    final initial = await repository.verifiedFingerprint(canonical);
    expect(initial, isNotNull);
    changePublicationDuringLessons = true;
    await expectLater(repository.confirm(canonical, essay: essay),
        throwsA(isA<WritingTask2SourceUnavailable>()));
    expect(await repository.read(), isEmpty);
    // A fresh decision must not overwrite or reuse the screen cache.
    expect(await repository.verifiedFingerprint(canonical), initial);
    await expectLater(repository.verifiedFingerprint(canonical, refresh: true),
        throwsFormatException);
  });

  test('malformed receipt data fails closed, never silently overwritten', () async {
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async => (await storage.open()).setString(_key, '["bad"]'));
    await expectLater(repository.read(), throwsFormatException);
    final prompt = WritingPrompt.fromJson(_source(source));
    await expectLater(repository.confirm(prompt, essay: essay), throwsFormatException);
    expect(await storage.run(() async => (await storage.open()).getString(_key)), '["bad"]');
  });
}
