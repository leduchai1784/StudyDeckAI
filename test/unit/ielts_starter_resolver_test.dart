import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/ielts_starter_resolver.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';

String release(int total, {String state = 'ready'}) => jsonEncode({
      'format': 'studydeck.catalog.release.v1',
      'state': state,
      'lesson_count': total,
    });

VocabularyTopicSummary summary(int index, String releaseDescription,
        {VocabularyCollection collection = VocabularyCollection.ieltsLegacy,
        String course = 'legacy-course',
        String? lesson}) =>
    VocabularyTopicSummary(
      collection: collection,
      courseId: course,
      lessonId: lesson ?? 'lesson-$index',
      title: 'IELTS topic $index',
      orderIndex: index,
      releaseDescription: releaseDescription,
    );

VocabularyCatalogPage page(List<VocabularyTopicSummary> rows,
        int total, String releaseDescription, {int? next}) =>
    VocabularyCatalogPage(
      items: rows,
      totalTopics: total,
      nextOffset: next,
      releaseDescription: releaseDescription,
    );

Map<String, dynamic> topic(VocabularyTopicSummary summary,
        {bool preview = false, String? status}) =>
    {
      'id': 'IELTS_TOPIC_${summary.orderIndex}',
      'title': summary.title,
      'catalog_collection': summary.collection.name,
      'catalog_course_id': summary.courseId,
      'catalog_lesson_id': summary.lessonId,
      'catalog_preview': preview,
      'catalog_owner_approved': false, // playable legacy ready, not expert claim
      'words': [
        {
          'id': 101,
          'title': 'Fixture word',
          'viword': 'Nghĩa fixture',
          if (status != null) 'review_status': status,
        }
      ],
    };

void main() {
  late UserScope scope;
  setUp(() {
    scope = UserScope.forTesting();
    scope.selectForTesting('ielts-fixture-owner');
  });
  tearDown(() => scope.dispose());

  test('first eligible ready legacy topic returns exact summary without reading later details',
      () async {
    final identity = release(3);
    final rows = [
      for (var i = 0; i < 3; i++) summary(i, identity),
    ];
    var pageReads = 0;
    final details = <String>[];
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (offset) async {
        expect(offset, 0);
        pageReads++;
        return page(rows, 3, identity);
      },
      readTopic: (row) async {
        details.add(row.lessonId);
        return topic(row);
      },
    );
    final result = await resolver.resolve();
    expect(result?.id, 'IELTS_TOPIC_0');
    expect(result?.title, rows[0].title);
    expect(result?.route, '/ielts-topic');
    expect(result?.extra, same(rows[0]));
    expect((result!.extra as VocabularyTopicSummary).cefrLevel, isNull);
    expect(pageReads, 1);
    expect(details, ['lesson-0']);
  });

  test('reject preview, pending, invalid word/meaning, wrong identity; then choose verified topic',
      () async {
    final identity = release(7);
    final rows = [for (var i = 0; i < 7; i++) summary(i, identity)];
    final visited = <int>[];
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (_) async => page(rows, 7, identity),
      readTopic: (row) async {
        final i = row.orderIndex;
        visited.add(i);
        final payload = topic(row, preview: i == 0,
            status: i == 1 ? 'pending_review' : i == 2 ? 'unknown' : null);
        if (i == 3) {
          payload['catalog_lesson_id'] = 'different-lesson';
        } else if (i == 4) {
          payload['words'] = [
            {'id': 101, 'title': 'Missing meaning'},
          ];
        } else if (i == 5) {
          final words = payload['words'] as List;
          words.add(Map<String, dynamic>.from(words.first as Map));
        }
        return payload;
      },
    );
    expect((await resolver.resolve())?.extra, same(rows.last));
    expect(visited, [0, 1, 2, 3, 4, 5, 6]);
  });

  test('empty catalog and no eligible detail abstain without inventing a target',
      () async {
    final zero = release(0);
    var details = 0;
    final empty = IeltsStarterResolver(
      scope: scope,
      readPage: (_) async => page([], 0, zero),
      readTopic: (row) async {
        details++;
        return topic(row);
      },
    );
    expect(await empty.resolve(), isNull);
    expect(details, 0);
    final identity = release(2);
    final rows = [summary(0, identity), summary(1, identity)];
    final unavailable = IeltsStarterResolver(
      scope: scope,
      readPage: (_) async => page(rows, 2, identity),
      readTopic: (row) async {
        details++;
        if (row.orderIndex == 0) throw StateError('not accessible');
        return topic(row, status: 'rejected');
      },
    );
    expect(await unavailable.resolve(), isNull);
    expect(details, 2);
  });

  test('non-ready, preview collection, duplicate identity or changed cursor makes no detail query',
      () async {
    final ready = release(2);
    final pending = release(2, state: 'pending_review');
    final candidates = [
      page([summary(0, pending), summary(1, pending)], 2, pending),
      page([
        summary(0, ready, collection: VocabularyCollection.ieltsOpen),
        summary(1, ready),
      ], 2, ready),
      page([
        summary(0, ready),
        summary(1, ready, lesson: 'lesson-0'),
      ], 2, ready),
      page([summary(0, ready)], 2, ready, next: 2),
    ];
    var details = 0;
    for (final candidate in candidates) {
      final resolver = IeltsStarterResolver(
        scope: scope,
        readPage: (_) async => candidate,
        readTopic: (row) async {
          details++;
          return topic(row);
        },
      );
      expect(await resolver.resolve(), isNull);
    }
    expect(details, 0);
  });

  test('changed release while paging cannot be accepted', () async {
    final firstRelease = release(2);
    final changed = jsonEncode({
      ...(jsonDecode(firstRelease) as Map<String, dynamic>),
      'revision': 2,
    });
    final visited = <int>[];
    final details = <int>[];
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (offset) async {
        visited.add(offset);
        if (offset == 0) {
          return page([summary(0, firstRelease)], 2, firstRelease, next: 1);
        }
        return page([summary(1, changed)], 2, changed);
      },
      readTopic: (row) async {
        details.add(row.orderIndex);
        return topic(row, preview: row.orderIndex == 0);
      },
    );
    expect(await resolver.resolve(), isNull);
    expect(visited, [0, 1]);
    expect(details, [0]); // Not even hydrate the changed release.
  });

  test('guest and switched owner cannot receive a starter', () async {
    final identity = release(1);
    final row = summary(0, identity);
    final started = Completer<void>();
    final pending = Completer<VocabularyCatalogPage>();
    var pages = 0, details = 0;
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (_) {
        pages++;
        started.complete();
        return pending.future;
      },
      readTopic: (row) async {
        details++;
        return topic(row);
      },
    );
    scope.selectForTesting(null);
    expect(await resolver.resolve(), isNull);
    expect(pages, 0);
    scope.selectForTesting('owner-a');
    final oldLookup = resolver.resolve();
    await started.future;
    scope.selectForTesting('owner-b');
    scope.selectForTesting('owner-a');
    pending.complete(page([row], 1, identity));
    expect(await oldLookup, isNull);
    expect(pages, 1);
    expect(details, 0);
  });

  test('switched owner while loading detail cannot receive it', () async {
    final identity = release(1);
    final row = summary(0, identity);
    final started = Completer<void>();
    final pending = Completer<Map<String, dynamic>>();
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (_) async => page([row], 1, identity),
      readTopic: (_) {
        started.complete();
        return pending.future;
      },
    );
    final oldLookup = resolver.resolve();
    await started.future;
    scope.selectForTesting('other-owner');
    pending.complete(topic(row));
    expect(await oldLookup, isNull);
  });

  test('shared lookup deadline expires without starting a late detail', () async {
    final identity = release(1);
    final row = summary(0, identity);
    final pending = Completer<VocabularyCatalogPage>();
    var details = 0;
    final resolver = IeltsStarterResolver(
      scope: scope,
      maxWait: const Duration(seconds: 2),
      readPage: (_) => pending.future,
      readTopic: (row) async {
        details++;
        return topic(row);
      },
    );
    final result = await resolver.resolve(
        sharedDeadline: PracticeReviewDeadline(const Duration(milliseconds: 40)));
    expect(result, isNull);
    pending.complete(page([row], 1, identity));
    await Future<void>.delayed(Duration.zero);
    expect(details, 0);
  });

  test('bounded lookup does not hydrate every topic when none are eligible', () async {
    final identity = release(11);
    final rows = [for (var i = 0; i < 11; i++) summary(i, identity)];
    var pages = 0, details = 0;
    final resolver = IeltsStarterResolver(
      scope: scope,
      readPage: (_) async {
        pages++;
        return page(rows, 11, identity);
      },
      readTopic: (row) async {
        details++;
        return topic(row, preview: true);
      },
    );
    expect(await resolver.resolve(), isNull);
    expect(pages, 1);
    expect(details, 10);
  });
}
