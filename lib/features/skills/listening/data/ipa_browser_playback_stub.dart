class IpaBrowserPlayback {
  Future<String> play(String word,
          {required String locale, required double rate}) =>
      Future.error(UnsupportedError('IPA browser playback is Web-only.'));

  void stop() {}
}
