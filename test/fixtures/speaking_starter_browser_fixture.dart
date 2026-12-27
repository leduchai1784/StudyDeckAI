import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_reference_audio.dart';

@JS('document.title')
external set _browserTitle(JSString value);

void _stage(String stage) {
  _browserTitle = stage.toJS;
  debugPrint(stage);
}

/// CI-only actual Flutter Web media build with normal registered plugins.
/// All three local question MP3s, no mock player, learner, mic or provider.
/// Headless autoplay is only for this media smoke; production uses Play.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _stage('STARTER_QA_BOOT');
  runApp(const MaterialApp(home: Scaffold(
      body: Center(child: Text('Real bundled Speaking starter media smoke')))));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    var count = 0;
    try {
      const topic = StudyDeckSpeakingStarterData.topic;
      for (final q in topic.questions) {
        final id = q.id;
        final asset = StudyDeckSpeakingStarterData.assetFor(topic, q)!;
        final digest = StudyDeckSpeakingStarterData.audioSha256[id]!;
        _stage('STARTER_QA_VERIFY_$id');
        await verifyBundledSpeakingReference(asset, digest)
            .timeout(const Duration(seconds: 12));
        _stage('STARTER_QA_PREPARE_$id');
        final player = ShadowingBundledReferenceAudio();
        try {
          await player.prepare(asset).timeout(const Duration(seconds: 12));
          _stage('STARTER_QA_RESUME_$id');
          final completed = Completer<void>();
          var resumed = false;
          final subscription = player.completed.listen((_) {
            if (resumed && !completed.isCompleted) completed.complete();
          });
          try {
            await player.resume().timeout(const Duration(seconds: 8));
            resumed = true;
            _stage('STARTER_QA_PLAYING_$id');
            await completed.future.timeout(const Duration(seconds: 15));
            count++;
          } finally {
            await subscription.cancel();
          }
          _stage('STARTER_QA_ENDED_$id');
        } finally {
          await player.dispose().timeout(const Duration(seconds: 5));
        }
      }
      if (count != 3) throw StateError('Expected three complete question clips');
      _stage('STARTER_QA_COMPLETE_3');
    } catch (error) {
      _stage('STARTER_QA_FAIL: $error');
    }
  });
}
