import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_shadowing_audio_data.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_reference_audio.dart';

@JS('document.title')
external set _browserTitle(JSString value);

void _stage(String stage) {
  _browserTitle = stage.toJS;
  debugPrint(stage);
}

/// A standalone CI-only Flutter Web build with real plugin registration.
/// Chrome uses all six actual bundled MP3s, no fake player, account, mic or
/// model. Headless media smoke permits autoplay explicitly; the production
/// screen requires Play, separately exercised by widget fixtures.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _stage('SHADOWING_QA_BOOT');
  runApp(const MaterialApp(home: Scaffold(
      body: Center(child: Text('Real bundled MP3 media smoke')))));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    var count = 0;
    try {
      for (final exercise in StudyDeckShadowingAudioData.exercises) {
        for (final sentence in exercise.sentences) {
          final id = sentence.id;
          final asset = StudyDeckShadowingAudioData.assetFor(exercise, sentence)!;
          _stage('SHADOWING_QA_VERIFY_$id');
          await verifyShadowingReferenceAsset(id, asset)
              .timeout(const Duration(seconds: 12));
          _stage('SHADOWING_QA_PREPARE_$id');
          final player = ShadowingBundledReferenceAudio();
          try {
            await player.prepare(asset).timeout(const Duration(seconds: 12));
            _stage('SHADOWING_QA_RESUME_$id');
            final completed = Completer<void>();
            var resumed = false;
            final subscription = player.completed.listen((_) {
              if (resumed && !completed.isCompleted) completed.complete();
            });
            try {
              await player.resume().timeout(const Duration(seconds: 8));
              resumed = true;
              _stage('SHADOWING_QA_PLAYING_$id');
              await completed.future.timeout(const Duration(seconds: 15));
              count++;
            } finally {
              await subscription.cancel();
            }
            _stage('SHADOWING_QA_ENDED_$id');
          } finally {
            await player.dispose().timeout(const Duration(seconds: 5));
          }
        }
      }
      if (count != 6) throw StateError('Expected six complete reference clips');
      _stage('SHADOWING_QA_COMPLETE_6');
    } catch (error) {
      _stage('SHADOWING_QA_FAIL: $error');
    }
  });
}
