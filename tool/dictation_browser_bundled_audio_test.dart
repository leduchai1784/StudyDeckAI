import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';

// The browser test runs the real audioplayers Web implementation with the
// bundled AssetSource and its native media-completion stream. No mock channel,
// fake media completion, generated timer, speech service or account writes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final entry in [(0, 1.0), (2, 0.75)]) {
    test('actual bundled Dictation MP3 completes in Chrome at ${entry.$2}x',
        () async {
      final exercise = DictationOriginalPractice.exercises[entry.$1];
      final asset = DictationOriginalPractice.assetFor(
        exercise, exercise.sentences.first)!;
      final player = AudioPlayer();
      final completed = Completer<void>();
      final listener = player.onPlayerComplete.listen((_) {
        if (!completed.isCompleted) completed.complete();
      });
      final states = <PlayerState>[];
      final stateListener = player.onPlayerStateChanged.listen(states.add);
      try {
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(asset));
        await player.setPlaybackRate(entry.$2);
        final clock = Stopwatch()..start();
        await player.resume();
        expect(completed.isCompleted, isFalse,
            reason: 'start must not instantly count as completion');
        await completed.future.timeout(const Duration(seconds: 20));
        expect(clock.elapsed, greaterThan(const Duration(seconds: 1)));
        expect(states, contains(PlayerState.playing));
        final duration = await player.getDuration();
        expect(duration, isNotNull);
        expect(duration!, greaterThan(const Duration(seconds: 1)));
      } finally {
        await listener.cancel();
        await stateListener.cancel();
        await player.dispose();
      }
    }, timeout: const Timeout(Duration(seconds: 35)));
  }
}
