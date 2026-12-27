import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../data/studydeck_shadowing_audio_data.dart';

/// One new player per attempt. This is the supplied local reference clip;
/// never the learner's recording or a provider-generated score.
abstract interface class ShadowingReferenceAudio {
  Stream<void> get completed;
  Future<void> prepare(String asset);
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

class ShadowingBundledReferenceAudio implements ShadowingReferenceAudio {
  final AudioPlayer _player = AudioPlayer();

  @override
  Stream<void> get completed => _player.onPlayerComplete;
  @override
  Future<void> prepare(String asset) => _player.setSource(AssetSource(asset));
  @override
  Future<void> resume() => _player.resume();
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> dispose() => _player.dispose();
}

/// Require the exact reviewed package clip before handing its path to the
/// player. No remote URL or silent device-TTS fallback is permitted.
Future<void> verifyShadowingReferenceAsset(String sentenceId, String asset) async {
  final digest = StudyDeckShadowingAudioData.audioSha256[sentenceId];
  if (digest == null || asset != '${StudyDeckShadowingAudioData.assetDirectory}/$sentenceId.mp3') {
    throw StateError('Unknown Shadowing reference');
  }
  await verifyBundledSpeakingReference(asset, digest);
}

/// Shared local-media integrity guard for independently authored references.
/// Callers first bind the asset path and digest to their exact source identity.
Future<void> verifyBundledSpeakingReference(String asset, String digest) async {
  if (!RegExp(r'^audio/[a-z0-9_]+\.mp3$').hasMatch(asset) ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
    throw StateError('Invalid local reference identity');
  }
  final data = await rootBundle.load('assets/$asset');
  if (data.lengthInBytes <= 0 || data.lengthInBytes > 2097152) {
    throw StateError('Invalid Shadowing reference size');
  }
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  if (sha256.convert(bytes).toString() != digest) {
    throw StateError('Unknown Shadowing reference bytes');
  }
}
