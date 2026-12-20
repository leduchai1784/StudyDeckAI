import 'dart:typed_data';

class IpaBrowserPlayback {
  Future<void> play(String word,
          {required String locale,
          required double rate,
          Uint8List? reviewedWav}) =>
      Future.error(UnsupportedError('IPA browser playback is Web-only.'));

  void stop() {}
}
