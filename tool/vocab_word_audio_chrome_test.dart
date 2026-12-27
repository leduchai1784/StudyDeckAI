import 'dart:convert';

import 'package:audioplayers_web/audioplayers_web.dart'; // ignore: depend_on_referenced_packages
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart'; // ignore: depend_on_referenced_packages
import 'package:studydeck_ai/services/vocabulary_word_audio.dart';

/// Real Chrome media decoder and actual platform plugin. The workflow extracts
/// the exact school clip from the checked-in shard; all assets and the runtime
/// manifest reader are independently exercised in the VM/source tests. The
/// browser test runner is not a production Flutter asset server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AudioplayersPlugin.registerWith(webPluginRegistrar);

  testWidgets('Chrome decodes the checked MP3 BytesSource and completes',
      (tester) async {
    await tester.runAsync(() async {
      const encoded = String.fromEnvironment('WORD_AUDIO_TEST_BASE64');
      final bytes = base64Decode(encoded);
      expect(bytes.length, 4256);
      expect(sha256.convert(bytes).toString(),
          '7a7ba85b6feed05574d4f1d17218a3ead58e8d7789e3578048cce4ec4a0f2681');
      final clip = WordAudioClip(bytes: bytes, durationMs: 1008);
      final playback = BundledWordPlayback();
      var started = false;
      try {
        // ignore: avoid_print
        print('Verified actual school MP3; starting Chrome audio element');
        await playback.playAndWait(clip, 1.0, () => true, onStarted: () {
          started = true;
          // ignore: avoid_print
          print('Chrome acknowledged playback');
        });
        expect(started, isTrue);
        // ignore: avoid_print
        print('Chrome delivered actual completion');
      } finally {
        await playback.cancel();
      }
    });
  }, timeout: const Timeout(Duration(seconds: 40)));
}
