// @dart=3.4

/// Prefer the selected accent and try at most one other local English voice.
/// Never select a network voice as a substitute for a missing accent.
List<int> englishVoiceOrder(
    List<({String lang, bool local})> voices, String locale) {
  String normalize(String lang) => lang.toLowerCase().replaceAll('_', '-');
  final exact = <int>[];
  final other = <int>[];
  int? requestedRemote;
  for (var i = 0; i < voices.length; i++) {
    final voice = voices[i];
    final lang = normalize(voice.lang);
    if (lang.split('-').first != 'en') continue;
    if (lang == normalize(locale)) {
      if (voice.local) {
        exact.add(i);
      } else {
        requestedRemote ??= i;
      }
    } else if (voice.local) {
      other.add(i);
    }
  }
  return [
    ...exact,
    if (exact.isEmpty && requestedRemote != null) requestedRemote,
    ...other,
  ].take(2).toList();
}
