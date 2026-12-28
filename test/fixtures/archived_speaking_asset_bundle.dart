import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Native fixture-only platform message handler. Retired MP3 files are read
/// from the repository for exact digest/media-state tests, never production.
/// All unrelated asset requests still use the real test-engine messenger.
void installArchivedSpeakingAssetFixture() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = 'flutter/assets';
  final archived = RegExp(
      r'^assets/audio/(?:shd_sd_(?:campus|garden)_[1-3]|speaking_sd_starter_v1_q[1-3])\.mp3$');
  messenger.setMockMessageHandler(channel, (message) async {
    final path = const StringCodec().decodeMessage(message);
    if (path != null && archived.hasMatch(path)) {
      return ByteData.sublistView(File(path).readAsBytesSync());
    }
    return await messenger.delegate.send(channel, message);
  });
  addTearDown(() => messenger.setMockMessageHandler(channel, null));
}
