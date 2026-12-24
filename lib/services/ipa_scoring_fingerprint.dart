import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/ipa_practice_attempt.dart';

bool isIpaScoringFingerprint(Object? value) =>
    value is String && value.length == 64 &&
    RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

/// Digest of the exact ordered scoring input to an original IPA attempt.
/// Locale/rate describe requested TTS input. Browser playback must return the
/// matching locale; device playback only acknowledges requested configuration
/// and completion. Neither is an immutable audio-byte or physical hearing proof.
/// The caller must separately confirm publication/access and release identity
/// before using this metadata for a recommendation.
String? ipaScoringContentFingerprint(
  IpaMinimalPairCategory pair,
  IpaPracticeAttempt attempt, {
  required String locale,
  required double rate,
  required bool browserTts,
}) {
  if (attempt.parentId != null ||
      pair.id.trim().isEmpty ||
      pair.soundPairTitle.trim().isEmpty ||
      pair.questions.isEmpty ||
      pair.questions.length > 100 ||
      pair.questions.length != attempt.questionIds.length ||
      (pair.declaredTotalQuestions ?? pair.questions.length) !=
          pair.questions.length ||
      !(const {'en-US', 'en-GB'}.contains(locale)) ||
      !rate.isFinite ||
      rate <= 0 ||
      !attempt.matches(pair)) {
    return null;
  }
  final ids = <String>{};
  final snapshot = <Object?>[
    'ipa-scoring-content-v1',
    pair.id,
    pair.soundPairTitle,
    pair.wordPairLabel,
    pair.soundType.name,
    browserTts ? 'browser-tts' : 'device-tts',
    locale,
    rate,
  ];
  for (var i = 0; i < pair.questions.length; i++) {
    final question = pair.questions[i];
    if (question.id.trim().isEmpty ||
        !ids.add(question.id) ||
        attempt.questionIds[i] != question.id ||
        question.wordA.trim().isEmpty ||
        question.wordB.trim().isEmpty ||
        question.wordA.trim() != question.wordA ||
        question.wordB.trim() != question.wordB ||
        question.wordA.trim() == question.wordB.trim() ||
        question.ipaA.trim().isEmpty ||
        question.ipaB.trim().isEmpty ||
        (question.targetWord != question.wordA &&
            question.targetWord != question.wordB)) {
      return null;
    }
    snapshot.add([
      question.id,
      question.wordA,
      question.ipaA,
      question.wordB,
      question.ipaB,
      question.targetWord,
      question.meaningA,
      question.meaningB,
      question.exampleSentence,
    ]);
  }
  return sha256.convert(utf8.encode(jsonEncode(snapshot))).toString();
}
