import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_mode_progress_controller.dart';

void main() {
  test('guest, late A/B/A read and failed reload do not leak completion', () async {
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    final requests = <Completer<Set<String>?>>[];
    final controller = SpeakingModeProgressController<Set<String>>((lease) {
      final request = Completer<Set<String>?>();
      requests.add(request);
      return request.future;
    }, scope: scope);
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(requests, isEmpty);
    expect(controller.value, isNull);
    scope.selectForTesting('A');
    await Future<void>.delayed(Duration.zero);
    expect(requests.length, 1);
    scope.selectForTesting('B');
    expect(controller.value, isNull);
    await Future<void>.delayed(Duration.zero);
    expect(requests.length, 2);
    requests[0].complete({'old'});
    await Future<void>.delayed(Duration.zero);
    expect(controller.value, isNull);
    requests[1].complete({'B'});
    await Future<void>.delayed(Duration.zero);
    expect(controller.value, {'B'});
    scope.selectForTesting('A');
    expect(controller.value, isNull);
    await Future<void>.delayed(Duration.zero);
    expect(requests.length, 3);
    requests[2].completeError(const FormatException('fixture'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.value, isNull);
    expect(controller.error, isTrue);
    final retry = controller.refresh();
    requests[3].complete(<String>{});
    await retry;
    expect(controller.error, isFalse);
    expect(controller.value, isEmpty);
  });
}
