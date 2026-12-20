// @dart=3.4
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_voice_order.dart';

void main() {
  const voices = [
    (lang: 'vi-VN', local: true),
    (lang: 'en-AU', local: false),
    (lang: 'en_GB', local: true),
    (lang: 'EN-us', local: true),
    (lang: 'en', local: true),
  ];
  test('prioritizes selected accent, then a local English alternative', () {
    expect(englishVoiceOrder(voices, 'en-US'), [3, 2]);
    expect(englishVoiceOrder(voices, 'en-GB'), [2, 3]);
    expect(englishVoiceOrder(voices, 'en-CA'), [2, 3]);
  });
  test('does not substitute non-English or remote voices', () {
    expect(englishVoiceOrder(voices.sublist(0, 2), 'en-US'), isEmpty);
    expect(englishVoiceOrder([], 'en-US'), isEmpty);
  });
}
