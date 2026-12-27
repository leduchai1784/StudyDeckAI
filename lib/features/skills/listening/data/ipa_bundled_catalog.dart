import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/dictation_model.dart';

/// Fixed synthetic US examples for one exact reviewed minimal-pair snapshot.
/// These are isolated-word clips, not imported recordings or a pronunciation
/// assessment. Do not reuse a spelling in another dialect or question.
class IpaBundledClip {
  const IpaBundledClip._(this.questionId, this.word);
  final String questionId;
  final String word;
  String get assetPath => 'assets/audio/ipa_sd_v1_$word.mp3';
}

typedef _PairQuestion = ({
  String a, String ipaA, String b, String ipaB, String target
});

class IpaBundledCatalog {
  static const categoryId = 'b-p-big-vs-pig';
  static const sourceLabel = 'Giọng Mỹ tổng hợp · lưu sẵn';
  static const manifestPath = 'assets/audio/ipa_sd_v1_manifest.json';
  static const manifestSha256 = 'bb310b49b0ad0b9095de5dbfb2c05cb3f3511e240a22d509efcac0c68bb05ecc';

  static const Map<String, _PairQuestion> _questions = {
    'b_p_big_vs_pig_q1': (a: 'big', ipaA: '/bɪɡ/', b: 'pig', ipaB: '/pɪɡ/', target: 'big'),
    'b_p_big_vs_pig_q2': (a: 'buy', ipaA: '/baɪ/', b: 'pie', ipaB: '/paɪ/', target: 'pie'),
    'b_p_big_vs_pig_q3': (a: 'bar', ipaA: '/bɑːr/', b: 'par', ipaB: '/pɑːr/', target: 'bar'),
    'b_p_big_vs_pig_q4': (a: 'bill', ipaA: '/bɪl/', b: 'pill', ipaB: '/pɪl/', target: 'pill'),
    'b_p_big_vs_pig_q5': (a: 'bit', ipaA: '/bɪt/', b: 'pit', ipaB: '/pɪt/', target: 'bit'),
    'b_p_big_vs_pig_q6': (a: 'lib', ipaA: '/lɪb/', b: 'lip', ipaB: '/lɪp/', target: 'lip'),
    'b_p_big_vs_pig_q7': (a: 'cub', ipaA: '/kʌb/', b: 'cup', ipaB: '/kʌp/', target: 'cub'),
    'b_p_big_vs_pig_q8': (a: 'pub', ipaA: '/pʌb/', b: 'pup', ipaB: '/pʌp/', target: 'pup'),
    'b_p_big_vs_pig_q9': (a: 'robe', ipaA: '/roʊb/', b: 'rope', ipaB: '/roʊp/', target: 'robe'),
    'b_p_big_vs_pig_q10': (a: 'tab', ipaA: '/tæb/', b: 'tap', ipaB: '/tæp/', target: 'tap'),
  };

  static bool _categoryMatches(IpaMinimalPairCategory? pair) =>
      pair != null &&
      pair.id == categoryId &&
      pair.soundType == IpaSoundType.consonant &&
      pair.soundPairTitle == '/b/ – /p/' &&
      pair.wordPairLabel == 'big / pig';

  static bool _questionMatches(IpaQuestion q) {
    final exact = _questions[q.id];
    return exact != null &&
        q.wordA == exact.a &&
        q.ipaA == exact.ipaA &&
        q.wordB == exact.b &&
        q.ipaB == exact.ipaB &&
        q.targetWord == exact.target;
  }

  static bool hasMatchingClip(IpaMinimalPairCategory? pair) {
    if (pair == null || !_categoryMatches(pair)) return false;
    return pair.questions.any((q) => _questionMatches(q) &&
        pair.questions.where((item) => item.id == q.id).length == 1);
  }

  static bool coversPair(IpaMinimalPairCategory? pair) {
    if (pair == null || !_categoryMatches(pair)) return false;
    return pair.questions.length == _questions.length &&
        pair.questions.map((q) => q.id).toSet().length == _questions.length &&
        (pair.declaredTotalQuestions ?? pair.questions.length) ==
            _questions.length &&
        pair.questions.every(_questionMatches);
  }

  static IpaBundledClip? clipFor(
      IpaMinimalPairCategory? pair, String? questionId, String word) {
    if (!_categoryMatches(pair) || questionId == null) return null;
    final matches = pair!.questions.where((q) => q.id == questionId).toList();
    if (matches.length != 1 || !_questionMatches(matches.single)) return null;
    final question = _questions[questionId]!;
    if ((word != question.a && word != question.b) ||
        !RegExp(r'^[a-z]+$').hasMatch(word)) {
      return null;
    }
    return IpaBundledClip._(questionId, word);
  }

  static Set<String> get words => {
        for (final q in _questions.values) ...[q.a, q.b],
      };
}

/// Asset verifier used before passing bytes to the audio player. The only
/// allowed path is derived from a catalog-issued clip, not from arbitrary text.
class IpaBundledAssets {
  IpaBundledAssets({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  Future<Map<String, ({String digest, int bytes})>>? _manifest;
  final _verified = <String, Uint8List>{};

  Future<Map<String, ({String digest, int bytes})>> _readManifest() async {
    final text = await _bundle.loadString(IpaBundledCatalog.manifestPath);
    if (sha256.convert(utf8.encode(text)).toString() !=
        IpaBundledCatalog.manifestSha256) {
      throw const FormatException('IPA bundled manifest digest mismatch');
    }
    final raw = jsonDecode(text);
    // Manifest schema is pinned by the exact manifest hash as well as the
    // row-level validation below.
    if (raw is! Map<String, dynamic> || raw['schema'] != 1 ||
        raw['voice_label'] != 'Giọng tổng hợp Mỹ (StudyDeck)' ||
        raw['format'] != 'MP3 mono 16000 Hz, 32 kbps') {
      throw const FormatException('IPA bundled manifest schema');
    }
    final rows = raw['clips'];
    if (rows is! List || rows.length != IpaBundledCatalog.words.length) {
      throw const FormatException('IPA bundled manifest count');
    }
    final digests = <String, ({String digest, int bytes})>{};
    final seenAudio = <String>{};
    for (final row in rows) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('IPA bundled row');
      }
      final word = row['word'], digest = row['audio_sha256'];
      final duration = row['duration_seconds'];
      final size = row['bytes'];
      if (word is! String ||
          !IpaBundledCatalog.words.contains(word) ||
          digests.containsKey(word) ||
          row['category_id'] != IpaBundledCatalog.categoryId ||
          row['asset'] != 'assets/audio/ipa_sd_v1_$word.mp3' ||
          row['text_sha256'] != sha256.convert(utf8.encode(word)).toString() ||
          row['voice'] != 'slt' ||
          row['engine'] != 'FFmpeg libflite 2.2 (CMU US English)' ||
          duration is! num ||
          !duration.isFinite ||
          duration <= 0 ||
          duration > 5 ||
          size is! int || size <= 0 || size > 256 * 1024 ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
          !seenAudio.add(digest)) {
        throw const FormatException('IPA bundled source identity');
      }
      digests[word] = (digest: digest, bytes: size);
    }
    if (!digests.keys.toSet().containsAll(IpaBundledCatalog.words)) {
      throw const FormatException('IPA bundled missing source');
    }
    return Map.unmodifiable(digests);
  }

  Future<Uint8List> verifiedBytes(IpaBundledClip clip) async {
    final cached = _verified[clip.word];
    if (cached != null) return Uint8List.fromList(cached);
    final Map<String, ({String digest, int bytes})> manifest;
    try {
      manifest = await (_manifest ??= _readManifest());
    } catch (_) {
      _manifest = null;
      rethrow;
    }
    final expected = manifest[clip.word];
    if (expected == null) {
      throw const FormatException('IPA bundled word unavailable');
    }
    final data = await _bundle.load(clip.assetPath);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.isEmpty ||
        bytes.length != expected.bytes ||
        bytes.length > 256 * 1024 ||
        sha256.convert(bytes).toString() != expected.digest) {
      throw const FormatException('IPA bundled audio digest mismatch');
    }
    _verified[clip.word] = Uint8List.fromList(bytes);
    return Uint8List.fromList(bytes);
  }
}
