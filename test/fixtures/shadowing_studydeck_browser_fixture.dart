import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_shadowing_audio_data.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_reference_audio.dart';

/// Chrome-only real browser media-path smoke. No mock player, no TTS,
/// no microphone, no provider, no learner account. Completion proves
/// the actual bundled clip reached the browser's playback-ended event,
/// not that acoustic quality or human pronunciation was evaluated.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('actual bundled MP3 prepare, resume and browser completion', () async {
    final exercise = StudyDeckShadowingAudioData.exercises.first;
    final sentence = exercise.sentences.first;
    final asset = StudyDeckShadowingAudioData.assetFor(exercise, sentence)!;
    await verifyShadowingReferenceAsset(sentence.id, asset);
    final player = ShadowingBundledReferenceAudio();
    addTearDown(player.dispose);
    await player.prepare(asset).timeout(const Duration(seconds: 12));
    final ended = player.completed.first.timeout(const Duration(seconds: 30));
    await player.resume().timeout(const Duration(seconds: 8));
    await ended;
  }, timeout: const Timeout(Duration(minutes: 1)));
}
