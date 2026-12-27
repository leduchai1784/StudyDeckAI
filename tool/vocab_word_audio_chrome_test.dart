import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/vocabulary_word_audio.dart';

/// Real browser media path, not a fake player. Headless CI explicitly permits
/// playback to exercise BytesSource and actual onPlayerComplete; Web app
/// user-gesture/autoplay policy is still validated on the deployed route.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Chrome decodes a bundled MP3 BytesSource and delivers actual completion', () async {
    final clip=(await WordAudioBank().lookup('school'))!;
    final playback=BundledWordPlayback();
    var started=false;
    try {
      await playback.playAndWait(clip,1.0,()=>true,onStarted:()=>started=true);
      expect(started,isTrue);
    } finally {
      await playback.cancel();
    }
  }, timeout: const Timeout(Duration(seconds:20)));
}
