// Browser-only QA: real media bytes and HTMLAudioElement; no mock audio.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_browser_playback_web.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/tts_service.dart';

void main() {
  const bigWave = String.fromEnvironment('IPA_QA_BIG_WAV');
  const pigWave = String.fromEnvironment('IPA_QA_PIG_WAV');
  const first = IpaQuestion(
    id: 'qa-big',
    wordA: 'big',
    ipaA: '/bɪɡ/',
    wordB: 'pig',
    ipaB: '/pɪɡ/',
    targetWord: 'big',
  );
  const second = IpaQuestion(
    id: 'qa-pig',
    wordA: 'big',
    ipaA: '/bɪɡ/',
    wordB: 'pig',
    ipaB: '/pɪɡ/',
    targetWord: 'pig',
  );
  const pair = IpaMinimalPairCategory(
    id: 'qa-local-b-p',
    soundPairTitle: '/b/ – /p/',
    wordPairLabel: 'big / pig',
    description: 'Private technical fixture only.',
    questions: [first, second],
  );

  test('both exact words play through Chrome media without Web Speech', () async {
    // A synthetic-only utterance API is not needed and is not invoked here.
    final player = IpaBrowserPlayback();
    addTearDown(player.stop);
    expect(bigWave, isNotEmpty);
    expect(pigWave, isNotEmpty);
    expect(bigWave, isNot(pigWave));
    var answerable = false;
    var state = IpaPracticeAttempt.start(pair);
    for (final item in [(first, bigWave, 'pig'), (second, pigWave, 'pig')]) {
      final (question, clip, choice) = item;
      answerable = false;
      final timer = Stopwatch()..start();
      final pending = player
          .play(question.targetWord,
              locale: 'en-US', rate: 0.48, reviewedWav: base64Decode(clip))
          .then((_) => answerable = true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(answerable, isFalse);
      await pending;
      expect(answerable, isTrue);
      expect(timer.elapsedMilliseconds, greaterThan(350));
      state = state.answer(question, choice).next();
    }
    expect(state.completed, isTrue);
    expect(state.correct(pair), 1);
  });

  test('invalid media and canceled playback never complete successfully',
      () async {
    final player = IpaBrowserPlayback();
    addTearDown(player.stop);
    await expectLater(
        player.play('big', locale: 'en-US', rate: 0.48,
            reviewedWav: base64Decode('AAAA')),
        throwsA(isA<TtsPlaybackException>()));
    final pending = expectLater(
        player.play('pig', locale: 'en-US', rate: 0.48,
            reviewedWav: base64Decode(pigWave)),
        throwsA(isA<TtsPlaybackException>()));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    player.stop();
    await pending;
    await player.play('big', locale: 'en-US', rate: 0.48,
        reviewedWav: base64Decode(bigWave));
  });
}
