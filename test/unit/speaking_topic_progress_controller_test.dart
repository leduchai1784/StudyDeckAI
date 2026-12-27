import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_topic_progress_controller.dart';

Map<String, SpeakingTopicCompletion> projection(int completed) => {
  'topic': SpeakingTopicCompletion(3, completed, {
    SpeakingPart.part1: SpeakingCompletionCoverage('fixture-release', completed, 3),
  }),
};

void main() {
  test('late A/B/A reads cannot leak prior account progress, even before listener',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    final requests = <Completer<Map<String, SpeakingTopicCompletion>?>>[];
    final owners = <String?>[];
    final controller = SpeakingTopicProgressController.forTesting(
      scope: scope,
      loader: (lease) {
        owners.add(lease.owner);
        final result = Completer<Map<String, SpeakingTopicCompletion>?>();
        requests.add(result);
        return result.future;
      },
    );
    addTearDown(controller.dispose);
    final first = controller.refresh();
    expect(controller.state, SpeakingTopicProgressState.loading);
    scope.selectForTesting('B');
    expect(controller.topic('topic'), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(owners, ['A', 'B']);
    requests[0].complete(projection(3));
    await first;
    expect(controller.topic('topic'), isNull);
    requests[1].complete(projection(1));
    await Future<void>.delayed(Duration.zero);
    expect(controller.topic('topic')!.completed, 1);
    scope.selectForTesting('A');
    expect(controller.topic('topic'), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(owners, ['A', 'B', 'A']);
    requests[2].complete(projection(0));
    await Future<void>.delayed(Duration.zero);
    expect(controller.state, SpeakingTopicProgressState.ready);
    expect(controller.topic('topic')!.completed, 0);
  });

  test('guest never loads; unavailable source and errors are not verified zero; retry works',
      () async {
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    var calls = 0;
    final controller = SpeakingTopicProgressController.forTesting(
      scope: scope,
      loader: (_) async {
        calls++;
        if (calls == 1) throw const FormatException('fixture');
        if (calls == 2) return null;
        return projection(0);
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(calls, 0);
    expect(controller.state, SpeakingTopicProgressState.unknown);
    scope.selectForTesting('A');
    await Future<void>.delayed(Duration.zero);
    expect(controller.state, SpeakingTopicProgressState.error);
    expect(controller.topic('topic'), isNull);
    await controller.refresh();
    expect(controller.state, SpeakingTopicProgressState.unknown);
    expect(controller.topic('topic'), isNull);
    await controller.refresh();
    expect(controller.state, SpeakingTopicProgressState.ready);
    expect(controller.topic('topic')!.completed, 0);
  });
}
