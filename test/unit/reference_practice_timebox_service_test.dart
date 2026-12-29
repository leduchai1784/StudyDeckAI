import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/services/reference_practice_timebox_service.dart';

SpeakingTopic _topic({String text = 'Describe a useful place.',
    String id = 'speaking_p23_t1'}) =>
    SpeakingTopic(
      id: id, quarter: 'fixture', title: 'Place',
      titleVi: 'Địa điểm', categoryTag: 'daily_life', bandTarget: 'Reference',
      partNumber: 2,
      questions: [
        SpeakingQuestion(
          id: '${id}_cue', part: SpeakingPart.part2,
          questionText: text, cueCardPrompts: const ['What it is'],
          ideaHints: const [], usefulVocab: const [], sampleAnswerBand8: '',
        ),
      ],
    );

WritingPrompt _prompt({String text = 'Discuss education.',
    WritingTaskType task = WritingTaskType.task2}) => WritingPrompt(
      id: 'writing-fixture', taskType: task, category: WritingCategory.opinion,
      categoryLabel: 'Opinion', title: 'Education', promptText: text,
      sampleEssayBand8: '',
    );

void main() {
  late UserScope scope;
  late List<SpeakingTopic> routeSpeaking, freshSpeaking;
  late List<WritingPrompt> routeWriting, freshWriting;
  late ReferencePracticeTimeboxService service;
  late int speakingReads, writingReads;

  setUp(() {
    scope = UserScope.forTesting()..selectForTesting('agent-reference-a');
    routeSpeaking = [_topic()];
    freshSpeaking = [_topic()];
    routeWriting = [_prompt()];
    freshWriting = [_prompt()];
    speakingReads = writingReads = 0;
    service = ReferencePracticeTimeboxService.fixture(scope.capture(),
        routeSpeaking: () async { speakingReads++; return routeSpeaking; },
        freshSpeaking: () async { speakingReads++; return freshSpeaking; },
        routeWriting: () async { writingReads++; return routeWriting; },
        freshWriting: () async { writingReads++; return freshWriting; });
  });

  tearDown(() => scope.dispose());

  test('only explicit priorities and ready matching route source are read',
      () async {
    expect(await service.choose({}), isNull);
    expect(await service.choose({'grammar', 'reading'}), isNull);
    expect(speakingReads + writingReads, 0);
    final target = await service.choose({'speaking'});
    expect(target?.route, '/speaking/practice');
    expect(target?.topic?.id, 'speaking_p23_t1');
    expect(target?.routeExtra['launchLease'], same(target?.lease));
    expect(speakingReads, 2);
    expect(writingReads, 0);
    final fresh = await service.revalidate(target!);
    expect(fresh?.fingerprint, target.fingerprint);
    expect(fresh?.title, target.title);
    expect(speakingReads, 4);
  });

  test('stable explicit fallback to writing, not a rank; no Task 1 preview',
      () async {
    freshSpeaking = [];
    final target = await service.choose({'speaking', 'writing'});
    expect(target?.kind, ReferencePracticeKind.writing);
    expect(target?.route, '/writing/practice');
    expect(target?.prompt?.promptText, 'Discuss education.');
    expect(target?.routeExtra['launchLease'], same(target?.lease));
    routeWriting = [_prompt(task: WritingTaskType.task1)];
    freshWriting = routeWriting;
    expect(await service.choose({'writing'}), isNull);
  });

  test('same speaking ID with changed prompt or duplicate source cannot open',
      () async {
    final target = (await service.choose({'speaking'}))!;
    freshSpeaking = [_topic(text: 'Describe a quiet school.')];
    expect(await service.revalidate(target), isNull);
    expect(await service.choose({'speaking'}), isNull);
    freshSpeaking = [_topic(), _topic()];
    expect(await service.choose({'speaking'}), isNull);
  });

  test('Sibling Forecast revision invalidates old full-release proposal',
      () async {
    routeSpeaking = [_topic(), _topic(id: 'speaking_p23_t2')];
    freshSpeaking = [_topic(), _topic(id: 'speaking_p23_t2')];
    final target = (await service.choose({'speaking'}))!;
    freshSpeaking = [_topic(),
      _topic(id: 'speaking_p23_t2', text: 'Changed sibling source.')];
    expect(await service.revalidate(target), isNull);
    expect(await service.choose({'speaking'}), isNull);
    routeSpeaking = freshSpeaking;
    expect(await service.revalidate(target), isNull);
    final updated = (await service.choose({'speaking'}))!;
    expect(updated.id, target.id);
    expect(updated.fingerprint, isNot(target.fingerprint));
  });

  test('same Task2 ID with changed current content or route cache cannot open',
      () async {
    final target = (await service.choose({'writing'}))!;
    freshWriting = [_prompt(text: 'A changed topic.')];
    expect(await service.revalidate(target), isNull);
    routeWriting = freshWriting;
    // A new independently rendered plan may use the new source; an old
    // button may not silently replace the previously displayed prompt.
    expect(await service.revalidate(target), isNull);
    expect((await service.choose({'writing'}))?.prompt?.promptText,
        'A changed topic.');
  });

  test('late fresh read and old A to B to A target never escape owner scope',
      () async {
    final target = (await service.choose({'speaking'}))!;
    final entered = Completer<void>();
    final delayed = Completer<List<SpeakingTopic>>();
    final old = ReferencePracticeTimeboxService.fixture(scope.capture(),
        routeSpeaking: () async => routeSpeaking,
        freshSpeaking: () { entered.complete(); return delayed.future; },
        routeWriting: () async => routeWriting,
        freshWriting: () async => freshWriting);
    final pending = old.revalidate(target);
    await entered.future;
    scope.selectForTesting('agent-reference-b');
    scope.selectForTesting('agent-reference-a');
    delayed.complete(freshSpeaking);
    expect(await pending, isNull);
    expect(await service.choose({'speaking', 'writing'}), isNull);
    expect(await service.revalidate(target), isNull);
  });
}
