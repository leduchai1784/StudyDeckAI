import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';

void main() {
  const checkpoint = GrammarStudyCheckpoint(
    lessonId: 'lesson',
    subtopicId: 'section',
    title: 'Ngữ pháp · Phần một',
  );

  String draft({bool submitted = false, bool finished = false}) => jsonEncode({
        'section': {
          'answers': {'0': 1},
          'content': 'fixture',
          'position': 1,
          'submitted': submitted,
          'finished': finished,
        },
      });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('grammar-checkpoint-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('does not create a checkpoint for an empty draft', () async {
    final repo = GrammarStudyCheckpointRepository();
    await repo.saveDraft(lessonId: 'lesson', snapshot: '{}', active: checkpoint);
    expect(await repo.load(), isNull);
  });

  test('resume pointer is private and is removed on submission', () async {
    final repo = GrammarStudyCheckpointRepository();
    await repo.saveDraft(
      lessonId: 'lesson',
      snapshot: draft(),
      active: checkpoint,
    );
    expect((await repo.load())?.subtopicId, 'section');
    await repo.discard('lesson', 'unrelated');
    expect((await repo.load())?.title, checkpoint.title);
    UserScope.instance.selectForTesting('another-owner');
    expect(await repo.load(), isNull);
    expect(await GrammarStudyCheckpointRepository().load(), isNull);
    UserScope.instance.selectForTesting('grammar-checkpoint-owner');
    final reopened = GrammarStudyCheckpointRepository();
    expect((await reopened.load())?.lessonId, 'lesson');
    await reopened.saveDraft(lessonId: 'lesson', snapshot: draft(submitted: true));
    expect(await reopened.load(), isNull);
  });

  test('expired or completed work is not a new resume suggestion', () async {
    final repo = GrammarStudyCheckpointRepository();
    await repo.saveDraft(
      lessonId: 'lesson',
      snapshot: draft(),
      active: checkpoint,
    );
    await repo.saveDraft(lessonId: 'lesson', snapshot: draft(finished: true));
    expect(await repo.load(), isNull);
  });
}
